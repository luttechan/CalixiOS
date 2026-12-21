import SwiftUI
import PhotosUI
import VisionKit
import PDFKit
import AVFoundation

enum PaperIssue:String,LocalizedError {
    case denied="설정에서 Calix의 카메라 접근을 허용하세요."
    case damaged="불러올 수 없는 사진이 있습니다. 다시 선택하세요."
    case tooMany="한 번에 24장, 변환 후 64MB까지 지원합니다."
    case failed="스캔을 마치지 못했습니다."
    var errorDescription:String?{rawValue}
}
struct ScannedSheet {
    let image:Data
    static let pageLimit=24, byteLimit=64*1024*1024
    static func prepare(_ data:Data)throws->Self{
        guard data.count<=Self.byteLimit else{throw PaperIssue.tooMany}
        return ScannedSheet(image:try CalixDisk.jpeg(data,limit:2550))
    }
    static func pageSize(_ size:CGSize,fitA4:Bool)->CGSize{
        if fitA4{return size.width>size.height ? CGSize(width:842,height:595):CGSize(width:595,height:842)}
        let factor=842/max(1,size.width,size.height)
        return CGSize(width:max(1,size.width*factor),height:max(1,size.height*factor))
    }
    static func pdf(_ sheets:[Self],name:String,fitA4:Bool)throws->ReaderBytes {
        guard !sheets.isEmpty else{throw StudioIssue.noPage}
        guard sheets.count<=pageLimit,sheets.reduce(0,{$0+$1.image.count})<=byteLimit else{throw PaperIssue.tooMany}
        let out=NSMutableData()
        guard let sink=CGDataConsumer(data:out as CFMutableData),let ctx=CGContext(consumer:sink,mediaBox:nil,nil) else{throw StudioIssue.output}
        for page in sheets{
            try Task.checkCancellation()
            try autoreleasepool{
                guard let provider=CGDataProvider(data:page.image as CFData),
                      let image=CGImage(jpegDataProviderSource:provider,decode:nil,shouldInterpolate:true,intent:.defaultIntent),
                      image.width>0,image.height>0,max(image.width,image.height)<=2550 else{throw PaperIssue.damaged}
                let frame=CGSize(width:CGFloat(image.width),height:CGFloat(image.height))
                let size=pageSize(frame,fitA4:fitA4)
                let scale=min(size.width/frame.width,size.height/frame.height)
                let width=scale*frame.width,height=scale*frame.height
                var rect=CGRect(origin:.zero,size:size)
                let media=NSData(bytes:&rect,length:MemoryLayout<CGRect>.size)
                ctx.beginPDFPage([kCGPDFContextMediaBox as String:media] as CFDictionary)
                ctx.setFillColor(gray:1,alpha:1)
                ctx.fill(rect)
                ctx.draw(image,in:CGRect(x:(size.width-width)*0.5,y:(size.height-height)*0.5,width:width,height:height))
                ctx.endPDFPage()
            }
            guard out.length<=byteLimit else{throw PaperIssue.tooMany}
        }
        ctx.closePDF()
        guard out.length<=byteLimit,let check=PDFDocument(data:out as Data),check.pageCount==sheets.count else{throw StudioIssue.output}
        return ReaderBytes(data:out as Data,title:name)
    }
}

private struct PaperCamera:UIViewControllerRepresentable {
    let finish:(Result<VNDocumentCameraScan,Error>?)->Void
    func makeCoordinator()->Coordinator{Coordinator(finish)}
    func makeUIViewController(context:Context)->VNDocumentCameraViewController{
        let scanner=VNDocumentCameraViewController()
        scanner.delegate=context.coordinator
        return scanner
    }
    func updateUIViewController(_ uiViewController:VNDocumentCameraViewController,context:Context){}
    final class Coordinator:NSObject,VNDocumentCameraViewControllerDelegate {
        let finish:(Result<VNDocumentCameraScan,Error>?)->Void
        init(_ finish:@escaping(Result<VNDocumentCameraScan,Error>?)->Void){self.finish=finish}
        func documentCameraViewController(_ controller:VNDocumentCameraViewController,didFinishWith scan:VNDocumentCameraScan){
            finish(.success(scan))
        }
        func documentCameraViewControllerDidCancel(_ controller:VNDocumentCameraViewController){finish(nil)}
        func documentCameraViewController(_ controller:VNDocumentCameraViewController,didFailWithError error:Error){finish(.failure(PaperIssue.failed))}
    }
}

struct PageCapture:View {
    let inserting:Bool
    let complete:(ReaderBytes)->Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var scan:VNDocumentCameraScan?
    @State private var camera=false
    @State private var picker=false
    @State private var photos=[PhotosPickerItem]()
    @State private var title="스캔 "+deskDate(Date())
    @State private var a4=false
    @State private var issue=""
    @State private var request:Task<Void,Never>?
    @State private var progress=0
    @State private var count=0
    @State private var waiting=false

