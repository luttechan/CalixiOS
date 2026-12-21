import Foundation
import UIKit
import PDFKit
import CoreText
import UniformTypeIdentifiers

struct TextLeaf {
    var chapter:Int
    var first:Int
    var last:Int
    var heading:String
    var paragraph:Int
}

struct BoundText {
    let paper:Data
    let leaves:[TextLeaf]
    let format:String

    static let formats=["epub","txt","docx"]
    static var supported:[UTType]{
        [.pdf,.plainText]+formats.compactMap{UTType(filenameExtension:$0)}
    }
    static func handles(_ url:URL)->Bool{
        url.isFileURL && (url.pathExtension.lowercased()=="pdf" || formats.contains(url.pathExtension.lowercased()))
    }
    static func bind(_ data:Data,format ext:String,title:String)throws->Self{
        let chapters=try TextChapter.parse(data,format:ext,name:title)
        let bounds=CGRect(x:0,y:0,width:384,height:582)
        let area=CGPath(rect:CGRect(x:27,y:44,width:330,height:492),transform:nil)
        let paragraph=NSMutableParagraphStyle()
        paragraph.lineSpacing=6;paragraph.paragraphSpacing=10
        paragraph.lineBreakMode = .byWordWrapping
        let attributes:[NSAttributedString.Key:Any]=[
            .font:UIFont.systemFont(ofSize:16),.foregroundColor:UIColor.black,.paragraphStyle:paragraph
        ]
        var leaves=[TextLeaf]()
        var interrupted=false
        let raw=UIGraphicsPDFRenderer(bounds:bounds).pdfData {ctx in
            for (c,chapter) in chapters.enumerated() where !chapter.paragraphs.isEmpty{
                let text=chapter.paragraphs.joined(separator:"\n")
                let value=NSAttributedString(string:text,attributes:attributes)
                let setter=CTFramesetterCreateWithAttributedString(value)
                var index=0,pg=0,margin=chapter.paragraphs[0].utf16.count+1
                while index<value.length{
                    if Task.isCancelled || leaves.count>=2500 {interrupted=true;return}
                    let frame=CTFramesetterCreateFrame(setter,CFRange(location:index,length:0),area,nil)
                    let range=CTFrameGetVisibleStringRange(frame)
                    if range.length<=0 {interrupted=true;return}
                    while index>=margin && pg+1<chapter.paragraphs.count{
                        pg+=1
                        margin+=chapter.paragraphs[pg].utf16.count+1
                    }
                    leaves.append(TextLeaf(chapter:c,first:index,last:index+range.length,heading:chapter.heading,paragraph:pg))
                    ctx.beginPage()
                    let label:[NSAttributedString.Key:Any]=[.font:UIFont.systemFont(ofSize:10,weight:.semibold),.foregroundColor:UIColor.darkGray]
                    (String(chapter.heading.prefix(40)) as NSString).draw(in:CGRect(x:27,y:17,width:300,height:14),withAttributes:label)
                    let count=String(leaves.count) as NSString
                    count.draw(at:CGPoint(x:357-count.size(withAttributes:label).width,y:550),withAttributes:label)
                    let context=ctx.cgContext
                    context.saveGState()
                    context.textMatrix = .identity
                    context.translateBy(x:0,y:bounds.height)
                    context.scaleBy(x:1,y:-1)
                    CTFrameDraw(frame,context)
                    context.restoreGState()
                    index+=range.length
                }
            }
        }
        try Task.checkCancellation()
        guard !interrupted,!leaves.isEmpty,raw.count<128*1024*1024 else{throw StudioIssue.tooLarge}
        return Self(paper:raw,leaves:leaves,format:ext)
    }
    func addOutline(_ pdf:PDFDocument){
        let root=PDFOutline()
        for (index,leaf) in leaves.enumerated() where leaf.first==0{
            if let page=pdf.page(at:index){
                let item=PDFOutline()
                item.label=leaf.heading
                item.destination=PDFDestination(page:page,at:CGPoint(x:0,y:page.bounds(for:.mediaBox).maxY))
                root.insertChild(item,at:root.numberOfChildren)
            }
        }
        pdf.outlineRoot=root
    }
    func page(for anchor:TextAnchor)->Int?{
        leaves.firstIndex{$0.chapter==anchor.chapter && $0.first<=anchor.position && $0.last>anchor.position}
            ?? leaves.firstIndex{$0.chapter==anchor.chapter && $0.paragraph==anchor.paragraph}
    }
    func anchor(page:Int)->TextAnchor?{
        guard leaves.indices.contains(page) else{return nil}
        let part=leaves[page]
        return TextAnchor(chapter:part.chapter,position:part.first,paragraph:part.paragraph)
    }
}
struct TextAnchor:Codable {
    let chapter,position,paragraph:Int
}
