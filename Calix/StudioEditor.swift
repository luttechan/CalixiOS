import PDFKit
import SwiftUI
import UniformTypeIdentifiers

struct PaperThumbnail: View {
    let pdf:PDFDocument
    let index:Int
    var width:CGFloat=110
    var turns:Int=0
    @State private var bitmap:UIImage?
    var body:some View {
        ZStack {
            RoundedRectangle(cornerRadius:4).fill(Color.white.opacity(0.9))
            if let bitmap {
                Image(uiImage:bitmap).resizable().scaledToFit()
                    .frame(maxWidth:turns%2==0 ? width:width*1.3,maxHeight:turns%2==0 ? width*1.3:width)
                    .rotationEffect(.degrees(Double(turns*90)))
            } else {ProgressView()}
        }.frame(width:width,height:width*1.3).clipShape(RoundedRectangle(cornerRadius:4))
        .task(id:index) {
            await Task.yield()
            if !Task.isCancelled {bitmap=pdf.page(at:index)?.thumbnail(of:CGSize(width:width*2,height:width*2.6),for:.cropBox)}
        }.onDisappear {bitmap=nil}
    }
}

struct ReaderPreview:UIViewRepresentable {
    let doc:PDFDocument
    func makeUIView(context:Context)->PDFView {
        let v=PDFView()
        v.autoScales=true;v.displayMode = .singlePageContinuous;v.document=doc
        return v
    }
    func updateUIView(_ v:PDFView,context:Context) {if v.document !== doc {v.document=doc}}
}

struct StudioEditor:View {
    let session:ReaderSession
    let printing:Bool
    @State private var plan:FolioPlan
    @State private var sources:[String:StudioSource]
    @State private var documents:[String:PDFDocument]
    @State private var mode=StudioRender.MarkMode.editable
    @State private var compress=false
    @State private var quality=0.8
    @State private var scope=0
    @State private var range=""
    @State private var pickRange=false
    @State private var rangeToPick=""
    @State private var importing=false
    @State private var acquiring=false
    @State private var captured:ReaderBytes?
    @State private var needsPassword=false
    @State private var pass=""
    @State private var pending:ReaderBytes?
    @State private var move=false
    @State private var target=""
    @State private var deleting=false
    @State private var cropping=false
    @State private var trim=5.0
    @State private var showingOptions=false
    @State private var message=""
    @State private var generating=false
    @State private var job:Task<Void,Never>?
    @State private var preview:StudioOutput?
    @State private var split=false
    @State private var exporting=false
    @State private var files:[StudioOutput]=[]
    @State private var cover:PDFDocument?
    @State private var warning=false

