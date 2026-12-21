import Foundation
import CryptoKit
import ImageIO

enum PhotoIssue:String,Error {
    var message: String { NSLocalizedString(rawValue, comment: "Calendar photo transfer") }
    case date="사진을 등록한 날짜를 확인하세요."
    case image="사진을 확인하지 못했습니다. 전송을 보류했습니다."
    case full="사진 보관함에 빈자리가 없습니다."
    case setup="서버에 사진 전송 기능이 설치되지 않았습니다."
    case large="사진 전송함이 가득 찼습니다."
    case save="사진을 저장하지 못했습니다. 서버에서 다시 받을 수 있습니다."
    case pairing="Vesper 동기화 후 사진을 전송할 수 있습니다."
}
enum PhotoWork:Sendable {
    case receive
    case send(String, [UUID])
}
struct PhotoInterruption:Error {
    let count,total:Int
    let reason:String
}
struct PhotoHead:Decodable,Sendable {
    let id,sender:String
    let bytes:Int
}
struct PhotoBox:Decodable,Sendable { let body:String }
struct OpenPrint:Sendable {
    let day, digest:String
    let photo:Data
}
struct PhotoChannel:Sendable {
    static let limit=3*1024*1024
    static let here="vesper", there="aurora"
    let owner,workspace,channel:String
    private let secret:SymmetricKey
    private static func mac(_ data:Data,_ key:SymmetricKey)->Data {
        Data(HMAC<SHA256>.authenticationCode(for:data,using:key))
    }
    private static func hex<S:Sequence>(_ bytes:S)->String where S.Element==UInt8 {
        bytes.map{String(format:"%02x",$0)}.joined()
    }
    private static func valid(_ name:String)->Bool{
        name.utf8.count==32 && name.utf8.allSatisfy{ (48...57).contains($0) || (97...102).contains($0) }
    }
    init(owner:String,workspace:String,key:SymmetricKey)throws{
        guard Self.valid(workspace),UUID(uuidString:owner) != nil else{throw ExchangeIssue.mismatch}
        self.owner=owner.lowercased()
        self.workspace=workspace
        let scope=owner.lowercased()+"|"+workspace
        channel=Self.hex(Self.mac(Data(("calix-photo-channel-v1|"+scope).utf8),key).prefix(16))
        secret=SymmetricKey(data:Self.mac(Data(("calix-photo-key-v1|"+scope).utf8),key))
    }
    var receiptPrefix:String{channel+"|"}
    private static func check(day:String)throws{
        let v=day.split(separator:"-").compactMap{Int($0)}
        guard day.utf8.count==10,v.count==3,(1...9999).contains(v[0]),(1...12).contains(v[1]),(1...31).contains(v[2]),
              let date=StudyZone.calendar.date(from:DateComponents(year:v[0],month:v[1],day:v[2])),
              day==deskDate(date) else{throw PhotoIssue.date}
    }
    private static func check(photo data:Data)throws{
        guard data.starts(with:[0xff,0xd8,0xff]) || (data.starts(with:"RIFF".utf8) && data.dropFirst(8).starts(with:"WEBP".utf8)),
              let source=CGImageSourceCreateWithData(data as CFData,nil),
              CGImageSourceGetCount(source)==1,
              let properties=CGImageSourceCopyPropertiesAtIndex(source,0,nil) as? [CFString:Any],
              let width=properties[kCGImagePropertyPixelWidth] as? Int,(1...2048).contains(width),
              let height=properties[kCGImagePropertyPixelHeight] as? Int,(1...2048).contains(height),
              CGImageSourceCreateImageAtIndex(source,0,[kCGImageSourceShouldCacheImmediately:true] as CFDictionary) != nil,
              CGImageSourceGetStatusAtIndex(source,0) == .statusComplete else{throw PhotoIssue.image}
    }
    private func signature(_ side:String,_ bytes:Data)->String{
        Self.hex(Self.mac(Data((side+"|").utf8)+bytes,secret).prefix(16))
    }
    private func aad(_ id:String,_ side:String)->Data{
        Data("calix-photo-v1|\(channel)|\(id)|\(side)".utf8)
    }
    func seal(day:String,photo:Data,nonce:AES.GCM.Nonce?=nil)throws->(id:String,body:String){
        try Self.check(day:day)
        guard (65...Self.limit).contains(photo.count+38) else{throw PhotoIssue.large}
        try Self.check(photo:photo)
        let plain=Data(day.utf8)+photo
        let id=signature(Self.here,plain)
        let box=try AES.GCM.seal(plain,using:secret,nonce:nonce,authenticating:aad(id,Self.here))
        guard let body=box.combined else{throw PhotoIssue.image}
        return (id,body.base64EncodedString())
    }
    func decode(_ head:PhotoHead,_ body:String)throws->OpenPrint{
        guard head.sender==Self.there,Self.valid(head.id),
              (65...Self.limit).contains(head.bytes),body.utf8.count<=Self.limit*4/3,
              let bytes=Data(base64Encoded:body),bytes.count==head.bytes,
              let box=try? AES.GCM.SealedBox(combined:bytes),
              let raw=try? AES.GCM.open(box,using:secret,authenticating:aad(head.id,head.sender)),
              signature(head.sender,raw)==head.id,
              let day=String(data:raw.prefix(10),encoding:.ascii) else{throw PhotoIssue.image}
        try Self.check(day:day)
        let photo=Data(raw.dropFirst(10))
        try Self.check(photo:photo)
        return OpenPrint(day:day,digest:Self.hex(SHA256.hash(data:bytes)),photo:photo)
    }
}

