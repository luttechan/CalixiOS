import Foundation
import SwiftUI
import CommonCrypto
import CryptoKit
import Security

private struct AssistantCredential {
    private let salt="8eKgaeUkKnkS5SbBZ4lvQYzHdYA="
    let account:String
    let publicID:String
    init(account:String,publicID:String){self.account=account;self.publicID=publicID}
    private var key:[String:Any]{
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:(Bundle.main.bundleIdentifier ?? "Calix")+".character-choice",
         kSecAttrAccount as String:account]
    }
    func resident()->Curve25519.Signing.PrivateKey? {
        var q=key
        q[kSecReturnData as String]=true;q[kSecMatchLimit as String]=kSecMatchLimitOne
        var result:CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&result)==errSecSuccess,
              let bytes=result as? Data,
              let privateKey=try? Curve25519.Signing.PrivateKey(rawRepresentation:bytes),
              privateKey.publicKey.rawRepresentation.base64EncodedString()==publicID else{return nil}
        return privateKey
    }
    func derive(_ attempt:String)->Curve25519.Signing.PrivateKey? {
        guard (6...64).contains(attempt.utf8.count),let saltBytes=Data(base64Encoded:salt) else{return nil}
        var bytes=[UInt8](repeating:0,count:32)
        let count=attempt.utf8.count
        let status=attempt.withCString {input in
            saltBytes.withUnsafeBytes {raw in
                CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),input,count,raw.bindMemory(to:UInt8.self).baseAddress,saltBytes.count,CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),220_000,&bytes,32)
            }
        }
        guard status==kCCSuccess,let value=try? Curve25519.Signing.PrivateKey(rawRepresentation:Data(bytes)),
              value.publicKey.rawRepresentation.base64EncodedString()==publicID else{return nil}
        return value
    }
    func unlock(_ attempt:String)->Int {
        guard let k=derive(attempt) else{return 0}
        if resident() != nil {return 1}
        var q=key
        q[kSecValueData as String]=k.rawRepresentation
        q[kSecAttrAccessible as String]=kSecAttrAccessibleWhenUnlockedThisDeviceOnly
        let status=SecItemAdd(q as CFDictionary,nil)
        if status==errSecDuplicateItem {
            let attributes=[kSecValueData as String:k.rawRepresentation]
            return SecItemUpdate(key as CFDictionary,attributes as CFDictionary)==errSecSuccess ? 1:-1
        }
        return status==errSecSuccess ? 1:-1
    }
    func receipt(_ row:DeskRow)->DeskValue? {
        let message=["vesper-companion-v1",row.field("turn"),row.field("id"),row.field("action")].joined(separator:"|")
        guard let key=resident(),let signature=try? key.signature(for:Data(message.utf8)) else{return nil}
        return .text(signature.base64EncodedString())
    }
    func clear(){SecItemDelete(key as CFDictionary)}
}

enum AssistantPass {
    private static let device=AssistantCredential(account:"secondary-assistant-v1",publicID:"WJjS91e0MKwnmUDLXTQVT36hXWDsKG+c7UTbN55e60Y=")
    static func resident()->Curve25519.Signing.PrivateKey? { device.resident() }
    static func unlock(_ attempt:String)->Int { device.unlock(attempt) }
    static func receipt(_ row:DeskRow)->DeskValue? { device.receipt(row) }
    static func clear(){device.clear()}
    #if DEBUG
    static func validate()throws{
        let test=AssistantCredential(account:"calix-credential-fixture",publicID:"feucDhI87h+N+wkHdXBaXcNgRJnwX45mgURJBh0sUwU=")
        test.clear()
        defer{test.clear()}
        let order:DeskRow=["turn":.text("mobile"),"action":.text("name"),"id":.text("sample")]
        guard device.derive("incorrect-input")==nil,test.resident()==nil,
              test.unlock("wrong-code")==0,test.resident()==nil,
              test.unlock("VESPER-TEST-UNLOCK")==1,test.unlock("VESPER-TEST-UNLOCK")==1,
              let key=test.resident(),let signature=test.receipt(order)?.string,
              let proof=Data(base64Encoded:signature),
              key.publicKey.isValidSignature(proof,for:Data("vesper-companion-v1|mobile|sample|name".utf8)),
              !key.publicKey.isValidSignature(proof,for:Data("vesper-companion-v1|other|sample|name".utf8))
        else{throw ExchangeIssue.key}
        test.clear()
        guard test.resident()==nil else{throw ExchangeIssue.key}
    }
    #endif
}

