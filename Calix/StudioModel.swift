import Foundation
import PDFKit
import CryptoKit
import SwiftUI
import UniformTypeIdentifiers

enum StudioIssue: String, LocalizedError {
    case invalid = "손상되었거나 지원하지 않는 문서입니다."
    case tooLarge = "문서 크기 또는 쪽수가 처리 한도를 초과했습니다."
    case password = "문서 암호를 확인하세요."
    case restricted = "문서 소유자가 이 작업을 제한했습니다."
    case noPage = "한 쪽 이상 남겨 두세요."
    case bounds = "쪽 범위를 확인하세요. 예시 1, 3-6"
    case output = "사본을 확인하지 못했습니다. 원본은 그대로입니다."
    case absent = "파일 앱에서 같은 문서를 다시 선택하세요."
    case conflict = "기존 문서와 내용이 다릅니다. 별도 문서로 열어 주세요."
    case store = "저장하지 못했습니다. 기기 잠금과 여유 공간을 확인하세요."
    case empty = "선택한 쪽에 추출 가능한 본문이 없습니다."
    var errorDescription: String? { rawValue }
}

// Page numbers in the model are zero-based. Only this codec accepts one-based input.
enum StudioRange {
    static func parse(_ raw:String, count:Int) throws -> [Int] {
        guard count > 0, count <= 20_000 else {throw StudioIssue.bounds}
        if raw.trimmed.isEmpty { return Array(0..<count) }
        var pages = [Int](), seen = Set<Int>()
        for part in raw.replacingOccurrences(of:"–",with:"-").split(separator:",",omittingEmptySubsequences:false) {
            let nums = part.split(separator:"-",omittingEmptySubsequences:false).map{String($0).trimmed}
            guard (1...2).contains(nums.count), let a=Int(nums[0]), let b=Int(nums.last ?? ""),
                  a>=1,b>=a,b<=count,b-a+1<=count-pages.count else {throw StudioIssue.bounds}
            for index in (a-1)..<b {
                guard seen.insert(index).inserted else {throw StudioIssue.bounds}
                pages.append(index)
            }
        }
        return pages
    }
}