struct PrintVault {
    var read:(UUID)throws->Data
    var write:(Data)throws->UUID
    var discard:(UUID)->Void
    static func local()->PrintVault {
        let disk=CalixDisk()
        return PrintVault(read:disk.photo,write:disk.addPrint,discard:disk.discard)
    }
    // The persisted receipt is the only proof that removal may be requested.
    func store(_ item:OpenPrint,ids:[UUID],commit:([UUID])->Bool)throws->Bool{
        for id in ids where (try? read(id))==item.photo{
            guard commit(ids) else{throw PhotoIssue.save}
            return false
        }
        guard ids.count<6 else{throw PhotoIssue.full}
        let fresh=try write(item.photo)
        guard (try? read(fresh))==item.photo,commit(ids+[fresh]) else{
            discard(fresh)
            throw PhotoIssue.save
        }
        return true
    }
}

protocol PhotoNetwork {
    func request<T:Decodable>(_ path:String,_ fields:[String:Any],bearer:String?)async throws->T
}
extension MobileExchange:PhotoNetwork{}
@MainActor protocol PrintAccount:AnyObject {
    var data:CalixData{get}
    var desk:StudyDeskData{get}
    var locked:Bool{get}
    var unavailable:Bool{get}
    func update(_ change:(inout CalixData)->Void)->Bool
}
extension CalixLibrary:PrintAccount{}

