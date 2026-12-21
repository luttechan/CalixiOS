import Foundation
import Compression

// Read XML parts in memory. No filesystem extraction, embedded media or network requests.
struct BookContainer {
    private struct Part {
        let method:Int
        let check:UInt32
        let length:Int
        let body:Range<Int>
    }
    private var files:[String:Part]=[:]
    private let bytes:Data
    private var remaining=16*1024*1024
    static let maxPart=8*1024*1024
    static func path(_ href:String,from directory:String="") throws ->String{
        guard let decoded=href.removingPercentEncoding,!decoded.hasPrefix("/"),
              !decoded.contains("\\"),!decoded.contains(":"),!decoded.utf8.contains(0) else{throw StudioIssue.invalid}
        var tokens=directory.split(separator:"/").map(String.init)
        for piece in decoded.split(separator:"/"){
            if piece==".."{guard !tokens.isEmpty else{throw StudioIssue.invalid};tokens.removeLast()}
            else if piece != "."{tokens.append(String(piece))}
        }
        return tokens.joined(separator:"/")
    }
    init(_ raw:Data)throws {
        guard (22...64*1024*1024).contains(raw.count) else{throw StudioIssue.tooLarge}
        let data=raw.startIndex==0 ? raw:Data(raw)
        bytes=data
        func half(_ n:Int)->Int{Int(data[n]) | (Int(data[n+1])<<8)}
        func word(_ n:Int)->Int{half(n) | (half(n+2)<<16)}
        let floor=max(0,data.count-65557)
        guard let end=stride(from:data.count-22,through:floor,by:-1).first(where:{word($0)==0x06054b50 && $0+22+half($0+20)==data.count}),
              word(end+4)==0,half(end+8)==half(end+10) else{throw StudioIssue.invalid}
        let count=half(end+10)
        let central=word(end+16)
        guard (1...8192).contains(count),central+word(end+12)==end else{throw StudioIssue.invalid}
        var item=central
        for _ in 0..<count{
            try Task.checkCancellation()
            guard item+46<=end,word(item)==0x02014b50 else{throw StudioIssue.invalid}
            let n=half(item+28)
            let next=item+46+n+half(item+30)+half(item+32)
            let offset=word(item+42)
            let packed=word(item+20)
            let length=word(item+24)
            let method=half(item+10)
            guard next<=end,(1...2048).contains(n),offset+30+n<=central,word(offset)==0x04034b50,
                  half(offset+26)==n,half(offset+8)==method,half(item+8)&1==0,half(offset+6)&1==0,
                  data[(item+46)..<(item+46+n)]==data[(offset+30)..<(offset+30+n)],
                  let name=String(data:data[(item+46)..<(item+46+n)],encoding:.utf8) else{throw StudioIssue.invalid}
            let first=offset+30+n+half(offset+28)
            guard first+packed<=central else{throw StudioIssue.invalid}
            if !name.hasSuffix("/"){
                let key=try Self.path(name.replacingOccurrences(of:"%",with:"%25"))
                guard files[key]==nil else{throw StudioIssue.invalid}
                files[key]=Part(method:method,check:UInt32(word(item+16)),length:length,body:first..<(first+packed))
            }
            item=next
        }
        guard item==end else{throw StudioIssue.invalid}
    }
    private static let table:[UInt32]=(0..<256).map{i in
        var value=UInt32(i)
        for _ in 0..<8{value=value & 1 != 0 ? (value>>1)^0xedb88320:value>>1}
        return value
    }
    mutating func load(_ name:String)throws->Data{
        guard let part=files[name],part.length>0,!part.body.isEmpty else{throw StudioIssue.invalid}
        guard part.length<=Self.maxPart,part.length<=remaining else{throw StudioIssue.tooLarge}
        remaining-=part.length
        let output:Data
        switch part.method{
        case 0:
            guard part.length==part.body.count else{throw StudioIssue.invalid}
            output=bytes.subdata(in:part.body)
        case 8:
            var result=Data(count:part.length+1)
            let source=bytes
            let written=result.withUnsafeMutableBytes{raw in
                source.withUnsafeBytes{original -> Int in
                    guard let dst=raw.bindMemory(to:UInt8.self).baseAddress,
                          let src=original.bindMemory(to:UInt8.self).baseAddress else{return 0}
                    return compression_decode_buffer(dst,raw.count,src.advanced(by:part.body.lowerBound),part.body.count,nil,COMPRESSION_ZLIB)
                }
            }
            guard written==part.length else{throw StudioIssue.invalid}
            result.removeLast()
            output=result
        default:throw StudioIssue.invalid
        }
        var digest=UInt32.max
        for b in output{digest=(digest>>8)^Self.table[Int((digest^UInt32(b))&255)]}
        guard ~digest==part.check else{throw StudioIssue.invalid}
        return output
    }
}

