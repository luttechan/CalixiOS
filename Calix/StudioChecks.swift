#if DEBUG
import SwiftUI
import PDFKit

enum StudioChecks {
    enum Failure: Error {case failed(String)}
    static func sample(_ title:String = "Research notes", count:Int = 5) -> ReaderBytes {
        let pdf=UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:480,height:680)).pdfData { ctx in
            for idx in 1...count {
                ctx.beginPage()
                let shade = idx%2==0 ? UIColor.systemIndigo:UIColor.systemTeal
                shade.setFill();UIRectFill(CGRect(x:34,y:45,width:7,height:30))
                let origin=CGPoint(x:56,y:46)
                ("\(title)   /   \(idx)" as NSString).draw(at:origin,withAttributes:[.font:UIFont.boldSystemFont(ofSize:22)])
                ("Spacing and long-term memory" as NSString).draw(at:CGPoint(x:36,y:110),withAttributes:[.font:UIFont.boldSystemFont(ofSize:25)])
                ("분산 학습과 기억의 지속성" as NSString).draw(at:CGPoint(x:36,y:151),withAttributes:[.font:UIFont.boldSystemFont(ofSize:19)])
                let words="Practice improves retention. Revisit the same material at intervals and compare your results. Record the elapsed time and the number of correct responses.\n\n분산 학습은 복습 간격에 따라 달라진다. 처음 읽은 날과 다시 읽은 날 사이의 간격을 기록하고 회상한 단어의 수를 비교했다."
                (words as NSString).draw(in:CGRect(x:36,y:201,width:398,height:235),withAttributes:[.font:UIFont.systemFont(ofSize:16)])
                for j in 0..<7 {shade.setFill();let h=CGFloat(20+(idx*19+j*16)%96);UIRectFill(CGRect(x:CGFloat(38+j*58),y:555-h,width:33,height:h))}
                ("Table \(idx)   •   Weekly retention" as NSString).draw(at:CGPoint(x:36,y:585),withAttributes:[.font:UIFont.systemFont(ofSize:15)])
            }
        }
        return ReaderBytes(data:pdf,title:title)
    }
    static func testEmbeddedJPEG(_ raw:Data)throws{
        guard let image=UIImage(data:raw)?.cgImage else{throw Failure.failed("bitmap")}
        let command="q 180 0 0 120 0 0 cm /Picture Do Q\n"
        let parts=[
            Data("<< /Type /Catalog /Pages 2 0 R >>".utf8),
            Data("<< /Type /Pages /Count 1 /Kids [3 0 R] >>".utf8),
            Data("<< /Type /Page /MediaBox [0 0 180 120] /Parent 2 0 R /Resources << /XObject << /Picture 4 0 R >> >> /Contents 5 0 R >>".utf8),
            Data("<< /Type /XObject /Subtype /Image /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Width \(image.width) /Height \(image.height) /Length \(raw.count) >>\nstream\n".utf8)+raw+Data("\nendstream".utf8),
            Data("<< /Length \(command.utf8.count) >>\nstream\n\(command)endstream".utf8)
        ]
        var bytes=Data("%PDF-1.4\n".utf8)
        var table="xref\n0 6\n0000000000 65535 f \n"
        for (i,value) in parts.enumerated(){
            table+=String(format:"%010d 00000 n \n",bytes.count)
            bytes.append(Data("\(i+1) 0 obj\n".utf8))
            bytes.append(value)
            bytes.append(Data("\nendobj\n".utf8))
        }
        bytes.append(Data((table+"trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n\(bytes.count)\n%%EOF\n").utf8))
        guard let doc=PDFDocument(data:bytes),let page=doc.page(at:0),let item=InlinePrint.extract(page).first,
              UIImage(data:item.thumbnail) != nil,item.bytes==raw else{throw Failure.failed("jpegStream")}
    }
    static func test() throws {
        let blue=UIGraphicsImageRenderer(size:CGSize(width:180,height:120)).jpegData(withCompressionQuality:0.9){ ctx in
            UIColor.systemTeal.setFill();ctx.fill(CGRect(x:0,y:0,width:180,height:120))
        }
        let sheet=try ScannedSheet.prepare(blue)
        let pages=try ScannedSheet.pdf([sheet,sheet],name:"Seminar",fitA4:true)
        let inspected=try pages.document()
        guard inspected.pageCount==2,let p0=inspected.page(at:0),p0.bounds(for:.mediaBox).size==CGSize(width:842,height:595),
              (try? ScannedSheet.pdf([],name:"Empty",fitA4:false))==nil,
              (try? ScannedSheet.pdf(Array(repeating:sheet,count:25),name:"Limit",fitA4:false))==nil,
              (try? ScannedSheet.prepare(Data("BAD".utf8)))==nil else{throw Failure.failed("scan")}
        let recognized=ReadingLab.newLines("기존 문장\n칼릭스\n칼릭스\nSpacing\n続きです",comparedTo:"기존문장\nspacing")
        guard recognized=="칼릭스\n続きです" else{throw Failure.failed("region")}
        try testEmbeddedJPEG(blue)
        var mix=FolioPlan(FolioPage.pages("first",count:4))
        mix.selected=[mix.pages[1].id]
        try mix.insert(FolioPage.pages(pages.hash,count:2),atSelection:true)
        guard mix.pages.count==6,mix.pages[2].source==pages.hash,mix.pages[3].index==1,
              mix.pages[4].source=="first",mix.pages[4].index==2,mix.picked.count==2 else{throw Failure.failed("insert")}
        mix.undo()
        guard mix.pages.count==4 else{throw Failure.failed("insertUndo")}
        let a=sample(count:304), b=sample("Methods",count:2)
        let pageSet=FolioPage.pages(a.hash,count:304)
        var plan=FolioPlan(pageSet)
        try plan.move(IndexSet(integer:303),to:0)
        plan.selected=[plan.pages[0].id]
        try plan.rotate(by:1)
        try plan.duplicate()
        plan.undo()
        guard plan.pages[0].index==303,plan.pages[0].turns==1,plan.canRedo else {throw Failure.failed("move")}
        plan.redo()
        guard plan.pages[0].id != plan.pages[1].id else {throw Failure.failed("duplicate")}
        try plan.set([plan.pages[0],FolioPage(source:b.hash,index:1),plan.pages[2]])
        do {try plan.set([]);throw Failure.failed("empty")} catch StudioIssue.noPage {}
        let mark=ReaderMark(page:303,boxes:[CGRect(x:36,y:430,width:180,height:16)],kind:.highlight,quote:"Practice",note:"Yellow")
        let sources=[a.hash:StudioSource(bytes:a,password:"",marks:[mark]),b.hash:StudioSource(bytes:b,password:"",marks:[])]
        var render=StudioRender(sources:sources,pages:plan.pages)
        let data=try render.build()
        guard let doc=PDFDocument(data:data),doc.pageCount==3,doc.page(at:0)?.rotation==90,
              doc.page(at:0)?.string?.contains("304")==true, doc.page(at:1)?.string?.contains("Methods")==true,
              doc.page(at:0)?.annotations.first?.contents == "Yellow",doc.page(at:2)?.annotations.isEmpty==true else {throw Failure.failed("merge,rotate,marks")}
        render.mode = .omit
        let clear=try render.build()
        guard PDFDocument(data:clear)?.page(at:0)?.annotations.isEmpty==true else {throw Failure.failed("omit")}
        render.mode = .burn
        let flat=try render.build()
        guard PDFDocument(data:flat)?.pageCount==3 else {throw Failure.failed("flatten")}
        render.compress=true
        let reduced=try render.build()
        guard PDFDocument(data:reduced)?.pageCount==3 else {throw Failure.failed("compression")}
        let old=try a.document()
        guard old.pageCount==304,old.page(at:303)?.rotation==0,old.page(at:303)?.annotations.isEmpty==true,
              ReaderBytes(data:a.data,title:"Another name").hash==a.hash,b.hash != a.hash else {throw Failure.failed("source")}
        guard try StudioRange.parse("1, 303-304",count:304)==[0,302,303] else {throw Failure.failed("range")}
        for bad in ["3-1","1,1","0","305","1,,2","5-"] {
            do {_ = try StudioRange.parse(bad,count:304); throw Failure.failed("bad range")} catch StudioIssue.bounds {}
        }
        let p=ReadingPoint(pageIndex:12,offset:84,updatedAt:1,aurora:1,vesper:0)
        let q=ReadingPoint.advance(from:[],page:2,offset:30)
        var shelf=ReaderShelf()
        let fileID=String(repeating:"a",count:64)
        shelf.points[fileID]=[p];shelf.points["/tmp/private.pdf"]=[q]
        shelf.receive([fileID:[q]])
        guard shelf.portableProgress.count==1,shelf.portableProgress[fileID]?.count==2,!shelf.share else{throw Failure.failed("privacy")}
        let conflict=ReadingPoint.merge([q,p])
        let resolved=ReadingPoint.advance(from:conflict,page:12,offset:84)
        guard conflict.count==2,ReadingPoint.merge(conflict+[resolved])==[resolved] else {throw Failure.failed("progress")}
        let line=ReaderCard(term:"Term\tA",definition:"A\nB",page:42,example:"<demo>").tsv(title:"Example")
        guard line.split(separator:"\t").count==2,!line.contains("\n"),line.contains("43") else {throw Failure.failed("Anki")}
        do {_ = try ReaderBytes(data:Data("BAD".utf8),title:"Bad").document(); throw Failure.failed("bad pdf")} catch StudioIssue.invalid {}
    }
}
#endif
