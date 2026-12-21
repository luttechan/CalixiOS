import SwiftUI

struct LabEditor:View {
    let library:CalixLibrary
    let initial:LabRecord
    @State private var draft:LabRecord
    @State private var tags:String
    @State private var manuscript:LabManuscript
    @State private var error=""
    @State private var discard=false
    @State private var existed=false
    @Environment(\.dismiss) private var dismiss
    init(library:CalixLibrary,initial:LabRecord){
        self.library=library;self.initial=initial
        _draft=State(initialValue:initial)
        _tags=State(initialValue:initial.tags.joined(separator:", "))
        _manuscript=State(initialValue:initial.manuscript ?? LabManuscript())
        _existed=State(initialValue:library.desk.researchRecords.contains{$0.id==initial.id})
    }
    private var kind:LabKind{draft.kind}
    private var all:[LabRecord]{library.desk.researchRecords}
    private var papers:[LabRecord]{all.filter{$0.kind == .paper && $0.id != initial.id}}
    private func text(_ key:String)->Binding<String>{
        Binding(get:{draft.row.field(key)},set:{draft.row[key] = .text($0)})
    }
    private func number(_ key:String)->Binding<String>{
        Binding(get:{draft.row[key]?.string ?? ""},set:{s in
            if s.isEmpty {draft.row[key]=nil}
            else if let number=Int(s), (0...9999999).contains(number){draft.row[key] = .whole(number)}
        })
    }
    private func flag(_ key:String)->Binding<Bool>{
        Binding(get:{draft.row.yes(key)},set:{draft.row[key] = .flag($0)})
    }
    private func dateField(_ key:String)->Binding<Date>{
        Binding(get:{
            let formatter=DateFormatter()
            formatter.locale=Locale(identifier:"en_US_POSIX")
            formatter.dateFormat=key=="day" ? "yyyy-MM-dd":"HH:mm"
            return formatter.date(from:draft.row.field(key)) ?? Date.now
        },set:{date in
            if key=="day" {
                let c=Calendar.current.dateComponents([.year,.month,.day],from:date)
                draft.row[key] = .text(String(format:"%04d-%02d-%02d",c.year ?? 2000,c.month ?? 1,c.day ?? 1))
            }else{draft.row[key] = .text(deskClock(date))}
        })
    }
    private var links:Binding<[String]>{Binding(get:{draft.links},set:{draft.row["links"] = .names($0)})}
    var body:some View {
        NavigationStack {
            Form {
                identity
                if kind == .paper {bibliography}
                if kind == .project {
                    Section("집필 원고") {
                        NavigationLink {
                            LabClasses(references:$manuscript,papers:papers)
                        }label:{LabeledContent("문헌 분류",value:"\(manuscript.groups.count)개")}
                    }
                } else {
                    Section("연결") {
                        Picker("연구 과제",selection:text("project")){
                            Text("지정 안 함").tag("")
                            ForEach(all.filter{$0.kind == .project && (!$0.archived || $0.id==draft.row.field("project"))}){p in Text(p.title).tag(p.id)}
                        }
                        NavigationLink {
                            PaperSelection(choices:papers,selection:links,limit:100)
                        }label:{LabeledContent("관련 논문",value:"\(draft.links.count)편")}
                    }
                }
                when
                Section("내용"){
                    TextField("메모",text:text("note"),axis:.vertical).lineLimit(3...10)
                    ForEach(kind.fields,id:\.0){key,label in
                        VStack(alignment:.leading,spacing:5){
                            Text(label).font(.caption).foregroundStyle(.secondary)
                            TextField(label,text:text(key),axis:.vertical).lineLimit(1...10)
                        }
                    }
                }
                Section("분류"){
                    TextField("태그 (쉼표로 구분)",text:$tags)
                    Toggle("상단 고정",isOn:flag("pinned"))
                    Toggle("보관",isOn:flag("archived"))
                }
            }
            .navigationTitle(kind.label).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction){Button("취소"){if changed{discard=true}else{dismiss()}}}
                ToolbarItem(placement:.confirmationAction){Button("저장"){save()}.disabled(draft.title.trimmed.isEmpty)}
            }
            .confirmationDialog("입력한 내용을 버릴까요?",isPresented:$discard,titleVisibility:.visible){Button("버리기",role:.destructive){dismiss()}}
            .alert("기록 확인",isPresented:Binding(get:{!error.isEmpty},set:{if !$0{error=""}})){Button("확인"){}}message:{Text(error)}
        }.interactiveDismissDisabled(changed)
    }
    private var changed:Bool{
        if draft != initial || tags != initial.tags.joined(separator:", "){return true}
        if let original=initial.manuscript {return original != manuscript}
        return !manuscript.source.isEmpty || manuscript.groups.count != 2 || manuscript.groups.contains{!$0.papers.isEmpty}
    }
    private var identity:some View {
        Section{
            TextField("제목",text:text("title"),axis:.vertical).font(.headline).lineLimit(1...6)
            if !kind.variants.isEmpty {
                Picker("유형",selection:text("type")){
                    ForEach(kind.variants,id:\.0){id,value in Text(value).tag(id)}
                }
            }
            Picker("상태",selection:text("status")){
                Text(kind == .paper ? "읽을 예정":"예정").tag("todo")
                Text(kind == .paper ? "읽는 중":"진행 중").tag("doing")
                Text(kind == .paper ? "완독":"완료").tag("done")
            }.pickerStyle(.segmented)
            if kind != .meeting && kind != .note {
                HStack {
                    Text(kind == .paper ? "읽은 쪽":"진행")
                    Spacer()
                    TextField("현재",text:number("current")).keyboardType(.numberPad).multilineTextAlignment(.trailing).frame(maxWidth:85)
                    Text("/")
                    TextField("목표",text:number("target")).keyboardType(.numberPad).frame(maxWidth:85)
                }
            }
        }
    }
    private var bibliography:some View{
        Section("서지 정보"){
            TextField("저자",text:text("author"))
            TextField("학술지",text:text("venue"))
            TextField("발행 연도",text:text("year")).keyboardType(.numberPad)
            TextField("DOI",text:text("doi")).textInputAutocapitalization(.never).autocorrectionDisabled()
            TextField("arXiv ID",text:text("arxiv")).textInputAutocapitalization(.never).autocorrectionDisabled()
        }
    }
    private var when:some View {
        Section("일정"){
            Toggle("날짜",isOn:Binding(get:{!draft.row.field("day").isEmpty},set:{on in
                draft.row["day"] = .text(on ? deskDate(.now):"")
                if !on {draft.row["at"] = .text("")}
            }))
            if !draft.row.field("day").isEmpty{
                DatePicker("날짜 선택",selection:dateField("day"),displayedComponents:.date)
                Toggle("시간",isOn:Binding(get:{!draft.row.field("at").isEmpty},set:{draft.row["at"] = .text($0 ? deskClock(.now):"")}))
                if !draft.row.field("at").isEmpty{DatePicker("시간 선택",selection:dateField("at"),displayedComponents:.hourAndMinute)}
            }
        }
    }
    private func save(){
        var out=draft
        let latest=all
        let previous=latest.first{$0.id==initial.id}
        if existed && previous != initial {error="다른 기기에서 수정한 기록입니다. 다시 열어 확인하세요.";return}
        out.row["tags"] = .names(tags.split(separator:",").map{String($0).trimmed}.filter{!$0.isEmpty}.reduce(into:[String]()){if !$0.contains($1){$0.append($1)}})
        out.row["title"] = .text(out.title.trimmed)
        out.row["doi"] = .text(out.row.field("doi").trimmed.replacingOccurrences(of:#"^(?:https?://(?:dx\.)?doi\.org/|doi:\s*)"#,with:"",options:[.regularExpression,.caseInsensitive]))
        out.row["arxiv"] = .text(out.row.field("arxiv").trimmed.replacingOccurrences(of:#"^(?:arxiv:\s*|https?://(?:www\.)?arxiv\.org/(?:abs|pdf)/)"#,with:"",options:[.regularExpression,.caseInsensitive]))
        if kind == .project {
            if let msg=manuscript.message {error=msg;return}
            guard let raw=try? JSONEncoder().encode(manuscript),let value=try? JSONDecoder().decode(DeskValue.self,from:raw) else{error="문헌 분류를 저장할 수 없습니다.";return}
            out.row["manuscript"]=value
        }
        if let issue=out.validate(latest){error=issue;return}
        if library.revise({$0.storeResearch(out)}) {dismiss()}else{error="저장 공간을 확인하세요."}
    }
}
