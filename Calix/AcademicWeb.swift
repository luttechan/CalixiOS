import SwiftUI
import WebKit
import UniformTypeIdentifiers

/// Only the packaged page in the matching app directory may send messages.
private struct AcademicWeb:UIViewRepresentable{
    let account:AcademicTransport
    func makeCoordinator()->Controller {Controller(account)}
    func makeUIView(context:Context)->WKWebView {
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.preferences.javaScriptCanOpenWindowsAutomatically=false
        config.defaultWebpagePreferences.allowsContentJavaScript=true
        config.userContentController.addScriptMessageHandler(context.coordinator,contentWorld:.page,name:"calix")
        let view=WKWebView(frame:.zero,configuration:config)
        view.isOpaque=false;view.backgroundColor = .clear
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.allowsLinkPreview=false
        view.navigationDelegate=context.coordinator
        account.active=view
        #if DEBUG
        if CalixScreenshot.page=="scholar" || CalixScreenshot.page=="plans" {
            view.isInspectable=true
        }
        #endif
        if let root=account.module.root,let url=context.coordinator.localURL,FileManager.default.fileExists(atPath:url.path) {
            view.loadFileURL(url,allowingReadAccessTo:root)
        }else{DispatchQueue.main.async{account.reason="도구 파일을 찾을 수 없습니다."}}
        return view
    }
    func updateUIView(_ view:WKWebView,context:Context){}
    static func dismantleUIView(_ view:WKWebView,coordinator:Controller) {
        view.configuration.userContentController.removeScriptMessageHandler(forName:"calix",contentWorld:.page)
        view.stopLoading();view.navigationDelegate=nil
        coordinator.account.finish(false)
    }
    @MainActor final class Controller:NSObject,WKNavigationDelegate,WKScriptMessageHandlerWithReply {
        let account:AcademicTransport
        let localURL:URL?
        init(_ host:AcademicTransport){
            account=host
            localURL=host.module.root?.appendingPathComponent("index.html")
            super.init()
        }
        private func matches(_ url:URL?)->Bool{
            guard let url,let localURL,url.isFileURL else{return false}
            return url.standardizedFileURL.path==localURL.standardizedFileURL.path
        }
        func webView(_ webView:WKWebView,decidePolicyFor action:WKNavigationAction,decisionHandler:@escaping (WKNavigationActionPolicy)->Void) {
            decisionHandler(action.targetFrame?.isMainFrame==true && matches(action.request.url) ? .allow:.cancel)
        }
        func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!){
            Task{[weak webView] in
                do{
                    for _ in 0..<80 {
                        guard let webView,self.account.active===webView else{return}
                        let ready=try await webView.evaluateJavaScript("!!document.getElementById('root')?.querySelector('.ep-page,.scholar-sheet')")
                        if (ready as? Bool)==true {
                            self.account.loading=false
                            #if DEBUG
                            CalixScreenshot.ready("academic")
                            #endif
                            return
                        }
                        try await Task.sleep(for:.milliseconds(120))
                    }
                    self.account.reason="화면을 불러오지 못했습니다."
                }catch{if let webView,self.account.active===webView {self.account.reason="다시 열어 주세요."}}
            }
        }
        func webViewWebContentProcessDidTerminate(_ webView:WKWebView){account.reason="작업 화면을 다시 열어 주세요."}
        func webView(_ webView:WKWebView,didFailProvisionalNavigation navigation:WKNavigation!,withError error:Error){account.reason="도구를 시작할 수 없습니다."}
        func userContentController(_ controller:WKUserContentController,didReceive message:WKScriptMessage,replyHandler:@escaping (Any?,String?)->Void) {
            guard message.name=="calix",message.webView===account.active,message.frameInfo.isMainFrame,
                  matches(message.frameInfo.request.url),matches(message.webView?.url),
                  let input=message.body as? [String:Any],let kind=input["kind"] as? String,let body=input["body"] as? [String:Any] else {
                replyHandler(nil,"허용되지 않은 요청");return
            }
            Task {
                do {
                    let data=try await account.invoke(kind,body)
                    replyHandler(["data":data],nil)
                }catch{replyHandler(["error":(error as? CourseProblem)?.rawValue ?? "저장할 수 없는 자료입니다."],nil)}
            }
        }
    }
}
struct AcademicDesk:View{
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var account:AcademicTransport
    @State private var help=false
    @State private var closing=false
    let complete:((String)->Void)?
    init(library:CalixLibrary,mode:AcademicModule,term:String?=nil,complete:((String)->Void)?=nil){
        self.complete=complete
        _account=State(initialValue:AcademicTransport(library:library,module:mode,initial:term))
    }
    private func back(){
        if closing{return}
        if !account.reason.isEmpty || account.loading || account.active==nil{dismiss();return}
        closing=true
        Task {
            defer{closing=false}
            let answer=try? await account.active?.callAsyncJavaScript("return window.calixPrepareExit ? await window.calixPrepareExit() : true",arguments:[:],in:nil,contentWorld:.page)
            if answer as? Bool==true {dismiss()}
        }
    }
    var body:some View{
        @Bindable var account=account
        ZStack{
            AcademicWeb(account:account).id(account.reload)
            if !account.reason.isEmpty {
                ContentUnavailableView{
                    Label(account.module.title,systemImage:"exclamationmark.circle")
                } description:{Text(account.reason)} actions:{
                    Button("다시 열기"){account.reason="";account.loading=true;account.reload=UUID()}
                }.background(.background)
            }else if account.loading{
                ProgressView("불러오는 중").frame(maxWidth:.infinity,maxHeight:.infinity).background(.background)
            }
        }
        .navigationTitle(account.module.title).navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(true).toolbar(.hidden,for:.tabBar)
        .toolbar{
            ToolbarItem(placement:.topBarLeading){Button{back()}label:{Label("뒤로",systemImage:"chevron.backward")}}
            ToolbarItem(placement:.topBarTrailing){Button{help=true}label:{Label("정보",systemImage:"info.circle")}}
        }
        .onChange(of:phase){_,value in
            if value != .active {account.active?.evaluateJavaScript("window.calixFlush?.()?.catch(()=>{})")}
        }
        .onChange(of:account.quit){_,yes in
            guard yes else{return}
            if let name=account.initial{complete?(name)}
            dismiss()
        }
        .fileExporter(isPresented:$account.exporting,document:account.file,contentTypes:[account.content],defaultFilename:account.filename){result in
            if case .success=result{account.finish(true)}else{account.finish(false)}
        } onCancellation:{account.finish(false)}
        .sheet(isPresented:$help){
            NavigationStack{
                List{
                    Section(account.module.title){
                        if account.module == .plans {
                            Text("A, B, C안을 비교한 뒤 시간표에 추가할 수 있습니다.")
                            Text("졸업사정표의 기준 연도를 확인하세요. 사정표 PDF는 기기에서만 읽습니다.")
                        }else{
                            Text("도구와 결과는 기기에 자동 저장됩니다. 프로젝트 메뉴에서 백업할 수 있습니다.")
                        }
                    }
                    NavigationLink("오픈 소스 라이선스"){
                        ScrollView{Text(Self.licenses).font(.caption.monospaced()).padding().textSelection(.enabled)}.navigationTitle("라이선스")
                    }
                }.navigationTitle("정보").navigationBarTitleDisplayMode(.inline).toolbar{Button("완료"){help=false}}
            }
        }
    }
    private static let licenses:String={
        guard let url=Bundle.main.url(forResource:"AcademicNotices",withExtension:"txt",subdirectory:"Academics") else{return ""}
        return (try? String(contentsOf:url,encoding:.utf8)) ?? ""
    }()
}

struct EnrollmentAccess:View {
    let library:CalixLibrary
    @State private var authorized=false
    @Environment(\.scenePhase) private var phase
    var body:some View{
        Group{
            if library.data.preferences.lockTimetable && !authorized {
                ProtectedView(library:library,title:"수강신청 계획표",access:$authorized)
            }else{AcademicDesk(library:library,mode:.plans)}
        }.onChange(of:phase){_,value in if value == .background{authorized=false}}
    }
}