struct ReadingPoint:Codable, Equatable {
    var pageIndex:Int
    var offset:Int
    var updatedAt:Int
    var aurora:Int
    var vesper:Int
    var valid:Bool {
        (0..<20000).contains(pageIndex) && (0...1_000_000).contains(offset)
        && (1...32_503_680_000_000).contains(updatedAt) && (0...1_000_000_000).contains(aurora)
        && (0...1_000_000_000).contains(vesper) && (aurora>0 || vesper>0)
    }
    static func merge(_ rows:[Self]) -> [Self] {
        let valid = rows.filter(\.valid)
        var matches = [Self]()
        for r in valid where !valid.contains(where:{
            $0.aurora>=r.aurora && $0.vesper>=r.vesper && ($0.aurora>r.aurora || $0.vesper>r.vesper)
        }) {
            if let k = matches.firstIndex(where:{$0.pageIndex==r.pageIndex && $0.offset==r.offset}) {
                matches[k].aurora = max(r.aurora,matches[k].aurora)
                matches[k].vesper = max(r.vesper,matches[k].vesper)
                matches[k].updatedAt = max(r.updatedAt,matches[k].updatedAt)
            } else { matches.append(r) }
        }
        return matches.sorted { $0.aurora == $1.aurora ? $0.vesper < $1.vesper : $0.aurora > $1.aurora }
    }
    static func advance(from rows:[Self], page:Int, offset:Int) -> Self {
        Self(pageIndex:page,offset:min(1_000_000,max(0,offset)),updatedAt:Int(Date().timeIntervalSince1970*1000),
             aurora:rows.map(\.aurora).max() ?? 0,vesper:min(1_000_000,(rows.map(\.vesper).max() ?? 0)+1))
    }
}
struct ReaderMark:Codable, Identifiable, Equatable {
    enum Style:String,Codable,CaseIterable {
        case highlight = "형광펜", underline = "밑줄", note = "메모", label = "글상자", ink = "필기"
    }
    var id = UUID()
    var page:Int
    var boxes:[CGRect]
    var kind:Style
    var tint = 0
    var quote = ""
    var note = ""
    var stroke:[CGPoint]?
    var size:CGFloat?
    static let palette:[UIColor] = [.systemYellow,.systemMint,.systemPink,.systemBlue,.systemPurple,.black]
    var color:UIColor { Self.palette.indices.contains(tint) ? Self.palette[tint] : .systemYellow }
    func attach(to target:PDFPage) {
        let applied = color.resolvedColor(with:UITraitCollection(userInterfaceStyle:.light))
        for (i,b) in boxes.enumerated() where b.width>0 && b.height>0 {
            let type:PDFAnnotationSubtype
            switch kind {
            case .highlight: type = .highlight
            case .underline: type = .underline
            case .note: type = .text
            case .label: type = .freeText
            case .ink: type = .ink
            }
            let rect = kind == .note ? CGRect(x:b.minX,y:b.maxY-22,width:22,height:22) : b
            let a = PDFAnnotation(bounds:rect,forType:type,withProperties:nil)
            a.userName = "Calix/" + id.uuidString
            a.color = applied
            a.shouldPrint = true
            if !note.isEmpty {a.contents = note}
            if kind == .label {
                a.font = UIFont.systemFont(ofSize:size ?? 15)
                a.fontColor = applied
                a.color = .clear
                let border = PDFBorder();border.lineWidth=0;a.border=border
            } else if kind == .ink, let stroke, let start = stroke.first {
                let path = UIBezierPath()
                path.move(to: start)
                for p in stroke.dropFirst() {path.addLine(to:p)}
                let border = PDFBorder();border.lineWidth = size ?? 2;a.border = border
                a.add(path)
            }
            if kind == .note && i>0 { break }
            target.addAnnotation(a)
        }
    }
}

struct ReaderCard: Codable, Identifiable {
    var id = UUID()
    var term:String
    var definition:String
    var page:Int
    var example:String
    var reviewed = false
    func tsv(title:String) -> String {
        func safe(_ s:String)->String {
            s.replacingOccurrences(of:"&",with:"&amp;").replacingOccurrences(of:"<",with:"&lt;")
             .replacingOccurrences(of:">",with:"&gt;").replacingOccurrences(of:"\"",with:"&quot;")
             .replacingOccurrences(of:"\t",with:" ").components(separatedBy:.newlines).joined(separator:"<br>")
        }
        return safe(term)+"\t"+safe(definition)+"<br>"+safe(example)+"<br>"+safe(title)+" p.\(page+1)"
    }
}
struct ReaderBook:Codable,Identifiable {
    let id:String
    var title:String
    var count:Int
    var lastOpened = Date()
    var visits:Int?
    var page = 0
    var offset = 0
    var zoom:CGFloat = 1
    var marks:[ReaderMark] = []
    var cards:[ReaderCard] = []
    var bookmarks:Set<Int> = []
    var recognized:[Int:String] = [:]
    var studyIDs:Set<UUID> = []
    var paperID:String?
    var estimated:Bool?
    var textFormat:String?
    var textAnchor:TextAnchor?
}
struct ReaderShelf:Codable {
    var books:[String:ReaderBook] = [:]
    var points:[String:[ReadingPoint]] = [:]
    var share = false
    var portableProgress:[String:[ReadingPoint]] {
        let eligible=points.filter {key,value in key.utf8.count==64 && key.utf8.allSatisfy{(48...57).contains($0)||(97...102).contains($0)} && (1...2).contains(value.count) && value.allSatisfy(\.valid)}
        let latest=eligible.sorted{($0.value.map(\.updatedAt).max() ?? 0)>($1.value.map(\.updatedAt).max() ?? 0)}.prefix(2048)
        return Dictionary(uniqueKeysWithValues:latest.map{($0.key,$0.value)})
    }
    mutating func receive(_ records:[String:[ReadingPoint]]) {
        for (id,rows) in records where id.count==64 && id.allSatisfy(\.isHexDigit) && rows.count<=2 {
            let next = ReadingPoint.merge((points[id] ?? [])+rows)
            guard (1...2).contains(next.count) else { continue }
            points[id] = next
            if next.count==1,let point=next.first,let entry=books[id],point.pageIndex < entry.count {
                books[id]?.page = point.pageIndex
                books[id]?.offset = point.offset
            }
        }
    }
}

