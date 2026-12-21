import SwiftUI
import UniformTypeIdentifiers

struct PaperDesk:View {
    let library:CalixLibrary
    @State private var query=""
    @State private var kind:LabKind?
    @State private var showArchive=false
    @State private var draft:LabRecord?
    @State private var source:ImportSource?
    @State private var lookup=false
    @State private var order=0
    @State private var failure=""
    @State private var graph:LabRecord?
    private var kinds:[LabKind]{LabKind.allCases.filter{library.desk.graduate || !$0.graduate}}
    private var records:[LabRecord] {
        let graduate=library.desk.graduate
        return library.desk.researchRecords.filter{($0.archived==showArchive) && (graduate || !$0.kind.graduate)}
    }
    private var visits:[String:Int] {
        var result=[String:Int]()
        if let books=library.data.readerShelf?.books.values {
            for book in books {if let id=book.paperID {result[id,default:0]+=book.visits ?? 1}}
        }
        return result
    }
    private func matches(_ list:[LabRecord])->[LabRecord]{
        var filtered=list.filter{record in
            guard kind==nil || record.kind==kind else{return false}
            if query.trimmed.isEmpty {return true}
            return (record.tags+record.row.values.map(\.string)).joined(separator:" ").localizedCaseInsensitiveContains(query.trimmed)
        }
        if order==1{filtered.sort{$0.title.localizedStandardCompare($1.title) == .orderedAscending}}
        if order==2 {
            let stats=visits
            filtered.sort{stats[$0.id,default:0]>stats[$1.id,default:0]}
        }
        if order==3{
            filtered.sort{a,b in
                let l=a.row.field("day"),r=b.row.field("day")
                if l.isEmpty != r.isEmpty{return r.isEmpty}
                return l<r
            }
        }
        return filtered
    }
    var body:some View {
        let list=records
        let results=matches(list)
        List {
            if query.isEmpty && !showArchive {
                Section {
                    dashboard(list).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                    NavigationLink {InterpreterDesk(library:library)}label:{Label("Calix Interpreter",systemImage:"doc.richtext")}
                    NavigationLink {AcademicDesk(library:library,mode:.scholar)}label:{Label("Calix Scholar",systemImage:"function")}
                    Button {lookup=true} label:{Label("arXiv 논문 검색",systemImage:"magnifyingglass")}
                }
            }
            Section {
                ScrollView(.horizontal,showsIndicators:false){
                    HStack(spacing:7){
                        filter("전체",nil)
                        ForEach(kinds){k in filter(k.label,k)}
                    }
                }.listRowBackground(Color.clear).listRowInsets(.init(top:4,leading:0,bottom:4,trailing:0))
                if results.isEmpty {
                    ContentUnavailableView(showArchive ? "보관한 기록이 없습니다":(query.isEmpty ? "등록된 기록이 없습니다":"검색 결과 없음"),systemImage:kind?.icon ?? "books.vertical")
                }
                ForEach(results){record in
                    NavigationLink {LabDetails(library:library,id:record.id)}label:{LabRow(item:record)}
                        .swipeActions(edge:.trailing,allowsFullSwipe:false){
                            Button {modify(record,"archived")}label:{Label(record.archived ? "복원":"보관",systemImage:record.archived ? "tray.and.arrow.up":"archivebox")}.tint(.orange)
                            Button{draft=record}label:{Label("편집",systemImage:"pencil")}.tint(.blue)
                        }.swipeActions(edge:.leading){
                            Button{modify(record,"pinned")}label:{Label(record.pinned ? "고정 해제":"고정",systemImage:record.pinned ? "pin.slash":"pin")}.tint(.indigo)
                        }
                }
            } header:{
                HStack{
                    Text("\(showArchive ? "보관함":"연구 기록") \(results.count)")
                    Spacer()
                    Menu {
                        Picker("정렬",selection:$order) {
                            Text("최신순").tag(0);Text("제목순").tag(1);Text("열람 빈도순").tag(2);Text("일정순").tag(3)
                        }
                    }label:{Label(["최근 수정","제목","자주 열람","일정"][order],systemImage:"arrow.up.arrow.down")}
                }
            }
        }.studySurface().navigationTitle("연구실")
        .searchable(text:$query,prompt:"논문, 태그, 연구 내용")
        .toolbar {
            ToolbarItemGroup(placement:.topBarTrailing) {
                Menu {
                    Toggle("보관함",isOn:$showArchive)
                    if library.desk.records.field("researchProgram").isEmpty {
                        Toggle("대학원",isOn:Binding(get:{library.desk.graduate},set:{flag in
                            if library.revise({$0.localGraduate=flag}) {kind=nil}
                        }))
                    } else {Text(library.desk.graduate ? "대학원":"학부")}
                    if !results.filter({$0.kind == .paper}).isEmpty{
                        ShareLink(item:results.filter{$0.kind == .paper}.map(\.bibtex).joined(separator:"\n\n")){Label("목록 공유 (BibTeX)",systemImage:"square.and.arrow.up")}
                    }
                }label:{Image(systemName:"ellipsis.circle")}.accessibilityLabel("연구실 옵션")
                Menu {
                    Section("자료 가져오기"){
                        Button {source = .files}label:{Label("PDF 선택",systemImage:"doc.badge.plus")}
                        Button {source = .folder}label:{Label("폴더에서 가져오기",systemImage:"folder.badge.plus")}
                        Button {lookup=true}label:{Label("arXiv",systemImage:"magnifyingglass")}
                    }
                    Section("새 기록"){ForEach(kinds){k in Button{draft=LabRecord(k)}label:{Label(k.label,systemImage:k.icon)}}}
                } label:{Image(systemName:"plus")}.accessibilityLabel("연구 기록 추가")
            }
        }
        .sheet(item:$source){option in NavigationStack{LabImport(library:library,source:option)}}
        .sheet(item:$draft){LabEditor(library:library,initial:$0)}
        .sheet(item:$graph){item in NavigationStack{LabNetwork(library:library,project:item)}}
        .sheet(isPresented:$lookup){NavigationStack{ArxivDesk(library:library)}}
        .alert("저장 실패",isPresented:Binding(get:{!failure.isEmpty},set:{if !$0{failure=""}})){Button("확인"){}}message:{Text(failure)}
        #if DEBUG
        .onAppear{
            if CalixScreenshot.page=="lab-map" {graph=list.first{$0.kind == .project}}
            if CalixScreenshot.page=="lab-note" {draft=list.first{$0.kind == .note}}
        }
        #endif
    }
    private func filter(_ title:String,_ value:LabKind?)->some View {
        Button{kind=value} label:{
            Text(title).font(.subheadline.weight(.medium)).padding(.horizontal,14).frame(minHeight:37)
                .background(kind==value ? Color.mint:Color.secondary.opacity(0.12),in:Capsule())
                .foregroundStyle(kind==value ? Color.black:Color.primary)
        }.buttonStyle(.plain).accessibilityAddTraits(kind==value ? .isSelected:[])
    }
    private func modify(_ record:LabRecord,_ field:String) {
        var r=record;r.row[field] = .flag(!r.row.yes(field))
        if let issue=r.validate(library.desk.researchRecords){failure=issue;return}
        if !library.revise({$0.storeResearch(r)}) {failure="저장 공간을 확인하세요."}
    }
    private func dashboard(_ list:[LabRecord])->some View {
        let papers=list.filter{$0.kind == .paper}
        let finished=papers.filter(\.done).count
        let project=list.first{$0.kind == .project && !$0.done}
        return VStack(alignment:.leading,spacing:18) {
            HStack{
                VStack(alignment:.leading,spacing:5){
                    Text(library.desk.graduate ? "대학원  /  연구 문헌":"학부  /  연구 문헌").font(.subheadline).foregroundStyle(.white.opacity(0.72))
                    Text("\(papers.count)편").font(.largeTitle.bold()).monospacedDigit()
                }
                Spacer()
                ZStack {
                    Circle().stroke(.white.opacity(0.13),lineWidth:7)
                    Circle().trim(from:0,to:CGFloat(finished)/CGFloat(max(1,papers.count))).stroke(.mint,style:.init(lineWidth:7,lineCap:.round)).rotationEffect(.degrees(-90))
                    Text("완독\n\(finished)").font(.caption.bold()).multilineTextAlignment(.center)
                }.frame(width:63,height:63)
            }
            if let project {
                Button {graph=project} label:{
                    HStack(spacing:12) {
                        Image(systemName:"point.3.connected.trianglepath.dotted").font(.title2).foregroundStyle(.mint)
                        VStack(alignment:.leading,spacing:4){
                            Text("문헌 관계도").font(.caption).foregroundStyle(.white.opacity(0.7))
                            Text(project.title).font(.headline).lineLimit(2)
                        }
                        Spacer();Image(systemName:"chevron.right")
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }.foregroundStyle(.white).padding(20)
            .background(LinearGradient(colors:[Color(red:0.10,green:0.18,blue:0.23),Color(red:0.11,green:0.11,blue:0.21)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:22))
    }
}
struct LabRow:View {
    let item:LabRecord
    var body:some View {
        HStack(spacing:12) {
            Image(systemName:item.done ? "checkmark.circle.fill":item.kind.icon).font(.title3).foregroundStyle(item.kind.tint)
                .frame(width:42,height:48).background(item.kind.tint.opacity(0.11),in:RoundedRectangle(cornerRadius:11)).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:5){
                HStack(spacing:6) {
                    if item.pinned {Image(systemName:"pin.fill").foregroundStyle(.orange)}
                    Text(item.kind.label)
                    if item.row.field("status")=="doing"{Text("진행 중").foregroundStyle(.mint)}
                }.font(.caption).foregroundStyle(.secondary)
                Text(item.title).font(.headline).lineLimit(2)
                if !item.summary.isEmpty {Text(item.summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)}
                if item.row.number("target")>0 {
                    ProgressView(value:min(1,Double(item.row.number("current"))/Double(item.row.number("target")))).tint(item.kind.tint)
                }
            }
        }.padding(.vertical,6)
    }
}
