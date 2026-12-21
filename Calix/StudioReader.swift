import SwiftUI
import PDFKit
import UniformTypeIdentifiers
import Translation

@MainActor @Observable final class ReaderSession {
    let library:CalixLibrary
    var book:ReaderBook
    var view:PDFView
    var source:StudioSource
    var selecting=""
    var error=""
    var lastRemoved:ReaderMark?
    var dirty=false
    var annotation:ReaderMark?
    var conflict=false
    var selectedRange:String = ""
    var openPanel:Panel?
    var studyOwned:UUID?
    var fitWidth=false
    var ready=false
    var saveLater:Task<Void,Never>?
    enum Panel:String,Identifiable {
        case index="탐색", search="검색", marks="표시", cards="단어장", tools="문서 편집", print="인쇄", review="학습 도구", ocr="문자 인식", note="표시 편집", text="본문", position="읽던 위치", annotate="페이지 필기"
        var id:Self { self }
    }
    var document:PDFDocument { view.document! }
    var total:Int { document.pageCount }
    var page:PDFPage? { document.page(at:book.page) }
    var linked:Bool {library.data.focus.map{book.studyIDs.contains($0.id)} ?? false}
    var copyable:Bool {document.allowsCopying}
    var editable:Bool {document.allowsCommenting}
    var conflicts:[ReadingPoint] {library.data.readerShelf?.points[book.id] ?? []}
    init(_ library:CalixLibrary,_ bytes:ReaderBytes,_ password:String="",paper:String?=nil) throws {
        self.library=library
        let pdf=try bytes.document(password)
        var entry=library.data.readerShelf?.books[bytes.hash] ?? ReaderBook(id:bytes.hash,title:bytes.title,count:pdf.pageCount)
        entry.count=pdf.pageCount
        entry.textFormat=bytes.bound?.format
        entry.lastOpened=Date()
        entry.visits=(entry.visits ?? 0)+1
        if let paper {entry.paperID=paper}
        entry.page = min(max(0,entry.page),pdf.pageCount-1)
        if let anchor=entry.textAnchor,let page=bytes.bound?.page(for:anchor){entry.page=page}
        let points=bytes.bound==nil ? library.data.readerShelf?.points[bytes.hash] ?? []:[]
        if points.count==1,let p=points.first,p.pageIndex<pdf.pageCount {entry.page=p.pageIndex;entry.offset=p.offset}
        self.conflict=points.count>1
        self.book=entry
        self.source=StudioSource(bytes:bytes,password:password,marks:entry.marks)
        let widget=PDFView()
        widget.displayMode = .singlePageContinuous
        widget.displayDirection = .vertical
        widget.displaysPageBreaks=true
        widget.backgroundColor = .secondarySystemGroupedBackground
        widget.document=pdf
        widget.autoScales=true
        self.view=widget
        for mark in entry.marks {
            if let pg=pdf.page(at:mark.page) { mark.attach(to:pg) }
        }
    }
    func begin() {
        guard !ready else {return}
        view.layoutIfNeeded()
        let old=book
        if old.zoom>1 {view.scaleFactor=min(view.maxScaleFactor,view.scaleFactorForSizeToFit*old.zoom)}
        go(old.page,offset:old.offset)
        if conflict {openPanel = .position}
        ready=true
        persist()
    }
    func go(_ number:Int,offset:Int=0,area:CGRect?=nil) {
        guard let pg=document.page(at:number) else {return}
        book.page=number
        book.offset=offset
        let rect=pg.bounds(for:.cropBox)
        if let area {view.go(to:area,on:pg)}
        else {
            let point=CGPoint(x:rect.minX,y:rect.maxY-rect.height*CGFloat(offset)/1_000_000)
            view.go(to:PDFDestination(page:pg,at:point))
        }
    }
    func jump(_ index:Int,to needle:String?=nil,area:CGRect?=nil) {
        openPanel=nil
        go(index,area:area)
        view.highlightedSelections = nil
        if let needle, !needle.isEmpty,let page,let text=page.string {
            let range=(text as NSString).range(of:needle,options:.caseInsensitive)
            if range.location != NSNotFound,let sel=page.selection(for:range) {
                sel.color = .systemOrange.withAlphaComponent(0.48)
                view.highlightedSelections=[sel];view.go(to:sel.bounds(for:page),on:page)
            }
        }
    }
    func updatePosition() {
        guard ready,let pg=view.currentPage else {return}
        let n=document.index(for:pg)
        guard (0..<total).contains(n) else {return}
        let box=pg.bounds(for:.cropBox)
        let visible=view.convert(view.bounds,to:pg)
        if box.height>0 {
            let ratio=(box.maxY-visible.maxY)/box.height
            if ratio.isFinite {book.offset=Int(max(0,min(1,ratio))*1_000_000)}
        }
        book.page=n
        if view.scaleFactorForSizeToFit>0 {book.zoom=max(1,view.scaleFactor/view.scaleFactorForSizeToFit)}
        saveLater?.cancel()
        saveLater=Task { [weak self] in
            try? await Task.sleep(for:.milliseconds(650))
            if !Task.isCancelled {self?.persist()}
        }
    }
    func persist(resolve:Bool=false) {
        source.marks=book.marks
        book.textAnchor=source.bytes.bound?.anchor(page:book.page)
        dirty = !library.update { data in
            var shelf=data.readerShelf ?? ReaderShelf()
            shelf.books[book.id]=book
            let prev=shelf.points[book.id] ?? []
            if book.textFormat==nil && (resolve || (prev.count<2 && (prev.first?.pageIndex != book.page || prev.first?.offset != book.offset))) {
                shelf.points[book.id]=[ReadingPoint.advance(from:prev,page:book.page,offset:book.offset)]
            }
            data.readerShelf=shelf
        }
    }
    func resolve(_ point:ReadingPoint) {
        conflict=false
        jump(point.pageIndex)
        go(point.pageIndex,offset:point.offset)
        persist(resolve:true)
    }
    func close() {
        guard ready else {return}
        updatePosition();saveLater?.cancel();persist()
        if dirty {return}
        ready=false
        if let id=studyOwned,library.data.focus?.id==id {library.stopFocus()}
    }
    func focus() {
        if linked {
            if studyOwned==library.data.focus?.id {library.stopFocus();studyOwned=nil}
            else if let id=library.data.focus?.id { book.studyIDs.remove(id) }
        } else {
            if library.data.focus==nil {library.startFocus(seconds:nil);studyOwned=library.data.focus?.id}
            if let id=library.data.focus?.id {book.studyIDs.insert(id)}
        }
        persist()
    }
    func selection(_ style:ReaderMark.Style) -> [ReaderMark] {
        guard let selected=view.currentSelection else {return []}
        let lines=selected.selectionsByLine()
        return selected.pages.compactMap { p in
            let pieces=lines.filter{$0.pages.contains(p)}
            let rects=pieces.map{$0.bounds(for:p)}.filter{!$0.isEmpty && !$0.isInfinite}
            guard !rects.isEmpty else {return nil}
            return ReaderMark(page:document.index(for:p),boxes:rects,kind:style,tint:style == .underline ? 3:0,
                              quote:String(pieces.compactMap(\.string).joined(separator:" ").prefix(4000)))
        }
    }
    func mark(_ style:ReaderMark.Style) {
        guard copyable,editable else {return}
        let made=selection(style)
        if made.isEmpty {error="표시할 문장을 선택하세요.";return}
        guard book.marks.count + made.count <= 2000 else {error="주석은 문서당 최대 2,000개입니다.";return}
        if style == .note {
            annotation=made[0];openPanel = .note
        } else {
            for item in made {book.marks.append(item);if let p=document.page(at:item.page){item.attach(to:p)}}
            persist()
        }
        view.clearSelection();selecting=""
    }
    func apply(_ mark:ReaderMark,delete:Bool=false) {
        guard let p=document.page(at:mark.page), editable else {return}
        if !delete && book.marks.count>=2000 && !book.marks.contains(where:{$0.id==mark.id}) {
            error="주석은 문서당 최대 2,000개입니다.";return
        }
        for a in p.annotations where a.userName=="Calix/"+mark.id.uuidString {p.removeAnnotation(a)}
        book.marks.removeAll{$0.id==mark.id}
        if delete {lastRemoved=mark}
        else {book.marks.append(mark);mark.attach(to:p);if lastRemoved?.id==mark.id{lastRemoved=nil}}
        persist()
    }
    func zoom(_ factor:CGFloat) {
        view.autoScales=false
        view.scaleFactor=min(view.maxScaleFactor,max(view.minScaleFactor,view.scaleFactor*factor))
        updatePosition()
    }
    func fit(_ width:Bool) {
        guard let p=page else {return}
        let rect=p.bounds(for:.cropBox)
        let w=p.rotation%180==0 ? rect.width:rect.height, h=p.rotation%180==0 ? rect.height:rect.width
        guard w>0,h>0 else {return}
        fitWidth=width
        view.autoScales=false
        let target = width ? view.bounds.width/w : min(view.bounds.width/w,view.bounds.height/h)
        view.scaleFactor=min(view.maxScaleFactor,max(view.minScaleFactor,target))
        go(book.page);updatePosition()
    }
}