struct ReaderBytes {
    static func eraseCopies(){
        guard let root=try? FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:false),
              let files=try? FileManager.default.contentsOfDirectory(at:root.appendingPathComponent("Interpreter",isDirectory:true),includingPropertiesForKeys:nil) else{return}
        for url in files where url.pathExtension=="pdf" || BoundText.formats.contains(url.pathExtension) {
            let key=url.deletingPathExtension().lastPathComponent
            if key.count==64 && key.allSatisfy(\.isHexDigit){try? FileManager.default.removeItem(at:url)}
        }
    }
    let data:Data
    let title:String
    let hash:String
    var bound:BoundText?
    init(data:Data,title:String) {
        self.data=data;self.title=title
        hash=SHA256.hash(data:data).map{String(format:"%02x",$0)}.joined()
    }
    static func file(_ hash:String,format:String?=nil) throws -> URL {
        let ext=format ?? "pdf"
        guard ext=="pdf" || BoundText.formats.contains(ext) else{throw StudioIssue.invalid}
        guard hash.count==64,hash.allSatisfy(\.isHexDigit) else {throw StudioIssue.invalid}
        var dir=try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true)
            .appendingPathComponent("Interpreter",isDirectory:true)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        var attr=URLResourceValues();attr.isExcludedFromBackup=true;try dir.setResourceValues(attr)
        return dir.appendingPathComponent(hash+"."+ext)
    }
    static func read(_ url:URL, matching expected:String? = nil) throws -> Self {
        let scoped=url.startAccessingSecurityScopedResource()
        defer {if scoped {url.stopAccessingSecurityScopedResource()}}
        let info=try url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey,.isSymbolicLinkKey])
        guard url.isFileURL, info.isRegularFile==true,info.isSymbolicLink != true else {throw StudioIssue.invalid}
        guard let size=info.fileSize,size>0,size<=512*1024*1024 else {throw StudioIssue.tooLarge}
        let ext=url.pathExtension.lowercased()
        guard ext=="pdf" || BoundText.formats.contains(ext) else{throw StudioIssue.invalid}
        if ext != "pdf" && size>64*1024*1024 {throw StudioIssue.tooLarge}
        let raw=try Data(contentsOf:url,options:.mappedIfSafe)
        guard raw.count==size else {throw StudioIssue.invalid}
        var source=Self(data:raw,title:url.deletingPathExtension().lastPathComponent)
        if let expected,source.hash != expected {throw StudioIssue.conflict}
        if ext != "pdf"{source.bound=try BoundText.bind(raw,format:ext,title:source.title)}
        return source
    }
    func store() throws {
        let path=try Self.file(hash,format:bound?.format)
        if FileManager.default.fileExists(atPath:path.path),
           let existing=try? Data(contentsOf:path,options:.mappedIfSafe),existing==data {return}
        try data.write(to:path,options:[.atomic,.completeFileProtection])
    }
    func document(_ password:String = "") throws -> PDFDocument {
        guard let doc=PDFDocument(data:bound?.paper ?? data) else {throw StudioIssue.invalid}
        if doc.isLocked && (password.isEmpty || !doc.unlock(withPassword:password)) {throw StudioIssue.password}
        guard (1...20_000).contains(doc.pageCount),doc.page(at:0) != nil else {throw StudioIssue.invalid}
        bound?.addOutline(doc)
        return doc
    }
}