struct PhotoRelay {
    let line:PhotoChannel
    let service:any PhotoNetwork
    let token:String
    let vault:PrintVault
    init(line:PhotoChannel,service:any PhotoNetwork,token:String,vault:PrintVault = .local()){
        self.line=line;self.service=service;self.token=token;self.vault=vault
    }
    private func call<T:Decodable>(_ name:String,_ values:[String:String])async throws->T {
        var params=values
        params["p_channel"]=line.channel
        do{return try await service.request("/rest/v1/rpc/calix_photo_"+name,params,bearer:token)}
        catch ExchangeIssue.setup {throw PhotoIssue.setup}
        catch ExchangeIssue.large {throw PhotoIssue.large}
    }
    @MainActor private func verify(_ library:any PrintAccount)throws{
        try Task.checkCancellation()
        guard !library.locked,!library.unavailable,library.desk.owner==line.owner,
              library.data.auroraLink?.workspace==line.workspace else{throw ExchangeIssue.mismatch}
        guard library.desk.photoChannel==line.channel else{throw PhotoIssue.pairing}
    }
    @MainActor private func ack(_ id:String,_ digest:String,_ library:any PrintAccount)async throws->Bool{
        let tag=line.receiptPrefix+id
        try verify(library)
        guard library.desk.photoReceipts?[tag]==digest else{throw PhotoIssue.save}
        let done:Bool=try await call("ack",["p_sender":PhotoChannel.there,"p_id":id,"p_digest":digest])
        try verify(library)
        if done,library.desk.photoReceipts?[tag]==digest{
            return library.update{$0.studyDesk?.photoReceipts?[tag]=nil}
        }
        return false
    }
    @MainActor func retry(_ library:any PrintAccount)async throws{
        try verify(library)
        for (key,digest) in library.desk.photoReceipts ?? [:] where key.hasPrefix(line.receiptPrefix) {
            _=try await ack(String(key.dropFirst(line.receiptPrefix.count)),digest,library)
        }
    }
    @MainActor func perform(_ work:PhotoWork,_ library:any PrintAccount,progress:(String)->Void)async throws->String{
        try await retry(library)
        switch work {
        case .send(let day,let ids):
            guard (1...4).contains(ids.count),Set(ids).count==ids.count,
                  let rows=library.data.studyPrints?[day],ids.allSatisfy(rows.contains),
                  day<=deskDate(Date()) else{throw PhotoIssue.date}
            var queued=0,existing=0
            for (offset,id) in ids.enumerated() {
                try verify(library)
                progress(String(localized: "사진 보내는 중  \(offset+1) / \(ids.count)"))
                do {
                    let local=line
                    let packet=try await Task.detached(priority:.userInitiated){
                        try autoreleasepool {
                            var bytes=try vault.read(id)
                            if bytes.count+38>PhotoChannel.limit{bytes=try CalixDisk.jpeg(bytes,limit:1440)}
                            return try local.seal(day:day,photo:bytes)
                        }
                    }.value
                    try verify(library)
                    guard library.data.studyPrints?[day]?.contains(id)==true else{throw PhotoIssue.image}
                    do {
                        let ok:Bool=try await call("put",["p_id":packet.id,"p_sender":PhotoChannel.here,"p_body":packet.body])
                        guard ok else{throw ExchangeIssue.network}
                        queued+=1
                    }catch ExchangeIssue.outdated{existing+=1}
                }catch{
                    try verify(library)
                    if queued+existing==0{throw error}
                    let reason=(error as? PhotoIssue)?.message ?? (error as? ExchangeIssue)?.message ?? String(localized: "연결을 확인하세요.")
                    throw PhotoInterruption(count:queued+existing,total:ids.count,reason:reason)
                }
            }
            return existing==0 ? String(localized: "Aurora에서 수신 대기 중인 사진 \(queued)장") : String(localized: "전송 \(queued)장, 이미 대기 중인 사진 \(existing)장")
        case .receive:
            let items:[PhotoHead]=try await call("list",[:])
            guard items.count<=48 else{throw PhotoIssue.large}
            let queue=items.filter{$0.sender==PhotoChannel.there}
            if queue.isEmpty{return String(localized: "받을 사진이 없습니다.")}
            var added=0,already=0,full=0,invalid=0
            for (n,head) in queue.enumerated(){
                try verify(library)
                progress(String(localized: "사진 받는 중  \(n+1) / \(queue.count)"))
                let envelope:PhotoBox?=try await call("get",["p_id":head.id,"p_sender":head.sender])
                guard let envelope else{continue}
                let local=line
                let item:OpenPrint
                do{
                    item=try await Task.detached(priority:.userInitiated){try local.decode(head,envelope.body)}.value
                    guard item.day<=deskDate(Date()) else{throw PhotoIssue.date}
                }catch is PhotoIssue {invalid+=1;continue}
                try verify(library)
                let tag=line.receiptPrefix+head.id
                let ids=library.data.studyPrints?[item.day] ?? []
                do{
                    let fresh=try vault.store(item,ids:ids){ rows in
                        library.update{data in
                            var album=data.studyPrints ?? [:]
                            album[item.day]=rows
                            data.studyPrints=album
                            var receipts=data.studyDesk?.photoReceipts ?? [:]
                            receipts[tag]=item.digest
                            data.studyDesk?.photoReceipts=receipts
                        }
                    }
                    if fresh{added+=1}else{already+=1}
                }catch PhotoIssue.full{full+=1;continue}
                catch{throw PhotoIssue.save}
                guard try await ack(head.id,item.digest,library) else{throw ExchangeIssue.network}
            }
            var status=[String(localized: "저장 \(added)장")]
            if already>0 { status.append(String(localized: "기존 사진 \(already)장")) }
            if full>0 {status.append(String(localized: "하루 6장 한도 초과로 \(full)장 보류"))}
            if invalid>0 {status.append(String(localized: "날짜 또는 파일 오류로 \(invalid)장 보류"))}
            return status.joined(separator:"\n")
        }
    }
}