    @State private var dirty=false
    init(session:ReaderSession,printing:Bool) {
        self.session=session;self.printing=printing
        let id=session.book.id
        _sources=State(initialValue:[id:session.source])
        _documents=State(initialValue:[id:session.document])
        var start=FolioPlan(FolioPage.pages(id,count:session.total))
        start.selected=[start.pages[session.book.page].id]
        _plan=State(initialValue:start)
        _mode=State(initialValue:printing ? .burn:.editable)
    }
    private func attempt(_ work:() throws->Void) {
        do {try work();dirty=true;message=""} catch { message=error.localizedDescription }
    }
    private var outputPages:[FolioPage]? {
        switch scope {
        case 1: return plan.picked.isEmpty ? nil:plan.picked
        case 2:
            guard !range.trimmed.isEmpty,let ids=try? StudioRange.parse(range,count:plan.pages.count) else {return nil}
            return ids.map {plan.pages[$0]}
        default:return plan.pages
        }
    }
    private func append(_ item:ReaderBytes,password:String="",insert:Bool=false) {
        do {
            let doc=try item.document(password)
            guard doc.allowsCopying,doc.allowsDocumentAssembly else {throw StudioIssue.restricted}
            if sources[item.hash]==nil && sources.values.reduce(item.data.count,{$0+$1.bytes.data.count})>512*1024*1024 {throw StudioIssue.tooLarge}
            let rows=FolioPage.pages(item.hash,count:doc.pageCount)
            try plan.insert(rows,atSelection:insert)
            sources[item.hash]=StudioSource(bytes:item,password:password,marks:session.library.data.readerShelf?.books[item.hash]?.marks ?? [])
            documents[item.hash]=doc
            pending=nil;dirty=true;pass=""
        } catch StudioIssue.password {pending=item;pass="";needsPassword=true}
        catch {message=error.localizedDescription}
    }
    private func blank() {
        let paper=UIGraphicsPDFRenderer(bounds:CGRect(x:0,y:0,width:595,height:842))
        let bytes=paper.pdfData {c in c.beginPage();UIColor.white.setFill();UIRectFill(CGRect(x:0,y:0,width:595,height:842))}
        append(ReaderBytes(data:bytes,title:"빈 쪽"),insert:true)
    }
    private func pick(_ id:UUID) {
        if plan.selected.contains(id) {plan.selected.remove(id)} else {plan.selected.insert(id)}
    }
    private func applyCrop() {
        attempt {
            let pages=plan.pages.map{ item -> FolioPage in
                guard plan.selected.contains(item.id),let page=documents[item.source]?.page(at:item.index) else {return item}
                var update=item
                let r=page.bounds(for:.cropBox)
                update.crop=trim==0 ? nil:r.insetBy(dx:r.width*trim/100,dy:r.height*trim/100)
                return update
            }
            try plan.set(pages)
        }
        cropping=false
    }
    private func prepare() {
        guard let pages=outputPages,!pages.isEmpty else {message=StudioIssue.bounds.rawValue;return}
        let splitFiles=split && !printing
        let snapshot=StudioRender(sources:sources,pages:pages,mode:compress && mode != .omit ? .burn:mode,compress:compress,quality:quality,forPrint:printing)
        let title=session.book.title+" - 편집본"
        generating=true;message=""
        job=Task { @MainActor in
            defer {generating=false;job=nil}
            let task=Task.detached(priority:.userInitiated) { () throws -> (Data,[StudioOutput]) in
                let data=try snapshot.build()
                if !splitFiles {return (data,[StudioOutput(data,title)])}
                guard pages.count<=200 else {throw StudioIssue.tooLarge}
                var files=[StudioOutput](),size=data.count
                guard let doc=PDFDocument(data:data) else {throw StudioIssue.output}
                for i in pages.indices {
                    try Task.checkCancellation()
                    guard let page=doc.page(at:i)?.copy() as? PDFPage else {throw StudioIssue.output}
                    let single=PDFDocument();single.insert(page,at:0)
                    guard let value=single.dataRepresentation(),PDFDocument(data:value)?.pageCount==1 else {throw StudioIssue.output}
                    size+=value.count
                    guard size<400*1024*1024 else {throw StudioIssue.tooLarge}
                    files.append(StudioOutput(value,title+String(format:"-%04d.pdf",i+1)))
                }
                return (data,files)
            }
            do {
                let (data,outputs)=try await withTaskCancellationHandler(operation:{try await task.value},onCancel:{task.cancel()})
                try Task.checkCancellation()
                guard let doc=PDFDocument(data:data) else {throw StudioIssue.output}
                cover=doc;files=outputs;preview=StudioOutput(data,title)
            } catch is CancellationError {} catch {message=error.localizedDescription}
        }
    }
    @ViewBuilder private func cell(_ p:FolioPage,_ i:Int)->some View {
        let selected=plan.selected.contains(p.id)
        Button{pick(p.id)}label:{
            HStack(spacing:12) {
                Image(systemName:selected ? "checkmark.circle.fill":"circle").foregroundStyle(selected ? Color.accentColor:Color.secondary).font(.title3)
                if let doc=documents[p.source] {PaperThumbnail(pdf:doc,index:p.index,width:43,turns:p.turns)}
                VStack(alignment:.leading,spacing:5) {
                    Text("\(i+1)쪽").font(.headline)
                    Text((sources[p.source]?.bytes.title ?? "")+"  /  \(p.index+1)").lineLimit(1).font(.caption).foregroundStyle(.secondary)
                    if p.turns != 0 || p.crop != nil {Text("\(p.turns*90)°  "+(p.crop == nil ? "":"여백 조정")).font(.caption2)}
                }
                Spacer()
            }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
         .accessibilityAction(named:"앞으로 이동"){ if i>0 {attempt{try plan.move(IndexSet(integer:i),to:i-1)}} }
         .accessibilityAction(named:"뒤로 이동"){ if i+1<plan.pages.count {attempt{try plan.move(IndexSet(integer:i),to:i+2)}} }
    }
    private var pageList:some View {
        VStack(spacing:0) {
            HStack {
                Menu {
                    Button("전체 선택"){plan.selected=Set(plan.pages.map(\.id))}
                    Button("선택 해제"){plan.selected=[]}
                    Button("범위 선택"){rangeToPick="";pickRange=true}
                } label:{Label("\(plan.selected.count) / \(plan.pages.count)",systemImage:"checklist")}
                Spacer()
                Button{plan.undo()}label:{Image(systemName:"arrow.uturn.backward")}.disabled(!plan.canUndo).accessibilityLabel("실행 취소")
                Button{plan.redo()}label:{Image(systemName:"arrow.uturn.forward")}.disabled(!plan.canRedo).accessibilityLabel("다시 실행")
                Menu {
                    Button("PDF 병합",systemImage:"doc.badge.plus"){importing=true}
                    Button("사진 또는 스캔",systemImage:"doc.viewfinder"){acquiring=true}
                    Button("빈 쪽 삽입",systemImage:"plus.rectangle"){blank()}
                }label:{Image(systemName:"plus.circle.fill").font(.title2)}.accessibilityLabel("쪽 추가")
            }.buttonStyle(ReaderButton()).padding(.horizontal)
            List {
                ForEach(Array(plan.pages.enumerated()),id:\.element.id){ i,p in cell(p,i) }
                    .onMove{from,to in attempt{try plan.move(from,to:to)}}
            }.environment(\.editMode,.constant(.active)).listStyle(.plain)
            ScrollView(.horizontal,showsIndicators:false) {
                HStack(spacing:18) {
                    Button("이동",systemImage:"arrow.up.and.down"){target="";move=true}
                    Button("회전",systemImage:"rotate.right"){attempt{try plan.rotate(by:1)}}
                    Button("복제",systemImage:"plus.square.on.square"){attempt{try plan.duplicate()}}
                    Button("여백",systemImage:"crop"){cropping=true}
                    Button("삭제",systemImage:"trash",role:.destructive){deleting=true}.disabled(plan.selected.count==plan.pages.count)
                }.font(.subheadline.weight(.medium)).disabled(plan.selected.isEmpty).padding(.horizontal).frame(height:48)
            }.background(.bar)
        }
    }
    private var options:some View {
        Form {
            Section("출력 범위") {
                Picker("쪽",selection:$scope) {
                    Text("전체").tag(0);Text(printing ? "현재 쪽":"선택한 쪽").tag(1);Text("범위").tag(2)
                }.pickerStyle(.segmented)
                if scope==2 {TextField("1, 3-5, 8",text:$range)}
                if let outputPages {
                    LabeledContent("출력 쪽수",value:"\(outputPages.count)쪽")
                    ScrollView(.horizontal,showsIndicators:false) {
                        LazyHStack {
                            ForEach(outputPages){p in
                                if let doc=documents[p.source] {
                                    VStack {
                                        PaperThumbnail(pdf:doc,index:p.index,width:56,turns:p.turns)
                                        Text("\(p.index+1)").font(.caption.monospacedDigit())
                                    }
                                }
                            }
                        }.frame(height:100)
                    }
                } else {Text(LocalizedStringKey(StudioIssue.bounds.rawValue)).foregroundStyle(.red)}
            }
            Section {
                Picker("Calix 주석",selection:$mode) {
                    ForEach(StudioRender.MarkMode.allCases.filter{!($0 == .editable && (printing || compress))},id:\.self){Text(LocalizedStringKey($0.rawValue))}
                }
                if !printing {
                    Toggle("한 쪽씩 분할",isOn:$split)
                    Toggle("이미지 압축",isOn:$compress).onChange(of:compress){_,on in if on && mode == .editable {mode = .burn}}
                    if compress {
                        Slider(value:$quality,in:0.25...0.95,step:0.05)
                        LabeledContent("JPEG 화질",value:"\(Int((quality*100).rounded()))%")
                        Text("압축 사본은 텍스트 선택과 검색이 제한됩니다.").font(.footnote)
                    }
                }
            } footer:{
                if !printing {Text("새 PDF에는 원본의 암호가 적용되지 않습니다. 서명, 양식, 링크, 목차는 유지되지 않을 수 있습니다. 여백 조정으로 원문이 삭제되지는 않습니다.")}
            }
            if split && (outputPages?.count ?? 0)>200 {Text("한 번에 200쪽까지 분할할 수 있습니다.").foregroundStyle(.red)}
        }
    }
    var body:some View {
        VStack(spacing:0) {
            Group { if printing || showingOptions { options } else { pageList } }.disabled(generating)
            if !message.isEmpty {Text(message).foregroundStyle(.red).font(.footnote).padding(8)}
            if generating {
                HStack{ProgressView();Text("사본 확인 중");Button("취소"){job?.cancel()}}.padding()
            } else {
                HStack {
                    if showingOptions && !printing { Button("편집으로"){showingOptions=false} }
                    Button {
                        if printing || showingOptions {prepare()} else {showingOptions=true}
                    } label:{Text(printing || showingOptions ? "미리보기":"내보내기").frame(maxWidth:.infinity)}
                    .buttonStyle(.borderedProminent).tint(Color(red:0.23,green:0.30,blue:0.76)).foregroundStyle(.white).controlSize(.large)
                    .disabled((printing || showingOptions) && (outputPages==nil || (split && (outputPages?.count ?? 0)>200)))
                }.padding(.horizontal).padding(.vertical,10)
            }
        }.onDisappear{job?.cancel()}
        .toolbar {
            ToolbarItem(placement:.cancellationAction){
                Button("닫기"){if dirty {warning=true}else{session.openPanel=nil}}
            }
        }
        .confirmationDialog("편집한 내용을 저장하지 않고 닫을까요?",isPresented:$warning,titleVisibility:.visible) {
            Button("편집 취소",role:.destructive){job?.cancel();session.openPanel=nil}
        }
        .interactiveDismissDisabled(dirty || generating)
        .alert("이동할 위치",isPresented:$move){
            TextField("쪽 번호",text:$target).keyboardType(.numberPad)
            Button("취소",role:.cancel){}
            Button("이동"){attempt{try plan.moveSelected(to:Int(target) ?? 0)}}
        }
        .alert("쪽 범위",isPresented:$pickRange) {
            TextField("1, 3-5",text:$rangeToPick)
            Button("취소",role:.cancel){}
            Button("선택"){attempt{let ids=try StudioRange.parse(rangeToPick,count:plan.pages.count);plan.selected=Set(ids.map{plan.pages[$0].id})}}
        }
        .confirmationDialog("선택한 \(plan.selected.count)쪽을 뺄까요?",isPresented:$deleting,titleVisibility:.visible) {
            Button("삭제",role:.destructive){attempt{try plan.set(plan.pages.filter{!plan.selected.contains($0.id)})}}
        }
        .sheet(isPresented:$cropping) {
            VStack(spacing:18){
                Text("각 변에서 \(Int(trim))% 자르기").font(.headline)
                Slider(value:$trim,in:0...35,step:1)
                Button("적용",action:applyCrop).buttonStyle(.borderedProminent).tint(Color(red:0.23,green:0.30,blue:0.76)).foregroundStyle(.white)
            }.padding(24).presentationDetents([.height(210)])
        }
        .sheet(isPresented:$acquiring,onDismiss:{
            if let captured {self.captured=nil;append(captured,insert:true)}
        }){PageCapture(inserting:true){captured=$0}}
        .fileImporter(isPresented:$importing,allowedContentTypes:[.pdf]) { r in
            guard let url=try? r.get() else {return}
            Task {
                do {let input=try await Task.detached{try ReaderBytes.read(url)}.value;append(input)}
                catch {message=error.localizedDescription}
            }
        }
        .alert("PDF 암호",isPresented:$needsPassword) {
            SecureField("암호",text:$pass)
            Button("취소",role:.cancel){pass="";pending=nil}
            Button("열기"){if let pending {let token=pass;pass="";append(pending,password:token)}}
        }
        .sheet(item:$preview){out in
            NavigationStack {
                VStack {
                    if let cover {ReaderPreview(doc:cover)}
                    let before=sources.values.reduce(0){$0+$1.bytes.data.count}
                    let after=files.reduce(0){$0+$1.bytes.count}
                    Text("\(cover?.pageCount ?? 0)쪽    "+bytes(before)+" → "+bytes(after)).font(.footnote.monospacedDigit())
                    Button(printing ? "인쇄":"파일에 저장") {
                        if printing {
                            let controller=UIPrintInteractionController.shared
                            controller.printingItem=out.bytes
                            controller.present(animated:true)
                        } else {exporting=true}
                    }.buttonStyle(.borderedProminent).tint(Color(red:0.23,green:0.30,blue:0.76)).foregroundStyle(.white).controlSize(.large)
                }.padding(.bottom,12)
                .navigationTitle("결과 미리보기").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("돌아가기"){preview=nil} }
                .fileExporter(isPresented:$exporting,documents:files,contentType:.pdf) { result in
                    switch result {
                    case .success: dirty=false;preview=nil;session.openPanel=nil
                    case .failure(let e):message=e.localizedDescription;preview=nil
                    }
                }
            }
        }
    }
    private func bytes(_ n:Int)->String {ByteCountFormatter.string(fromByteCount:Int64(n),countStyle:.file)}
}
