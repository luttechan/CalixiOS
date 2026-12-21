import SwiftUI
import PDFKit

struct ReaderHit:Identifiable {
    let page:Int
    var id:Int {page}
    var count:Int
    var excerpt:String
    var fromOCR:Bool
}
struct TocRow:Identifiable {
    let id:Int
    let level:Int
    let page:Int
    let title:String
}
struct StudioIndex:View {
    @Bindable var session:ReaderSession
    let mode:ReaderSession.Panel
    @State private var segment=0
    @State private var edit:ReaderMark?
    @State private var query=""
    @State private var hits:[ReaderHit]=[]
    @State private var visited=0
    @State private var outline:[TocRow]=[]
    private var books:[Int] {session.book.bookmarks.sorted()}
    private func walkOutline()->[TocRow] {
        var seen=Set<ObjectIdentifier>()
        var rows=[TocRow]()
        func visit(_ parent:PDFOutline,level:Int) {
            guard level<16,seen.count<3000,seen.insert(ObjectIdentifier(parent)).inserted else {return}
            for i in 0..<min(3000,parent.numberOfChildren) {
                guard seen.count<3000,let next=parent.child(at:i) else {break}
                if let p=next.destination?.page ?? (next.action as? PDFActionGoTo)?.destination.page {
                    let n=session.document.index(for:p)
                    if n < session.total {rows.append(TocRow(id:rows.count,level:level,page:n,title:next.label ?? "\(n+1)쪽"))}
                }
                visit(next,level:level+1)
            }
        }
        if let root=session.document.outlineRoot {visit(root,level:0)}
        return rows
    }
    private var pageGrid:some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVGrid(columns:[GridItem(.adaptive(minimum:94))],spacing:18) {
                    ForEach(0..<session.total,id:\.self) { k in
                        Button {session.jump(k)} label:{
                            VStack {
                                PaperThumbnail(pdf:session.document,index:k,width:90)
                                    .overlay(RoundedRectangle(cornerRadius:4).stroke(k==session.book.page ? Color.accentColor:.clear,lineWidth:3))
                                Label("\(k+1)",systemImage:books.contains(k) ? "bookmark.fill":"doc").font(.caption.monospacedDigit())
                            }
                        }.id(k)
                    }
                }.padding()
            }.onAppear {proxy.scrollTo(session.book.page,anchor:.center)}
        }
    }
    private var index:some View {
        VStack {
            Picker("탐색",selection:$segment) {
                Text("모든 쪽").tag(0);Text("목차").tag(1);Text("책갈피").tag(2)
            }.pickerStyle(.segmented).padding(.horizontal)
            if segment==0 {pageGrid}
            else if segment==1 {
                List(outline){ r in
                    Button{session.jump(r.page)} label:{
                        HStack{Text(r.title);Spacer();Text("\(r.page+1)").foregroundStyle(.secondary)}
                    }.padding(.leading,CGFloat(min(4,r.level))*12)
                }.overlay{if outline.isEmpty {ContentUnavailableView("목차 없음",systemImage:"list.bullet")}}
            } else {
                List {
                    Button {toggleBookmark()} label:{
                        Label(books.contains(session.book.page) ? "현재 쪽 책갈피 해제":"현재 쪽에 책갈피",systemImage:"bookmark")
                    }
                    ForEach(books,id:\.self){ n in
                        Button{session.jump(n)}label:{Text("\(n+1)쪽")}
                            .swipeActions{Button("삭제",role:.destructive){session.book.bookmarks.remove(n);session.persist()}}
                    }
                }
            }
        }.onAppear{outline=walkOutline()}
    }
    private func toggleBookmark() {
        if session.book.bookmarks.contains(session.book.page){session.book.bookmarks.remove(session.book.page)}
        else {session.book.bookmarks.insert(session.book.page)}
        session.persist()
    }
    private var results:some View {
        List {
            if !query.trimmed.isEmpty {
                let count=hits.reduce(0){$0+$1.count}
                LabeledContent("검색 결과",value:"\(count)건")
                if visited<session.total {ProgressView(value:Double(visited),total:Double(session.total))}
                ForEach(hits){ hit in
                    Button{
                        session.jump(hit.page,to:query.trimmed)
                        if hit.fromOCR {session.openPanel = .text}
                    } label:{
                        VStack(alignment:.leading,spacing:6){
                            Text("\(hit.page+1)쪽    \(hit.count)건"+(hit.fromOCR ? "  OCR":"")).font(.caption.weight(.medium))
                            Text(hit.excerpt).lineLimit(4).foregroundStyle(.primary)
                        }
                    }
                }
            }
        }.searchable(text:$query,placement:.navigationBarDrawer(displayMode:.always),prompt:"문서에서 검색")
            .task(id:query){await search()}
    }
    private func search() async {
        let word=query.trimmed
        visited=0;hits=[]
        guard !word.isEmpty,session.copyable else {return}
        try? await Task.sleep(for:.milliseconds(220))
        guard !Task.isCancelled else {return}
        var collected=[ReaderHit]()
        for i in 0..<session.total {
            if Task.isCancelled {return}
            autoreleasepool {
                let body=session.document.page(at:i)?.string ?? ""
                let ocr=session.book.recognized[i] ?? ""
                let content=body+"\n"+ocr
                var low=content.startIndex, n=0, sample=""
                while low < content.endIndex,let match=content.range(of:word,options:.caseInsensitive,range:low..<content.endIndex) {
                    if n==0 { sample=String(content[..<match.lowerBound].suffix(52))+String(content[match.lowerBound...].prefix(word.count+76)) }
                    n+=1
                    guard low<match.upperBound else {break}
                    low=match.upperBound
                }
                if n>0 {collected.append(ReaderHit(page:i,count:n,excerpt:sample.trimmed,fromOCR:body.range(of:word,options:.caseInsensitive)==nil))}
            }
            if i%8==0 || i==session.total-1 {
                visited=i+1;hits.append(contentsOf:collected);collected.removeAll()
                await Task.yield()
            }
        }
    }
    private var annotations:some View {
        List {
            if let mark=session.lastRemoved {
                Button("삭제 실행 취소",systemImage:"arrow.uturn.backward"){session.apply(mark)}
            }
            ForEach(session.book.marks.sorted{$0.page<$1.page}) { m in
                HStack {
                    Button{session.jump(m.page,area:m.boxes.first)}label:{
                        VStack(alignment:.leading,spacing:7) {
                            HStack{Circle().fill(Color(m.color)).frame(width:10,height:10);Text("\(m.page+1)쪽   "+m.kind.rawValue).font(.caption)}
                            if !m.quote.isEmpty { Text(m.quote).lineLimit(3) }
                            if !m.note.isEmpty { Text(m.note).font(.subheadline).foregroundStyle(.secondary) }
                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Button{edit=m}label:{Image(systemName:"pencil")}.buttonStyle(.borderless).accessibilityLabel("수정")
                }.swipeActions{ Button("삭제",role:.destructive){session.apply(m,delete:true)} }
            }
        }.overlay{if session.book.marks.isEmpty && session.lastRemoved==nil {ContentUnavailableView("표시한 문장 없음",systemImage:"highlighter")}}
         .sheet(item:$edit){m in NavigationStack {MarkEditor(session:session,mark:m)}}
    }
    var body:some View {
        switch mode {
        case .index:index
        case .search:results
        case .marks:annotations
        default:
            List {
                Section("이어서 읽을 위치") {
                    ForEach(session.conflicts,id:\.updatedAt) { point in
                        Button {session.resolve(point)}label:{
                            VStack(alignment:.leading) {
                                Text("\(point.pageIndex+1)쪽   \(point.offset/10000)%")
                                Text(Date(timeIntervalSince1970:Double(point.updatedAt)/1000),format:.dateTime.year().month().day().hour().minute()).font(.footnote)
                            }
                        }.disabled(point.pageIndex>=session.total)
                    }
                }
            }
        }
    }
}

struct MarkEditor:View {
    let session:ReaderSession
    @State var mark:ReaderMark
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        Form {
            if !mark.quote.isEmpty {Section("원문"){Text(mark.quote).textSelection(.enabled)}}
            Section("메모"){ TextEditor(text:$mark.note).frame(minHeight:120) }
            SwatchRow(choice:$mark.tint)
            if mark.kind == .label {Stepper("글자 크기 \(Int(mark.size ?? 15))",value:Binding(get:{mark.size ?? 15},set:{mark.size=$0}),in:9...42)}
            if session.book.marks.contains(where:{$0.id==mark.id}) {
                Button("삭제",role:.destructive){session.apply(mark,delete:true);dismiss()}
            }
        }.navigationTitle("표시 편집").navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.confirmationAction){Button("저장"){session.apply(mark);dismiss()}.disabled(mark.note.count>4000 || (mark.kind == .label && mark.note.trimmed.isEmpty))}}
    }
}
struct SwatchRow:View {
    @Binding var choice:Int
    var body:some View {
        HStack {
            ForEach(ReaderMark.palette.indices,id:\.self){ k in
                Button {choice=k} label:{
                    Circle().fill(Color(ReaderMark.palette[k])).frame(width:31,height:31)
                        .overlay(Circle().stroke(choice==k ? Color.primary:.secondary.opacity(0.3),lineWidth:choice==k ? 3:1))
                        .frame(maxWidth:.infinity,minHeight:44)
                }.buttonStyle(.plain).accessibilityLabel(["노랑","민트","분홍","파랑","보라","검정"][k]).accessibilityAddTraits(choice==k ? .isSelected:[])
            }
        }
    }
}

