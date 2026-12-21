import SwiftUI

struct PaperSelection:View {
    let choices:[LabRecord]
    @Binding var selection:[String]
    var limit:Int
    @State private var query=""
    var body:some View {
        List {
            if choices.isEmpty {ContentUnavailableView("선택할 논문이 없습니다",systemImage:"books.vertical")}
            ForEach(choices.filter{query.isEmpty || ($0.title+$0.summary).localizedCaseInsensitiveContains(query)}){record in
                let picked=selection.contains(record.id)
                Button {
                    if picked {selection.removeAll{$0==record.id}}
                    else if limit==1 {selection=[record.id]}
                    else if selection.count<limit {selection.append(record.id)}
                }label:{
                    HStack{
                        LabRow(item:record)
                        Spacer()
                        Image(systemName:picked ? "checkmark.circle.fill":"circle").foregroundStyle(picked ? Color.mint:Color.secondary)
                    }.contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(!picked && limit>1 && selection.count>=limit)
                    .accessibilityAddTraits(picked ? .isSelected:[])
            }
        }.navigationTitle("논문 \(selection.count)편").navigationBarTitleDisplayMode(.inline).searchable(text:$query,prompt:"제목 또는 저자")
    }
}
struct LabClasses:View {
    @Binding var references:LabManuscript
    let papers:[LabRecord]
    private var source:Binding<[String]>{Binding(get:{references.source.isEmpty ? []:[references.source]},set:{references.choose($0.first ?? "")})}
    var body:some View {
        List {
            Section("집필 중인 원고") {
                NavigationLink {
                    PaperSelection(choices:papers,selection:source,limit:1)
                }label:{Text(papers.first{$0.id==references.source}?.title ?? "원고 지정")}
            }
            ForEach(["cite","read"],id:\.self){role in
                Section(role=="cite" ? "참고문헌":"읽는 중") {
                    ForEach($references.groups){$group in
                        if group.role==role {
                            HStack {
                                TextField("분류 이름",text:$group.name)
                                NavigationLink{
                                    PaperSelection(choices:papers.filter{$0.id != references.source},selection:$group.papers,limit:1000)
                                }label:{Text("\(group.papers.count)편").foregroundStyle(.secondary)}
                                .frame(maxWidth:98)
                            }.swipeActions(allowsFullSwipe:false) {
                                if references.groups.filter({$0.role==role}).count>1 {
                                    Button("분류 삭제",role:.destructive){
                                        let key=group.id
                                        references.groups.removeAll{$0.id==key}
                                    }
                                }
                            }
                        }
                    }
                    Button{references.groups.append(LabGroup(name:"",role:role))}label:{Label("분류 추가",systemImage:"plus")}.disabled(references.groups.count>=48)
                }
            }
            if let warning=references.message {Text(warning).foregroundStyle(.orange)}
        }.navigationTitle("문헌 분류").navigationBarTitleDisplayMode(.inline)
    }
}
struct LabNetwork:View {
    let library:CalixLibrary
    let project:LabRecord
    @State private var draft:LabRecord?
    @State private var folded=Set<String>()
    private var current:LabRecord{library.desk.researchRecords.first{$0.id==project.id} ?? project}
    var body:some View{
        let records=library.desk.researchRecords
        let byID=Dictionary(records.map{($0.id,$0)},uniquingKeysWith:{a,_ in a})
        let view=current
        let map=view.manuscript ?? LabManuscript()
        let root=byID[map.source] ?? view
        let unique=Set(map.groups.flatMap(\.papers))
        let other=records.filter{$0.row.field("project")==project.id && $0.id != root.id && !unique.contains($0.id)}
        ScrollView {
            VStack(alignment:.leading,spacing:0) {
                VStack(alignment:.leading,spacing:12){
                    Label("집필 원고",systemImage:"doc.text.fill").font(.subheadline.bold()).foregroundStyle(.mint)
                    if root.id != view.id {
                        NavigationLink{LabDetails(library:library,id:root.id)}label:{Text(root.title).font(.title3.bold()).multilineTextAlignment(.leading)}
                    } else {Text(view.title).font(.title3.bold())}
                    Text("연결 문헌 \(unique.count)편    분류 \(map.groups.count)개").font(.subheadline).foregroundStyle(.white.opacity(0.72))
                }.frame(maxWidth:.infinity,alignment:.leading).padding(19).foregroundStyle(.white)
                    .background(LinearGradient(colors:[Color(red:0.12,green:0.23,blue:0.24),Color(red:0.11,green:0.12,blue:0.19)],startPoint:.topLeading,endPoint:.bottomTrailing),in:.rect(cornerRadius:20))
                ForEach(map.groups){group in
                    branch(group.name,id:group.id,role:group.role,items:group.papers.compactMap{byID[$0]})
                }
                if !other.isEmpty {branch("연구 과제 자료",id:"rest",role:"rest",items:other)}
            }.padding()
        }.navigationTitle("문헌 관계도").navigationBarTitleDisplayMode(.inline)
            .toolbar{Button("분류 편집"){draft=view}}
            .sheet(item:$draft){LabEditor(library:library,initial:$0)}
    }
    private func branch(_ label:String,id:String,role:String,items:[LabRecord])->some View{
        let color:Color=role=="cite" ? .mint:role=="read" ? .indigo:.orange
        let isFolded=folded.contains(id)
        return HStack(alignment:.top,spacing:0) {
            ZStack(alignment:.topLeading){
                Rectangle().fill(.secondary.opacity(0.32)).frame(width:2)
                Rectangle().fill(color).frame(width:20,height:2).padding(.top,40)
                Circle().fill(color).frame(width:10,height:10).offset(x:-4,y:36)
            }.frame(width:20,alignment:.leading).padding(.leading,17).accessibilityHidden(true)
            VStack(spacing:0){
                Button {
                    if isFolded {folded.remove(id)}else{folded.insert(id)}
                }label:{
                    HStack {
                        Image(systemName:role=="cite" ? "quote.opening":role=="read" ? "book":"folder")
                        Text(label).font(.headline).multilineTextAlignment(.leading)
                        Spacer();Text("\(items.count)").monospacedDigit()
                        Image(systemName:isFolded ? "chevron.right":"chevron.down").font(.caption)
                    }.contentShape(Rectangle()).padding(14)
                }.buttonStyle(.plain)
                if !isFolded {
                    ForEach(items){record in
                        Divider()
                        NavigationLink {LabDetails(library:library,id:record.id)} label:{
                            HStack {LabRow(item:record);Spacer();Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)}
                                .multilineTextAlignment(.leading).padding(.horizontal,12).padding(.vertical,4)
                        }.buttonStyle(.plain)
                    }
                }
            }.background(color.opacity(0.10),in:.rect(cornerRadius:16)).padding(.top,16)
        }
    }
}
struct LabDetails:View {
    let library:CalixLibrary
    let id:String
    @State private var edit:LabRecord?
    @State private var newNote:LabRecord?
    @State private var savingFailed=false
    var body:some View{
        let all=library.desk.researchRecords
        let item=all.first{$0.id==id}
        List {
            if let item {
                Section{
                    Text(item.title).font(.title3.bold()).textSelection(.enabled)
                    if !item.summary.isEmpty && item.summary != item.row.field("note"){Text(item.summary).foregroundStyle(.secondary)}
                    if !item.tags.isEmpty { Text(item.tags.map{"#"+$0}.joined(separator:"  ")).font(.subheadline).foregroundStyle(.mint)}
                    if item.row.number("target")>0 {
                        LabeledContent("진행",value:"\(item.row.number("current")) / \(item.row.number("target"))")
                    }
                    if item.kind == .paper{
                        NavigationLink{InterpreterDesk(library:library,paperID:id)}label:{Label("PDF 열람 및 편집",systemImage:"doc.richtext")}
                        if let url=item.arxivURL {Link("arXiv에서 열기",destination:url)}
                        if !item.row.field("doi").isEmpty,let url=URL(string:"https://doi.org/"+item.row.field("doi")) {Link(item.row.field("doi"),destination:url)}
                    }
                    if item.kind == .project{
                        NavigationLink{LabNetwork(library:library,project:item)}label:{Label("문헌 관계도",systemImage:"point.3.connected.trianglepath.dotted")}
                    }
                    Button {
                        var r=item;r.row["status"] = .text(item.done ? "doing":"done")
                        savingFailed = !library.revise({$0.storeResearch(r)})
                    }label:{Label(item.done ? "완료 취소":"완료",systemImage:item.done ? "arrow.uturn.backward":"checkmark")}
                }
                if !item.row.field("note").isEmpty{Section("메모"){Text(item.row.field("note")).textSelection(.enabled)}}
                ForEach(item.kind.fields,id:\.0){key,title in
                    if !item.row.field(key).isEmpty{Section(title){Text(item.row.field(key)).textSelection(.enabled)}}
                }
                Section("관련 자료"){
                    if item.kind == .project || item.kind == .paper {
                        Button {
                            var next=LabRecord(.note)
                            if item.kind == .paper {next.row["links"] = .names([id]);next.row["type"] = .text("reading")}
                            next.row["project"] = .text(item.kind == .project ? id:item.row.field("project"))
                            newNote=next
                        }label:{Label("연구 노트 추가",systemImage:"square.and.pencil")}
                    }
                    ForEach(all.filter{$0.id != id && ($0.row.field("project")==id || item.row.field("project")==$0.id || $0.links.contains(id) || item.links.contains($0.id) || $0.manuscript?.groups.contains(where:{$0.papers.contains(id)})==true)}){record in
                        NavigationLink{LabDetails(library:library,id:record.id)}label:{LabRow(item:record)}
                    }
                }
                if item.kind == .paper{
                    Section("인용"){
                        Text(item.citation).textSelection(.enabled)
                        ShareLink(item:item.bibtex){Label("BibTeX 공유",systemImage:"square.and.arrow.up")}
                    }
                }
            }else{ContentUnavailableView("연구 기록 없음",systemImage:"doc.text")}
        }.navigationTitle(item?.kind.label ?? "연구실").navigationBarTitleDisplayMode(.inline)
            .toolbar{Button("편집"){edit=item}.disabled(item==nil)}
            .sheet(item:$edit){LabEditor(library:library,initial:$0)}
            .sheet(item:$newNote){LabEditor(library:library,initial:$0)}
            .alert("저장 실패",isPresented:$savingFailed){Button("확인"){}}
    }
}
