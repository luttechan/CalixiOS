import SwiftUI

extension DeskEdit {
    var category:String {
        ["day":"생활 기록","goal":"목표","habit":"습관","medicine":"복약","book":"독서","quote":"구절","block":"학습 일정",
         "memo":"메모","research":"연구실","enrollment":"수강신청 계획표","care":"과일 돌보기","room":"소꿉집",
         "style":"과수원 꾸미기","rest":"휴식","exam":"시험 결과","examPlan":"모의고사 계획표"][kind] ?? "기록"
    }
    var canRetry:Bool{!["care","room"].contains(kind)}
    func server(_ desk:StudyDeskData)->DeskRow?{
        let values:[DeskValue]
        switch kind{
        case "style":return ["id":.text(id),"choice":desk.records.subtree("workshop")["styles"][id]]
        case "enrollment":return desk.records.subtree("enrollment").object[id]?.object
        case "research":values=desk.records.subtree("research").array
        case "exam","examPlan":values=desk.records.subtree("practice")[kind=="exam" ? "record":"plan"].array
        case "care","room","rest":return nil
        default:values=desk.records.subtree("planner")[kind].array
        }
        return values.first{$0["id"].string==id}?.object
    }
    static func content(_ item:DeskValue,depth:Int=0)->String{
        guard depth<6 else{return "…"}
        switch item {
        case let .list(values):return values.prefix(30).map{content($0,depth:depth+1)}.joined(separator:"\n")
        case let .map(values):
            return values.keys.filter{!omitted.contains($0)}.sorted().prefix(32).compactMap{key -> String? in
                guard let field=values[key] else{return nil}
                let value=content(field,depth:depth+1)
                guard !value.isEmpty else{return nil}
                return (terms[key] ?? key)+"  "+String(value.prefix(320))
            }.joined(separator:"\n")
        default:return String(item.string.prefix(1600))
        }
    }
    static let omitted:Set<String> = ["id","rev","turn","castTicket","sequence","version","expect","before","active_from","updatedAt","parent"]
    static let terms=[
        "choice":"설정","title":"제목","text":"내용","oneLine":"오늘의 한 줄","name":"이름","day":"날짜","note":"메모","notes":"메모","page":"현재 쪽",
        "pinned":"고정","date":"날짜","memo":"메모","done":"완료","seconds":"초","count":"수량","action":"동작","who":"어시스턴트","item":"대상",
        "review":"복습","subject":"과목","at":"시작","duration":"소요 시간","mood":"기분","weather":"날씨","water":"수분","bed":"취침",
        "wake":"기상","meals":"식사","doses":"복약","quote":"구절","author":"저자","progress":"진행도","target":"목표","unit":"단위",
        "times":"시각","start":"시작일","until":"종료일","tags":"태그","archived":"보관","log":"기록","url":"링크","color":"색상","body":"내용",
        "kind":"분류","paused":"중지","amount":"분량","year":"연도","publisher":"출판사","term":"학기","paper":"시험지","assessment":"가채점"
    ]
    static func title(_ row:DeskRow?)->String {
        guard let row else{return "삭제 요청"}
        for key in ["title","name","oneLine","text","day","note","subject"] where !row.field(key).isEmpty{return String(row.field(key).prefix(100))}
        let action=row.field("action")
        if !action.isEmpty{return ["feed":"먹이 주기","water":"물 주기","pet":"쓰다듬기","world_end":"별의 항로","name":"집 이름 변경","bond":"호감도","equip":"배치","open":"상자 열기","fuse":"합성","star":"강화"][action] ?? "과수원 변경"}
        return row.field("id").count==10 ? row.field("id"):"변경 내용"
    }
}

struct MobileConflicts:View {
    let library:CalixLibrary
    private var desk:StudyDeskData{library.desk}
    var body:some View{
        List{
            if desk.conflicts.isEmpty{ContentUnavailableView("검토 완료",systemImage:"checkmark.circle").listRowBackground(Color.clear)}
            else{
                ForEach(desk.conflicts.keys.sorted(),id:\.self){key in
                    if let item=desk.conflicts[key]{
                        NavigationLink{ChangeDetail(library:library,key:key,edit:item)}label:{
                            VStack(alignment:.leading,spacing:6){
                                Text(item.category).font(.caption.bold()).foregroundStyle(.mint)
                                Text(DeskEdit.title(item.value)).lineLimit(2)
                            }.padding(.vertical,5)
                        }
                    }
                }
            }
        }.studySurface().navigationTitle("동기화 검토")
    }
}
private struct ChangeDetail:View{
    let library:CalixLibrary
    let key:String
    let edit:DeskEdit
    @State private var action=""
    @State private var issue=""
    @Environment(\.dismiss) private var dismiss
    private func apply(){
        guard library.desk.conflicts[key]==edit else{issue="변경 사항을 다시 확인하세요.";return}
        let resend=action=="iPhone 변경 재적용"
        guard !resend || (edit.canRetry && library.desk.edits[key]==nil) else{issue="수정한 기록이 전송 대기 중입니다.";return}
        if library.revise({desk in
            if resend{
                var next=edit
                next.base=desk.versions[key]
                desk.edits[key]=next
            }
            desk.conflicts.removeValue(forKey:key)
        }){dismiss()}else{issue="결과를 저장하지 못했습니다."}
    }
    var body:some View{
        let remote=edit.server(library.desk)
        let local=edit.value
        let fields=Set(remote?.map{$0.key} ?? []).union(local?.map{$0.key} ?? []).subtracting(DeskEdit.omitted).sorted()
        List{
            if !issue.isEmpty {Text(issue).foregroundStyle(.orange)}
            if !edit.canRetry{
                Section{
                    Text(DeskEdit.title(local)).font(.headline)
                    Text("Aurora에서 반영되지 않은 동작입니다. 포인트와 아이템을 확인한 뒤 과수원에서 다시 시도하세요.")
                }
            }else{
                Section("iPhone"){Text(DeskEdit.title(local)).font(.headline)}
                Section("Aurora"){Text(remote==nil ? "해당 기록 없음":DeskEdit.title(remote)).font(.headline)}
                ForEach(fields,id:\.self){field in
                    let a=local?[field],b=remote?[field]
                    if a != b{
                        Section(DeskEdit.terms[field] ?? field){
                            value("iPhone",a)
                            value("Aurora",b)
                        }
                    }
                }
            }
            Section{
                if edit.canRetry && library.desk.edits[key]==nil{
                    Button("iPhone 변경 재적용"){action="iPhone 변경 재적용"}
                }
                Button(edit.canRetry ? "PC 기록 유지":"검토 완료"){action=edit.canRetry ? "PC 기록 유지":"검토 완료"}
            }
        }.studySurface().navigationTitle(edit.category).navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(action,isPresented:Binding(get:{!action.isEmpty},set:{if !$0{action=""}}),titleVisibility:.visible){
                Button("확인"){apply()}
                Button("취소",role:.cancel){}
            }message:{Text(action=="iPhone 변경 재적용" ? "다음 동기화 때 이 변경을 다시 보냅니다.":"보관한 충돌 기록을 지웁니다.")}
    }
    private func value(_ source:String,_ data:DeskValue?)->some View{
        VStack(alignment:.leading,spacing:4){
            Text(source).font(.caption.bold()).foregroundStyle(.secondary)
            Text(data.map{DeskEdit.content($0)} ?? "—").textSelection(.enabled)
        }
    }
}