private struct ReaderPageSurface:UIViewRepresentable {
    let session:ReaderSession
    func makeUIView(context:Context)->PDFView {
        let v=session.view
        v.delegate=context.coordinator
        context.coordinator.observe(v)
        return v
    }
    func updateUIView(_ uiView:PDFView,context:Context) {}
    func makeCoordinator()->Coordinator {Coordinator(session)}
    @MainActor final class Coordinator:NSObject,@preconcurrency PDFViewDelegate {
        weak var session:ReaderSession?
        private var scroll:NSKeyValueObservation?
        init(_ session:ReaderSession){self.session=session}
        @MainActor func observe(_ v:PDFView) {
            let center=NotificationCenter.default
            center.addObserver(self,selector:#selector(changed),name:.PDFViewPageChanged,object:v)
            center.addObserver(self,selector:#selector(changed),name:.PDFViewScaleChanged,object:v)
            center.addObserver(self,selector:#selector(selectionChanged),name:.PDFViewSelectionChanged,object:v)
            if let scrollView=v.subviews.first(where:{$0 is UIScrollView}) as? UIScrollView {
                scroll=scrollView.observe(\.contentOffset,options:.new){ [weak self] _,_ in
                    DispatchQueue.main.async {self?.session?.updatePosition()}
                }
            }
        }
        @objc func changed() {DispatchQueue.main.async { [weak self] in self?.session?.updatePosition() }}
        @objc func selectionChanged() {
            DispatchQueue.main.async { [weak self] in
                guard let s=self?.session,s.copyable else {return}
                s.selecting=String((s.view.currentSelection?.string ?? "").prefix(8000)).trimmed
            }
        }
        func pdfViewWillClick(onLink sender:PDFView,with url:URL) {
            guard let scheme=url.scheme?.lowercased(),["https","http"].contains(scheme) else {return}
            DispatchQueue.main.async { [weak self] in self?.session?.error="외부 링크\n"+url.absoluteString }
        }
        deinit {NotificationCenter.default.removeObserver(self)}
    }
}

struct StudioReader:View {
    @Bindable var session:ReaderSession
    @State private var showJump=false
    @State private var jump=""
    @State private var translate=false
    @State private var phrase=""
    @Environment(\.scenePhase) private var phase
    @Environment(\.dismiss) private var dismiss
    let back:()->Void
    private var header:some View {
        HStack(spacing:8) {
            Button{session.openPanel = .index}label:{Image(systemName:"rectangle.grid.2x2")}.accessibilityLabel("쪽과 목차")
            Spacer()
            Button{session.jump(session.book.page-1)}label:{Image(systemName:"chevron.left")}.disabled(session.book.page==0).accessibilityLabel("이전 쪽")
            Button{jump=String(session.book.page+1);showJump=true}label:{
                Text("\(session.book.page+1) / \(session.total)").monospacedDigit().font(.subheadline.bold())
                    .padding(.horizontal,12).padding(.vertical,8).background(.quaternary,in:Capsule())
            }
            Button{session.jump(session.book.page+1)}label:{Image(systemName:"chevron.right")}.disabled(session.book.page+1>=session.total).accessibilityLabel("다음 쪽")
            Spacer()
            Button{session.openPanel = .search}label:{Image(systemName:"magnifyingglass")}.accessibilityLabel("검색")
        }.buttonStyle(ReaderButton()).padding(.horizontal,12)
    }
    private var more:some View {
        Menu {
            Button {session.zoom(1.25)} label:{Label("확대",systemImage:"plus.magnifyingglass")}
            Button {session.zoom(0.8)} label:{Label("축소",systemImage:"minus.magnifyingglass")}
            Button {session.fit(true)} label:{Label("폭 맞춤",systemImage:"arrow.left.and.right")}
            Button {session.fit(false)} label:{Label("한 쪽 맞춤",systemImage:"rectangle.portrait")}
            Divider()
            Button {session.openPanel = .print} label:{Label("인쇄",systemImage:"printer")}.disabled(!session.document.allowsPrinting)
            Button {session.openPanel = .cards} label:{Label("단어장과 복습",systemImage:"rectangle.stack")}
            Button {session.openPanel = .ocr} label:{Label("문자 인식",systemImage:"text.viewfinder")}.disabled(!session.copyable)
            Button {session.openPanel = .text} label:{Label("본문과 이미지",systemImage:"doc.text")}.disabled(!session.copyable)
            Button {session.openPanel = .review} label:{Label("문서 학습",systemImage:"graduationcap")}.disabled(!session.copyable)
            if session.conflict {Button("읽던 위치 선택"){session.openPanel = .position}}
        } label:{ Image(systemName:"ellipsis.circle") }
    }
    private var actions:some View {
        HStack {
            Button{session.openPanel = .tools} label:{Label("편집",systemImage:"square.grid.2x2")}.disabled(!session.document.allowsDocumentAssembly || !session.copyable)
            Spacer()
            Button{session.openPanel = .annotate} label:{Label("필기",systemImage:"pencil.tip")}.disabled(!session.editable)
            Spacer()
            Button{session.openPanel = .marks} label:{Label("표시",systemImage:"bookmark") }
            Spacer()
            Button{session.focus()}label:{
                if session.linked,let timer=session.library.data.focus {
                    TimelineView(.periodic(from:.now,by:1)){tick in
                        Text(timer.status == .rest ? "휴식":timer.clockLabel(tick.date)).monospacedDigit().font(.caption)
                            .lineLimit(1).minimumScaleFactor(0.68).frame(maxWidth:85)
                    }
                } else {Label("학습",systemImage:"play.circle.fill")}
            }.disabled(session.library.desk.examStart != nil)
        }.buttonStyle(ReaderButton()).padding(.horizontal,14)
    }
    private var selectionBar:some View {
        ScrollView(.horizontal,showsIndicators:false) {
            HStack(spacing:16) {
                Button("복사"){UIPasteboard.general.string=session.selecting}
                if session.editable {
                    Button("형광펜"){session.mark(.highlight)}
                    Button("밑줄"){session.mark(.underline)}
                    Button("메모"){session.mark(.note)}
                }
                Button("번역"){phrase=session.selecting;translate=true}
                Button("단어장"){session.openPanel = .cards}
                Button("분석"){session.openPanel = .review}
            }.font(.subheadline.weight(.semibold)).padding(.horizontal,16).frame(minHeight:44)
        }.background(.thinMaterial)
    }
    var body:some View {
        VStack(spacing:0) {
            if session.dirty { Button("저장 실패  다시 시도"){session.persist()}.foregroundStyle(.red) }
            header
            ReaderPageSurface(session:session)
            if !session.selecting.isEmpty { selectionBar }
            actions
        }
        .navigationTitle(session.book.title).navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden()
        .toolbar {
            ToolbarItem(placement:.topBarLeading) { Button { session.close();if !session.dirty {back()} } label:{Label("서재",systemImage:"chevron.left")} }
            ToolbarItem(placement:.topBarTrailing) { more }
        }
        .task {await Task.yield();session.begin()}
        .onChange(of:phase) { _,p in if p != .active { session.updatePosition();session.persist() } }
        .onDisappear {if session.ready && session.openPanel==nil {session.close()} }
        .alert("쪽 이동",isPresented:$showJump) {
            TextField("쪽 번호",text:$jump).keyboardType(.numberPad)
            Button("취소",role:.cancel){}
            Button("이동"){if let n=Int(jump),(1...session.total).contains(n){session.jump(n-1)}else{session.error=StudioIssue.bounds.rawValue}}
        }
        .alert("Calix Interpreter",isPresented:Binding(get:{!session.error.isEmpty},set:{if !$0 {session.error=""}})) {
            if session.error.hasPrefix("외부 링크\n"),let url=URL(string:String(session.error.dropFirst(6))) {
                Button("Safari에서 열기"){UIApplication.shared.open(url)}
            }
            Button("닫기",role:.cancel){}
        } message:{Text(session.error)}
        .sheet(isPresented:$translate){ReaderTranslation(text:phrase)}
        .sheet(item:$session.openPanel) { choice in
            NavigationStack {
                panel(choice).tint(.indigo).navigationTitle(LocalizedStringKey(choice.rawValue)).navigationBarTitleDisplayMode(.inline)
                    .toolbar{ToolbarItem(placement:.cancellationAction){ if choice != .tools && choice != .print && choice != .ocr { Button("닫기"){session.openPanel=nil} } }}
            }.presentationDragIndicator(.visible)
            #if DEBUG
            .onAppear { CalixScreenshot.ready("document") }
            #endif
        }
    }
    @ViewBuilder private func panel(_ choice:ReaderSession.Panel)->some View {
        switch choice {
        case .tools,.print: StudioEditor(session:session,printing:choice == .print)
        case .index,.search,.marks,.position: StudioIndex(session:session,mode:choice)
        case .note: if let m=session.annotation { MarkEditor(session:session,mark:m) }
        case .annotate: StudioPen(session:session)
        case .cards,.text,.review,.ocr: StudioStudy(session:session,mode:choice)
        }
    }
}
struct ReaderButton:ButtonStyle {
    func makeBody(configuration:Configuration)->some View {
        configuration.label.font(.subheadline.weight(.semibold)).frame(minWidth:38,minHeight:44)
            .contentShape(Rectangle()).opacity(configuration.isPressed ? 0.5:1)
    }
}

struct ReaderTranslation:View {
    @State var text:String
    @State private var show=false
    @State private var answer=""
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        NavigationStack {
            Form {
                Section("원문") { TextEditor(text:$text).frame(minHeight:160).onChange(of:text){_,_ in answer=""} }
                if #available(iOS 17.4,*) {
                    Button("Apple 번역"){show=true}.disabled(text.trimmed.isEmpty)
                        .translationPresentation(isPresented:$show,text:text){answer=$0}
                } else {
                    Text("시스템 번역은 iOS 17.4부터 사용할 수 있습니다.")
                }
                Button("원문 복사"){UIPasteboard.general.string=text}
                if !answer.isEmpty {Section("번역문"){Text(answer).textSelection(.enabled);Button("번역문 복사"){UIPasteboard.general.string=answer}}}
            }.navigationTitle("선택 번역").navigationBarTitleDisplayMode(.inline)
                .toolbar{Button("닫기"){dismiss()}}
        }
    }
}