struct FolioPage:Identifiable,Equatable {
    var id=UUID()
    let source:String
    let index:Int
    var turns=0
    var crop:CGRect?
    static func pages(_ source:String,count:Int)->[Self] { (0..<count).map{Self(source:source,index:$0)} }
}
struct FolioPlan {
    var pages:[FolioPage]
    var selected=Set<UUID>()
    private var previous:[[FolioPage]]=[]
    private var future:[[FolioPage]]=[]
    init(_ pages:[FolioPage]) { self.pages=pages }
    var canUndo:Bool { !previous.isEmpty }
    var canRedo:Bool { !future.isEmpty }
    var picked:[FolioPage] {pages.filter {selected.contains($0.id)}}
    mutating func set(_ next:[FolioPage]) throws {
        guard !next.isEmpty else {throw StudioIssue.noPage}
        guard next.count<=20_000 else {throw StudioIssue.tooLarge}
        guard next != pages else {return}
        previous.append(pages)
        if previous.count>max(2,min(40,100_000/next.count)){previous.removeFirst()}
        future=[];pages=next;selected.formIntersection(next.map(\.id))
    }
    mutating func undo() { if let p=previous.popLast(){future.append(pages);pages=p;selected=[]} }
    mutating func redo() { if let p=future.popLast(){previous.append(pages);pages=p;selected=[]} }
    mutating func insert(_ rows:[FolioPage],atSelection:Bool)throws{
        guard !rows.isEmpty else{throw StudioIssue.noPage}
        let position=atSelection ? (pages.lastIndex{selected.contains($0.id)} ?? pages.count-1)+1:pages.count
        var next=pages
        next.insert(contentsOf:rows,at:position)
        try set(next)
        selected=Set(rows.map(\.id))
    }
    mutating func move(_ from:IndexSet,to:Int)throws {
        guard (0...pages.count).contains(to),from.allSatisfy({pages.indices.contains($0)}) else {throw StudioIssue.bounds}
        var list=pages
        list.move(fromOffsets:from,toOffset:to)
        try set(list)
    }
    mutating func moveSelected(to position:Int)throws {
        guard !selected.isEmpty, (1...pages.count).contains(position) else {throw StudioIssue.bounds}
        var others=pages.filter{!selected.contains($0.id)}
        others.insert(contentsOf:picked,at:min(others.count,position-1))
        try set(others)
    }
    mutating func rotate(by turns:Int)throws {
        try set(pages.map { page in
            var p=page
            if selected.contains(page.id) {p.turns=(p.turns+turns+4)%4}
            return p
        })
    }
    mutating func duplicate() throws {
        var list=[FolioPage]()
        for p in pages {
            list.append(p)
            if selected.contains(p.id) {var copy=p;copy.id=UUID();list.append(copy)}
        }
        try set(list)
    }
}

struct StudioOutput:FileDocument,Identifiable {
    let id=UUID()
    let bytes:Data
    let name:String
    let type:UTType
    static var readableContentTypes:[UTType]{[.pdf,.png,.jpeg,.plainText,.tabSeparatedText,.data]}
    init(_ bytes:Data,_ name:String,_ type:UTType = .pdf) {self.bytes=bytes;self.name=name;self.type=type}
    init(configuration:ReadConfiguration) throws {
        guard let bytes=configuration.file.regularFileContents else {throw StudioIssue.invalid}
        self.init(bytes,"Calix",configuration.contentType)
    }
    func fileWrapper(configuration:WriteConfiguration) throws -> FileWrapper {
        let file=FileWrapper(regularFileWithContents:bytes)
        let ext=type.preferredFilenameExtension ?? "data"
        let title=name.replacingOccurrences(of:"/",with:"-").replacingOccurrences(of:":",with:"-")
        file.preferredFilename=title.lowercased().hasSuffix("."+ext) ? title:title+"."+ext
        return file
    }
}

