import SwiftUI
import UniformTypeIdentifiers
import PDFKit

struct InterpreterDesk:View {
    let library:CalixLibrary
    var initialURL:URL?=nil
    var paperID:String?=nil
    @State private var session:ReaderSession?
    @State private var query=""
    @State private var loading=false
    @State private var started=false
    @State private var openPicker=false
    @State private var acquisition=false
    @State private var created:ReaderBytes?
    @State private var password=""
    @State private var encrypted:ReaderBytes?
    @State private var prompt=false
    @State private var removing:ReaderBook?
    @State private var expected:String?
    @State private var issue=""
    @State private var task:Task<Void,Never>?
    @State private var request=UUID()
    @Environment(\.scenePhase) private var phase
    private var entries:[ReaderBook] {
        (library.data.readerShelf ?? ReaderShelf()).books.values.filter{ entry in
            (query.isEmpty || entry.title.localizedCaseInsensitiveContains(query)) && (paperID==nil || paperID==entry.paperID)
        }.sorted{$0.lastOpened>$1.lastOpened}
    }
    private func reset() {
        request=UUID();task?.cancel();loading=false;encrypted=nil;password="";prompt=false
    }
    private func open(_ url:URL,match:String?=nil) {
        reset()
        issue="";expected=match;loading=true
        let id=request
        task=Task {
            do {
                let source=try await Task.detached(priority:.userInitiated){try ReaderBytes.read(url,matching:match)}.value
                guard !Task.isCancelled,id==request else{return}
                unlock(source)
            } catch {
                guard id==request else {return}
                issue=(error as? StudioIssue)?.rawValue ?? StudioIssue.absent.rawValue;loading=false
            }
        }
    }
    private func unlock(_ source:ReaderBytes) {
        let id=request
        let code=password
        password="";issue="";loading=true
        task=Task {
            do {
                let pending=try ReaderSession(library,source,code,paper:paperID)
                try await Task.detached(priority:.userInitiated){try source.store()}.value
                guard !Task.isCancelled,id==request,!library.locked else{return}
                encrypted=nil;session=pending;expected=nil;loading=false
            } catch StudioIssue.password {
                encrypted=source
                if !code.isEmpty {issue=StudioIssue.password.rawValue}
                loading=false
                try? await Task.sleep(for:.milliseconds(350))
                if id==request && encrypted != nil {prompt=true}
            } catch {
                if id==request {issue=(error as? StudioIssue)?.rawValue ?? StudioIssue.store.rawValue;loading=false}
            }
        }
    }
    private func resume(_ entry:ReaderBook) {
        expected=entry.id
        if let url=try? ReaderBytes.file(entry.id,format:entry.textFormat),FileManager.default.fileExists(atPath:url.path) {open(url,match:entry.id)}
        else {issue=StudioIssue.absent.rawValue;openPicker=true}
    }
    private func remove(_ entry:ReaderBook) {
        guard !loading,library.update({data in
            data.readerShelf?.books.removeValue(forKey:entry.id)
        }) else {issue=StudioIssue.store.rawValue;return}
        do {
            let url=try ReaderBytes.file(entry.id,format:entry.textFormat)
            if FileManager.default.fileExists(atPath:url.path){try FileManager.default.removeItem(at:url)}
        } catch {issue="서재에서 삭제했지만 기기 사본을 지우지 못했습니다."}
    }
    var body:some View {
        Group {
            if let session {
                StudioReader(session:session){self.session=nil}
                    .toolbar(.hidden,for:.tabBar)
                    .navigationBarBackButtonHidden()
                    .interactiveDismissDisabled(session.dirty)
            } else { shelf }
        }
        .task {
            guard !started else{return}
            started=true
            #if DEBUG
            if let test=CalixScreenshot.page,["interpreter","editor","review","pdfindex","epub","ocr","export"].contains(test),
               let sample=try? ReaderSession(library,test=="epub" ? TextChecks.example():StudioChecks.sample("Research notes",count:12)) {
                session=sample
                try? await Task.sleep(for:.milliseconds(440))
                if test=="editor" {sample.openPanel = .tools}
                if test=="review" {sample.openPanel = .review}
                if test=="ocr"{sample.openPanel = .ocr}
                if test=="export"{sample.openPanel = .text}
                if test=="pdfindex" {sample.openPanel = .index}
                return
            }
            #endif
            #if DEBUG
            if CalixScreenshot.page=="scan"{acquisition=true;return}
            #endif
            if let url=initialURL {open(url)}
            else if paperID != nil,entries.count==1,let first=entries.first {resume(first)}
        }
        .onChange(of:phase) { _,phase in if phase == .background {reset()} }
        .onDisappear {reset()}
    }
    private var sharing:Binding<Bool> {
        Binding(get:{library.data.readerShelf?.share==true},set:{enabled in
            if !library.update({data in
                var shelf=data.readerShelf ?? ReaderShelf()
                shelf.share=enabled;data.readerShelf=shelf
            }){issue="진도 설정을 저장하지 못했습니다."}
        })
    }
    private var remote:[String] {
        guard let shelf=library.data.readerShelf else{return []}
        return shelf.points.keys.filter{shelf.books[$0]==nil}.sorted{(shelf.points[$0]?.last?.updatedAt ?? 0)>(shelf.points[$1]?.last?.updatedAt ?? 0)}
    }
    @ViewBuilder private var sharingControls:some View {
        Section {
            Toggle("PDF 읽기 위치 동기화",isOn:sharing).tint(.mint)
            if sharing.wrappedValue && !remote.isEmpty {
                DisclosureGroup {
                    ForEach(remote,id:\.self){id in
                        Button {
                            expected=id;openPicker=true
                        }label:{
                            VStack(alignment:.leading,spacing:6){
                                Text("파일 연결  "+String(id.prefix(10))).font(.headline)
                                if let point=library.data.readerShelf?.points[id]?.first {
                                    Text("\(point.pageIndex+1)쪽   "+Date(timeIntervalSince1970:Double(point.updatedAt)/1000).formatted(date:.abbreviated,time:.shortened))
                                        .font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } label:{LabeledContent("파일 연결",value:"\(remote.count)건")}
            }
        }footer:{
            Text("Aurora에서도 읽기 위치 공유를 켜면 문서 식별자와 진도만 전송합니다.")
        }
    }
    private var shelf:some View {
        List {
            Section {
                Button {
                    expected=nil;openPicker=true
                } label:{
                    HStack(spacing:18){
                        Image(systemName:"doc.badge.plus").font(.title).foregroundStyle(.mint)
                        VStack(alignment:.leading,spacing:6) {
                            Text(paperID==nil ? "문서 열기":"논문에 PDF 연결").font(.headline)
                            Text(paperID==nil ? "PDF, EPUB, DOCX, TXT":"파일에서 선택").font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Image(systemName:"chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
                    }.padding(.vertical,14)
                }.buttonStyle(.plain)
                Button {expected=nil;acquisition=true}label:{
                    Label("사진 또는 스캔으로 PDF 만들기",systemImage:"doc.viewfinder").frame(minHeight:36)
                }.tint(.mint)
            }
            if paperID==nil {sharingControls}
            if !issue.isEmpty {
                Section {
                    Text(issue).foregroundStyle(.orange)
                    if expected != nil {Button("다시 연결"){openPicker=true}}
                }
            }
            if !entries.isEmpty {
                Section("최근 문서") {
                    ForEach(entries){entry in
                        Button {resume(entry)} label:{
                            HStack(spacing:14) {
                                Group{
                                    if let type=entry.textFormat{Text(type.uppercased()).font(.caption2.bold()).minimumScaleFactor(0.75).lineLimit(1)}
                                    else{Image(systemName:"doc.text").font(.title2)}
                                }.foregroundStyle(.mint)
                                    .frame(width:48,height:64).background(.mint.opacity(0.1),in:.rect(cornerRadius:9))
                                VStack(alignment:.leading,spacing:6) {
                                    Text(entry.title).font(.headline).lineLimit(2)
                                    ProgressView(value:Double(entry.page+1),total:Double(max(1,entry.count))).tint(.mint)
                                    HStack {
                                        Text("\(entry.page+1) / \(entry.count)쪽").monospacedDigit()
                                        Spacer()
                                        if !entry.marks.isEmpty {Label("\(entry.marks.count)",systemImage:"highlighter")}
                                        if !entry.cards.isEmpty {Label("\(entry.cards.count)",systemImage:"rectangle.stack")}
                                    }.font(.caption).foregroundStyle(.secondary)
                                }
                            }.padding(.vertical,4).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                        .swipeActions(edge:.leading) {Button("다시 연결"){expected=entry.id;openPicker=true}.tint(.blue)}
                        .swipeActions(allowsFullSwipe:false) {Button("삭제",role:.destructive){removing=entry}}
                    }
                }
            } else if !query.isEmpty {ContentUnavailableView.search(text:query)}
            else {
                ContentUnavailableView("서재",systemImage:"books.vertical",description:Text("문서를 이곳으로 드래그하세요."))
                    .listRowBackground(Color.clear)
            }
        }.studySurface().navigationTitle("Interpreter").searchable(text:$query,prompt:"문서 제목")
        .disabled(loading)
        .overlay{
            if loading {
                VStack(spacing:16){ProgressView("문서 여는 중");Button("취소"){reset()}}
                    .padding(28).background(.regularMaterial,in:.rect(cornerRadius:20))
            }
        }
        .sheet(isPresented:$acquisition,onDismiss:{
            if let created,!library.locked,!library.unavailable{reset();unlock(created)}
            created=nil
        }){PageCapture(inserting:false){created=$0}}
        .fileImporter(isPresented:$openPicker,allowedContentTypes:paperID==nil ? BoundText.supported:[.pdf]) {result in
            switch result {case .success(let url):open(url,match:expected)
            case .failure(let error):if (error as NSError).code != NSUserCancelledError{issue="파일을 열지 못했습니다."}}
        }
        .dropDestination(for:URL.self) {urls,_ in
            guard !loading,let url=urls.first,BoundText.handles(url),paperID==nil || url.pathExtension.lowercased()=="pdf" else{return false}
            open(url);return true
        }
        .alert("PDF 암호",isPresented:$prompt){
            SecureField("암호",text:$password)
            Button("열기"){if let encrypted {unlock(encrypted)}}
            Button("취소",role:.cancel){reset()}
        } message:{Text(issue)}
        .confirmationDialog("기기 사본과 주석, 단어장을 삭제할까요?",isPresented:Binding(get:{removing != nil},set:{if !$0{removing=nil}}),titleVisibility:.visible,presenting:removing){entry in
            Button("서재에서 삭제",role:.destructive){remove(entry)}
            Button("취소",role:.cancel){}
        } message:{entry in Text(entry.title)}
    }
}