    private func take() {
        guard !waiting,request==nil else{return}
        issue="";waiting=true
        Task{@MainActor in
            let granted=await AVCaptureDevice.requestAccess(for:.video)
            waiting=false
            if granted {camera=true}else{issue=PaperIssue.denied.rawValue}
        }
    }
    private func convert(_ scan:VNDocumentCameraScan?,_ selection:[PhotosPickerItem]){
        guard request==nil else{return}
        self.scan=nil;photos=[];progress=0
        let n=scan?.pageCount ?? selection.count
        guard n>0 else{return}
        guard n<=ScannedSheet.pageLimit else{issue=PaperIssue.tooMany.rawValue;return}
        let name=title.trimmed.isEmpty ? "스캔 "+deskDate(Date()):String(title.trimmed.prefix(100))
        let fit=a4
        count=n;issue=""
        request=Task{@MainActor in
            defer{request=nil}
            do{
                var batch=[ScannedSheet](),weight=0
                for i in 0..<n{
                    try Task.checkCancellation()
                    let page:ScannedSheet
                    if let scan{
                        let photo=scan.imageOfPage(at:i)
                        page=try await Task.detached(priority:.userInitiated){
                            guard let src=photo.jpegData(compressionQuality:0.97) else{throw PaperIssue.damaged}
                            return try ScannedSheet.prepare(src)
                        }.value
                    }else{
                        guard let src=try await selection[i].loadTransferable(type:Data.self) else{throw PaperIssue.damaged}
                        page=try await Task.detached(priority:.userInitiated){try ScannedSheet.prepare(src)}.value
                    }
                    weight += page.image.count
                    guard weight<=ScannedSheet.byteLimit else{throw PaperIssue.tooMany}
                    batch.append(page)
                    progress=i+1
                }
                try Task.checkCancellation()
                let result=Task.detached(priority:.userInitiated){[batch] in try ScannedSheet.pdf(batch,name:name,fitA4:fit)}
                let source=try await withTaskCancellationHandler(operation:{try await result.value},onCancel:{result.cancel()})
                try Task.checkCancellation()
                guard phase != .background else{return}
                complete(source)
                dismiss()
            }catch is CancellationError{issue=""}
            catch let error as PaperIssue{issue=error.rawValue}
            catch let error as StudioIssue{issue=error.rawValue}
            catch{issue=PaperIssue.damaged.rawValue}
        }
    }
    var body:some View{
        NavigationStack{
            Form {
                Section {
                    if !inserting {TextField("문서명",text:$title)}
                    Picker("용지",selection:$a4){
                        Text("원본 비율").tag(false)
                        Text("A4 맞춤").tag(true)
                    }.pickerStyle(.segmented)
                }header:{Text(inserting ? "선택한 쪽 뒤에 삽입":"PDF 설정")}
                Section{
                    if VNDocumentCameraViewController.isSupported {
                        Button(action:take){Label("문서 스캔",systemImage:"doc.viewfinder").frame(minHeight:40)}
                    }
                    Button{picker=true}label:{Label("사진에서 선택",systemImage:"photo.on.rectangle").frame(minHeight:40)}
                }footer:{Text("선택 순서대로 한 쪽씩 추가합니다. 최대 24장")}
                if !issue.isEmpty{Text(issue).foregroundStyle(.orange)}
            }
            .studySurface().disabled(request != nil || waiting)
            .navigationTitle(inserting ? "쪽 추가":"사진으로 PDF 만들기").navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.cancellationAction){Button("닫기"){request?.cancel();dismiss()}}}
            .safeAreaInset(edge:.bottom){
                if request != nil {
                    HStack(spacing:18){
                        ProgressView(value:Double(progress),total:Double(max(1,count)))
                        Text("\(progress) / \(count)").monospacedDigit()
                        Button("중단"){request?.cancel()}
                    }.padding().background(.bar)
                }
            }
            .photosPicker(isPresented:$picker,selection:$photos,maxSelectionCount:ScannedSheet.pageLimit,selectionBehavior:.ordered,matching:.images)
            .onChange(of:photos){_,new in if !new.isEmpty{convert(nil,new)}}
            .fullScreenCover(isPresented:$camera,onDismiss:{
                if let scan{convert(scan,[])}
            }){
                PaperCamera{response in
                    if let response{
                        switch response{
                        case .success(let pages):scan=pages
                        case .failure:issue=PaperIssue.failed.rawValue
                        }
                    }
                    camera=false
                }.ignoresSafeArea()
            }
        }
        .tint(.mint)
        .interactiveDismissDisabled(request != nil)
        .onDisappear{request?.cancel()}
        .onChange(of:phase){_,p in if p == .background{request?.cancel();scan=nil;camera=false}}
    }
}