struct StudioPen:View {
    let session:ReaderSession
    @State private var choice=3
    @State private var width=2.0
    @State private var image:UIImage?
    @State private var line=[CGPoint]()
    @State private var strokes=[ReaderMark]()
    @State private var label=false
    @State private var text=""
    @State private var point:CGPoint?
    @Environment(\.dismiss) private var dismiss
    private func local(_ p:CGPoint,size:CGSize,page:PDFPage) -> CGPoint {
        let x=p.x/size.width, y=p.y/size.height
        let r=page.bounds(for:.cropBox)
        let u:CGPoint
        switch (page.rotation+360)%360 {
        case 90:u=CGPoint(x:y,y:x)
        case 180:u=CGPoint(x:1-x,y:y)
        case 270:u=CGPoint(x:1-y,y:1-x)
        default:u=CGPoint(x:x,y:1-y)
        }
        return CGPoint(x:r.minX+min(1,max(0,u.x))*r.width,y:r.minY+min(1,max(0,u.y))*r.height)
    }
    private func add(_ page:PDFPage,size:CGSize){
        guard !line.isEmpty,strokes.count+session.book.marks.count<2000 else {return}
        let points=line.map{local($0,size:size,page:page)}
        var item=ReaderMark(page:session.book.page,boxes:[page.bounds(for:.cropBox)],kind:.ink,tint:choice)
        item.stroke=points;item.size=width
        if label,let anchor=points.first {
            let box=page.bounds(for:.cropBox)
            let w=min(220,box.width), h=min(86,box.height)
            item.boxes=[CGRect(x:min(anchor.x,box.maxX-w),y:max(box.minY,anchor.y-h),width:w,height:h)]
            item.kind = .label;item.note=String(text.prefix(300));item.size=15;item.stroke=nil
            if item.note.trimmed.isEmpty {return}
        }
        strokes.append(item)
        item.attach(to:page)
        refresh(page)
    }
    private func refresh(_ p:PDFPage){image=p.thumbnail(of:CGSize(width:1080,height:1480),for:.cropBox)}
    private func revert(_ p:PDFPage) {
        if let last=strokes.popLast() {
            for a in p.annotations where a.userName=="Calix/"+last.id.uuidString {p.removeAnnotation(a)}
            refresh(p)
        }
    }
    @State private var draft:PDFPage?
    var body:some View {
        VStack {
            Picker("도구",selection:$label){Text("펜").tag(false);Text("글상자").tag(true)}.pickerStyle(.segmented)
            SwatchRow(choice:$choice)
            if label {TextField("입력 후 원하는 위치를 누르세요",text:$text).textFieldStyle(.roundedBorder)}
            else {Slider(value:$width,in:1...10,step:1).accessibilityLabel("굵기")}
            if let draft,let image {
                Image(uiImage:image).resizable().scaledToFit()
                    .overlay {
                        GeometryReader{ geo in
                            Path {p in if let a=line.first {p.move(to:a);p.addLines(line)}}
                                .stroke(Color(ReaderMark.palette[choice]),lineWidth:width*geo.size.width/max(1,draft.bounds(for:.cropBox).width))
                                .frame(maxWidth:.infinity,maxHeight:.infinity).contentShape(Rectangle())
                                .gesture(DragGesture(minimumDistance:0).onChanged{g in
                                    if line.count<12000 {line.append(g.location)}
                                }.onEnded { _ in add(draft,size:geo.size);line=[] })
                        }
                    }
            }
            Spacer()
            HStack {
                Button("실행 취소"){if let draft{revert(draft)}}.disabled(strokes.isEmpty)
                Spacer()
                Button("필기 적용"){
                    for mark in strokes { session.apply(mark) }
                    dismiss()
                }.buttonStyle(.borderedProminent).tint(Color(red:0.23,green:0.30,blue:0.76)).foregroundStyle(.white).disabled(strokes.isEmpty)
            }
        }.padding().task {
            if let p=session.page?.copy() as? PDFPage {draft=p;refresh(p)}
        }
    }
}