struct CottageProfile:Codable {
    let who,name,region,sky:String
    let room:FurnishedRoom
    let presets:[String:FurnishedRoom]
    let memories:DeskRow
    let affinity:Int
    let day:String
    let used:[String]
    let seenDeparture:Bool
    init(_ game:Cottage){
        who=game.who;name=game.name;region=game.region;sky=game.sky
        room=game.room;presets=game.presets;memories=game.memories
        affinity=game.affinity;day=game.bondDay;used=game.used
        seenDeparture=game.seenDeparture
    }
}
extension Cottage {
    mutating func loadSecondary(_ snapshot:DeskRow) {
        let server=snapshot.subtree("workshop").object
        let active=server.field("who")
        let other=server.subtree("secondary").object
        guard let id=other["who"]?.string,["gana","clone"].contains(id),id != active else{return}
        var source=snapshot,workshop=server
        workshop.merge(other){_,new in new}
        source["workshop"] = .map(workshop)
        if let alt=Cottage(source) {secondary=CottageProfile(alt)}
    }
    mutating func select(_ id:String) {
        guard id != who,["clone","gana"].contains(id) else{return}
        var seed=Cottage()
        seed.who=id
        let alt=secondary ?? CottageProfile(seed)
        guard alt.who==id else{return}
        secondary=CottageProfile(self)
        who=id;name=alt.name;region=alt.region;sky=alt.sky;room=alt.room
        presets=alt.presets;memories=alt.memories;affinity=alt.affinity
        if bondDay != alt.day && studied {personalStats["claimedDay"] = .text(bondDay)}
        bondDay=alt.day;used=alt.used;seenDeparture=alt.seenDeparture
        if personalStats.field("mineSet").isEmpty {mine=regionID}
    }
}
struct AssistantChoice:View {
    let library:CalixLibrary
    @State private var preview=FriendBeat()
    @State private var pass=""
    @State private var unlocked=false
    @State private var working=false
    @State private var status=""
    @State private var newCode=false
    @FocusState private var input:Bool
    private var installed:Bool {library.desk.records.subtree("workshop")["who"].string=="gana"}
    private var current:String {library.desk.companionID ?? (installed ? "gana":"clone")}
    var body:some View {
        Form {
            Section("학습 어시스턴트") {
                choice("clone","클로네")
                if installed || unlocked {choice("gana","가나")}
            }
            if !unlocked {
                Section {
                    if newCode {
                        SecureField("히든 코드",text:$pass)
                            .textInputAutocapitalization(.never).autocorrectionDisabled().keyboardType(.asciiCapable).focused($input)
                            .onSubmit{accept()}.submitLabel(.done)
                            .disabled(working)
                            .task{input=true}
                        Button {accept()}label:{if working {ProgressView()}else{Text("확인")}}.disabled(working || pass.isEmpty)
                    } else {
                        Button {newCode=true} label:{Label("히든 코드 입력",systemImage:"key")}
                    }
                }
            }
            if !status.isEmpty {Section{Text(status).font(.subheadline).accessibilityLabel(status)}}
        }.navigationTitle("어시스턴트").navigationBarTitleDisplayMode(.inline)
            .onAppear{
                unlocked=AssistantPass.resident() != nil
                #if DEBUG
                if CalixScreenshot.page=="assistant-choice" {unlocked=true}
                #endif
            }
            .onDisappear{pass=""}
    }
    private func choice(_ id:String,_ title:String)->some View {
        Button{choose(id)}label:{
            HStack(spacing:18){
                CottageFriend(who:id,beat:preview,size:74).frame(width:88,height:114)
                Text(title).foregroundStyle(Color.primary).font(.headline)
                Spacer()
                if current==id {Image(systemName:"checkmark.circle.fill").foregroundStyle(.mint)}
            }.contentShape(Rectangle())
        }.accessibilityAddTraits(current==id ? .isSelected:[])
    }
    private func choose(_ id:String){
        guard id=="clone" || installed || unlocked else{return}
        let ok=library.revise {desk in
            desk.companionID=id
            desk.localRoom?.select(id)
            desk.connectedRoom?.select(id)
        }
        if ok {preview=FriendBeat(action:"greet")}
        status=ok ? "":"선택을 저장할 수 없습니다."
    }
    private func accept(){
        guard !working else{return}
        let inputValue=pass.trimmed
        input=false;working=true;pass="";status=""
        Task{
            let result=await Task.detached(priority:.userInitiated){AssistantPass.unlock(inputValue)}.value
            working=false
            if result==1 {unlocked=true;choose("gana");if status.isEmpty{status="가나를 선택했습니다."}}
            else{input=true;status=result==0 ? "코드가 일치하지 않습니다.":"기기에 저장할 수 없습니다."}
        }
    }
}