private final class MarkupText:NSObject,XMLParserDelegate {
    enum Kind {case word,book,index,chapter}
    let kind:Kind
    private var insideText=false
    private var skipping=0
    private var size=0
    private var depth=0
    private var failed=false
    var file=""
    var manifest=[String:String]()
    var order=[String]()
    var content=""
    var heading=""
    private var titleTag=""
    init(_ kind:Kind,_ bytes:Data)throws{
        self.kind=kind
        super.init()
        guard var source=String(data:bytes,encoding:.utf8),!source.localizedCaseInsensitiveContains("<!ENTITY"),
              !source.utf8.contains(0) else{throw StudioIssue.invalid}
        if kind == .chapter {
            source=source.replacingOccurrences(of:"&nbsp;",with:"&#160;")
            source=source.replacingOccurrences(of:"&mdash;",with:"—")
        }
        let parser=XMLParser(data:Data(source.utf8))
        parser.shouldProcessNamespaces=false
        parser.shouldResolveExternalEntities=false
        parser.externalEntityResolvingPolicy = .never
        parser.delegate=self
        guard parser.parse(),!failed,depth==0 else{throw StudioIssue.invalid}
    }
    private func append(_ text:String,_ parser:XMLParser){
        size+=text.utf8.count
        if size>BookContainer.maxPart || Task.isCancelled{failed=true;parser.abortParsing();return}
        content+=text
    }
    private func tag(_ name:String)->String{String(name.split(separator:":").last ?? "").lowercased()}
    func parser(_ parser: XMLParser,didStartElement name:String,namespaceURI:String?,qualifiedName:String?,attributes attrs:[String:String]){
        depth+=1
        guard depth<=128,!Task.isCancelled else{failed=true;parser.abortParsing();return}
        if skipping>0{skipping+=1;return}
        let t=tag(name)
        switch kind{
        case .index:if t=="rootfile",file.isEmpty {file=attrs["full-path"] ?? ""}
        case .book:
            if t=="item",let id=attrs["id"],let href=attrs["href"],let mime=attrs["media-type"],["application/xhtml+xml","text/html"].contains(mime){
                manifest[id]=href
            }
            if t=="itemref",attrs["linear"] != "no",let id=attrs["idref"]{order.append(id)}
        case .word:
            if ["del","instrtext","drawing","object","txbxcontent","script"].contains(t){skipping=1}
            else if t=="t"{insideText=true}
            else if t=="tab"{append("\t",parser)}
            else if t=="br" || t=="cr"{append("\n",parser)}
        case .chapter:
            if ["script","style","svg","noscript","iframe","template","head","nav","rt"].contains(t){skipping=1}
            else if t=="body"{insideText=true}
            else if t=="br"{append("\n",parser)}
            else if (t=="h1" || t=="h2") && heading.isEmpty {titleTag=t}
        }
    }
    func parser(_ parser:XMLParser,foundCharacters text:String){
        if skipping==0 && insideText{
            append(text,parser)
            if !titleTag.isEmpty && heading.utf8.count<512{heading+=String(text.prefix(160))}
        }
    }
    func parser(_ parser:XMLParser,foundCDATA data:Data){if let value=String(data:data,encoding:.utf8){self.parser(parser,foundCharacters:value)}}
    func parser(_ parser:XMLParser,didEndElement name:String,namespaceURI:String?,qualifiedName:String?){
        depth-=1
        if skipping>0{skipping-=1;return}
        let t=tag(name)
        if kind == .word{
            if t=="t"{insideText=false}
            if t=="p"{append("\n",parser)}
        }else if kind == .chapter{
            if t=="body"{insideText=false}
            if titleTag==t{titleTag=""}
            if ["p","li","div","blockquote","h1","h2","h3","h4","h5","tr","section"].contains(t){append("\n",parser)}
        }
    }
}

struct TextChapter {
    let heading:String
    let paragraphs:[String]
    init(_ title:String,_ raw:String){
        heading=String(title.trimmed.prefix(96))
        paragraphs=raw.split(whereSeparator:{$0.isNewline}).map{String($0).trimmed}.filter{!$0.isEmpty}
    }
    static func parse(_ data:Data,format ext:String,name:String)throws->[TextChapter]{
        let result:[TextChapter]
        switch ext{
        case "txt":
            guard data.count<=BookContainer.maxPart else{throw StudioIssue.tooLarge}
            let utf16=data.starts(with:[0xfe,0xff]) || data.starts(with:[0xff,0xfe])
            guard let text=String(data:data,encoding:utf16 ? .utf16:.utf8),!text.contains("\u{0000}") else{throw StudioIssue.invalid}
            result=[TextChapter(name,text.trimmingCharacters(in:CharacterSet(charactersIn:"\u{feff}")))]
        case "docx":
            var parts=try BookContainer(data)
            let doc=try MarkupText(.word,parts.load("word/document.xml"))
            result=[TextChapter(name,doc.content)]
        case "epub":
            var parts=try BookContainer(data)
            let container=try MarkupText(.index,parts.load("META-INF/container.xml"))
            let package=try BookContainer.path(container.file)
            let parent=String(package.split(separator:"/").dropLast().joined(separator:"/"))
            let book=try MarkupText(.book,parts.load(package))
            guard book.order.count<=1500 else{throw StudioIssue.tooLarge}
            var chapters=[TextChapter]()
            for id in book.order{
                try Task.checkCancellation()
                guard let href=book.manifest[id],let fragment=href.split(separator:"#").first else{continue}
                let path=try BookContainer.path(String(fragment),from:parent)
                let doc=try MarkupText(.chapter,parts.load(path))
                let chapter=TextChapter(doc.heading.trimmed.isEmpty ? "\(chapters.count+1)장":doc.heading,doc.content)
                if !chapter.paragraphs.isEmpty{chapters.append(chapter)}
            }
            result=chapters
        default:throw StudioIssue.invalid
        }
        guard result.contains(where:{!$0.paragraphs.isEmpty}) else{throw StudioIssue.empty}
        let paragraphCount=result.reduce(0){$0+$1.paragraphs.count}
        let units=result.reduce(0){acc,chapter in acc+chapter.paragraphs.reduce(0){$0+$1.utf16.count}}
        guard paragraphCount<=60_000,units<=1_500_000 else{throw StudioIssue.tooLarge}
        return result
    }
}
