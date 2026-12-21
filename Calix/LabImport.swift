import SwiftUI
import PDFKit
import UniformTypeIdentifiers

enum ImportSource:String,Identifiable {
    case files,folder
    var id:String{rawValue}
}
private struct LabFileInfo {
    var key,title,author:String
    var pages:Int
    static func inspect(_ url:URL)throws->Self{
        try autoreleasepool{
            let bytes=try ReaderBytes.read(url)
            let doc=try bytes.document()
            let author=doc.documentAttributes?[PDFDocumentAttribute.authorAttribute] as? String ?? ""
            let raw=doc.documentAttributes?[PDFDocumentAttribute.titleAttribute] as? String
            func clean(_ text:String)->String {
                String(String(text.unicodeScalars.filter{!CharacterSet.controlCharacters.contains($0)}).trimmed.prefix(260))
            }
            let title=clean(raw ?? "")
            let name=title.isEmpty ? clean(bytes.title):title
            guard !name.isEmpty else{throw StudioIssue.invalid}
            try bytes.store()
            return Self(key:bytes.hash,title:name,author:clean(author),pages:doc.pageCount)
        }
    }
    static func documents(in root:URL) throws->[URL] {
        let keys:[URLResourceKey]=[.isRegularFileKey,.isSymbolicLinkKey,.isDirectoryKey]
        guard root.isFileURL,let it=FileManager.default.enumerator(at:root,includingPropertiesForKeys:keys,options:[.skipsHiddenFiles,.skipsPackageDescendants]) else{throw StudioIssue.invalid}
        var paths=[URL]()
        for case let item as URL in it {
            try Task.checkCancellation()
            guard let attr=try? item.resourceValues(forKeys:Set(keys)),attr.isSymbolicLink != true else{it.skipDescendants();continue}
            if item.pathExtension.lowercased()=="pdf" && attr.isRegularFile==true{paths.append(item)}
            if paths.count>500 {throw StudioIssue.tooLarge}
        }
        return paths.sorted{$0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending}
    }
}
struct LabImport:View {
    let library:CalixLibrary
    let source:ImportSource
    @Environment(\.dismiss) private var dismiss
    @State private var picker=false
    @State private var documents:[URL]=[]
    @State private var selected=Set<URL>()
    @State private var access:URL?
    @State private var work:Task<Void,Never>?
    @State private var message=""
    @State private var failed=[String]()
    @State private var total=0
    @State private var current=0
    @State private var running=false
    @State private var started=false
    @State private var finished=false
    @State private var target=""
    var body:some View {
        List {
            if running {
                Section{
                    if total>0 {ProgressView("가져오는 중 \(current) / \(total)",value:Double(current),total:Double(total))}
                    else {ProgressView("PDF 검색 중")}
                    Button("중지",role:.cancel){work?.cancel()}
                }
            }else if !finished {
                Section{
                    Button{picker=true}label:{Label(source == .files ? "PDF 선택":"폴더 선택",systemImage:source == .files ? "doc.badge.plus":"folder")}
                    if !documents.isEmpty {
                        Picker("연구 과제",selection:$target){
                            Text("지정 안 함").tag("")
                            ForEach(library.desk.researchRecords.filter{$0.kind == .project && !$0.archived}){p in Text(p.title).tag(p.id)}
                        }
                        Button {run()}label:{Label("\(selected.count)편 가져오기",systemImage:"square.and.arrow.down")}.disabled(selected.isEmpty)
                    }
                }footer:{Text("PDF는 이 기기에 저장됩니다. 동기화 항목은 논문 제목, 저자, 쪽수입니다.")}
                if !documents.isEmpty {
                    Section{
                        Button(selected.count==documents.count ? "전체 해제":"전체 선택"){selected=selected.count==documents.count ? []:Set(documents)}
                        ForEach(documents,id:\.self){url in
                            Button {
                                if selected.contains(url){selected.remove(url)}else{selected.insert(url)}
                            }label:{
                                HStack{Image(systemName:selected.contains(url) ? "checkmark.circle.fill":"circle").foregroundStyle(.mint);Text(url.lastPathComponent).lineLimit(2)}
                            }.buttonStyle(.plain)
                        }
                    }
                }
            }
            if !message.isEmpty {Section{Text(message)}}
            if !failed.isEmpty {Section("제외한 문서"){ForEach(failed.indices,id:\.self){i in Text(failed[i]).font(.subheadline)}}}
        }.navigationTitle("논문 가져오기").navigationBarTitleDisplayMode(.inline)
            .toolbar{Button(finished ? "완료":"닫기"){dismiss()}.disabled(running)}
            .interactiveDismissDisabled(running)
            .fileImporter(isPresented:$picker,allowedContentTypes:source == .files ? [.pdf]:[.folder],allowsMultipleSelection:source == .files){result in
                if case let .success(paths)=result {prepare(paths)}
                else if documents.isEmpty {dismiss()}
            }
            .onAppear{if !started {picker=true;started=true}}
            .onDisappear{work?.cancel();access?.stopAccessingSecurityScopedResource();access=nil}
    }
    private func prepare(_ paths:[URL]){
        access?.stopAccessingSecurityScopedResource();access=nil
        documents=[];selected=[];message=""
        guard let root=paths.first,paths.count<=500 else{message="한 번에 최대 500편을 가져올 수 있습니다.";return}
        if source == .files{documents=paths;selected=Set(paths);return}
        if root.startAccessingSecurityScopedResource(){access=root}
        running=true
        work=Task {
            defer {running=false}
            let scan=Task.detached(priority:.userInitiated){try LabFileInfo.documents(in:root)}
            do {
                let results=try await withTaskCancellationHandler(operation:{try await scan.value},onCancel:{scan.cancel()})
                documents=results;selected=Set(results)
                if documents.isEmpty{message="PDF가 없습니다."}
            } catch StudioIssue.tooLarge {message="500편 이하의 폴더를 선택하세요."}
            catch is CancellationError {message="검색을 중지했습니다."}
            catch{message="폴더를 열 수 없습니다."}
        }
    }
    private func run(){
        let picked=documents.filter{selected.contains($0)}
        total=picked.count;current=0;running=true;failed=[];message=""
        work=Task {
            var good=0,duplicates=0
            var existing=Set(library.desk.researchRecords.map(\.id))
            for path in picked{
                if Task.isCancelled{break}
                do{
                    let info=try await Task.detached(priority:.utility){try LabFileInfo.inspect(path)}.value
                    var entry=library.data.readerShelf?.books[info.key] ?? ReaderBook(id:info.key,title:info.title,count:info.pages)
                    if let key=entry.paperID,existing.contains(key){duplicates+=1;current+=1;continue}
                    var new=LabRecord(.paper,title:info.title)
                    new.row["author"] = .text(info.author)
                    new.row["target"] = .whole(info.pages)
                    new.row["project"] = .text(target)
                    entry.paperID=new.id
                    guard new.validate([])==nil,library.update({data in
                        var desk=data.studyDesk ?? StudyDeskData()
                        desk.storeResearch(new);data.studyDesk=desk
                        var shelf=data.readerShelf ?? ReaderShelf()
                        shelf.books[info.key]=entry;data.readerShelf=shelf
                    }) else{failed.append(path.lastPathComponent+"  저장 실패");break}
                    existing.insert(new.id);good+=1
                }catch StudioIssue.password{failed.append(path.lastPathComponent+"  암호 필요")}
                catch{failed.append(path.lastPathComponent+"  열기 실패")}
                current+=1
            }
            message="등록 \(good)편   중복 \(duplicates)편"+(current<total ? "   중단":"")
            running=false;finished=true
        }
    }
}