struct StudioSource {
    let bytes:ReaderBytes
    let password:String
    var marks:[ReaderMark]
}
struct StudioRender {
    enum MarkMode:String,CaseIterable {case editable="편집 가능",burn="쪽에 고정",omit="제외"}
    var sources:[String:StudioSource]
    var pages:[FolioPage]
    var mode:MarkMode = .editable
    var compress=false
    var quality=0.78
    var forPrint=false

    func build() throws -> Data {
        guard !pages.isEmpty else {throw StudioIssue.noPage}
        guard pages.count<=20_000 else {throw StudioIssue.tooLarge}
        let result=PDFDocument()
        var docs=[String:PDFDocument]()
        for part in pages {
            try Task.checkCancellation()
            if docs[part.source] == nil {
                guard let source=sources[part.source] else {throw StudioIssue.invalid}
                let doc=try source.bytes.document(source.password)
                if forPrint {
                    guard doc.allowsPrinting else {throw StudioIssue.restricted}
                } else {
                    guard doc.allowsDocumentAssembly,doc.allowsCopying else {throw StudioIssue.restricted}
                }
                if mode != .omit {
                    for mark in source.marks { if let p=doc.page(at:mark.page) {mark.attach(to:p)} }
                }
                docs[part.source]=doc
            }
            guard let page=docs[part.source]?.page(at:part.index)?.copy() as? PDFPage else {throw StudioIssue.output}
            if let crop=part.crop {page.setBounds(crop,for:.cropBox)}
            page.rotation=(page.rotation+part.turns*90)%360
            result.insert(page,at:result.pageCount)
        }
        let data:Data
        if compress {
            data=try rasterize(result)
        } else {
            let options:[PDFDocumentWriteOption:Any] = mode == .burn ? [.burnInAnnotationsOption:true] : [:]
            guard let out=result.dataRepresentation(options:options) else {throw StudioIssue.output}
            data=out
        }
        try Task.checkCancellation()
        guard let check=PDFDocument(data:data),check.pageCount==pages.count,!check.isLocked else {throw StudioIssue.output}
        for i in pages.indices {
            guard let p=check.page(at:i),p.bounds(for:.mediaBox).width>0 else {throw StudioIssue.output}
        }
        return data
    }
    private func rasterize(_ doc:PDFDocument)throws->Data {
        let out=NSMutableData()
        guard let consumer=CGDataConsumer(data:out as CFMutableData),let ctx=CGContext(consumer:consumer,mediaBox:nil,nil) else {throw StudioIssue.output}
        for i in 0..<doc.pageCount {
            try Task.checkCancellation()
            try autoreleasepool {
                guard let p=doc.page(at:i) else {throw StudioIssue.output}
                let size=p.bounds(for:.cropBox).size
                let upright = p.rotation % 180 == 0 ? size : CGSize(width:size.height,height:size.width)
                guard upright.width>0,upright.height>0,max(upright.width,upright.height)<100000 else {throw StudioIssue.invalid}
                let scale=min(quality>0.75 ? 2:1.3,2304/max(upright.width,upright.height))
                let img=p.thumbnail(of:CGSize(width:upright.width*scale,height:upright.height*scale),for:.cropBox)
                guard let jpeg=img.jpegData(compressionQuality:quality),let raw=CGDataProvider(data:jpeg as CFData),
                      let image=CGImage(jpegDataProviderSource:raw,decode:nil,shouldInterpolate:true,intent:.defaultIntent) else {throw StudioIssue.output}
                var rect=CGRect(origin:.zero,size:upright)
                let box=NSData(bytes:&rect,length:MemoryLayout<CGRect>.size)
                ctx.beginPDFPage([kCGPDFContextMediaBox as String:box] as CFDictionary)
                ctx.draw(image,in:rect);ctx.endPDFPage()
            }
            if out.length>256*1024*1024 {throw StudioIssue.tooLarge}
        }
        ctx.closePDF()
        return out as Data
    }
}
