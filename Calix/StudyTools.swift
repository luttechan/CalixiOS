import SwiftUI
import Charts
import PDFKit
import UniformTypeIdentifiers

private struct DailyTotal: Identifiable {
    var day:Date
    var seconds:Int
    var id:Date { day }
}
struct StudyTrends:View {
    @Environment(\.locale) private var locale
    let library:CalixLibrary
    @State private var span = 7
    @State private var offset = 0
    @State private var selected:Date?
    private var days:[DailyTotal] {
        let cal = Calendar.current
        let today = cal.startOfDay(for:Date())
        let records = Dictionary(grouping:library.data.focusHistory) {cal.startOfDay(for:$0.started)}
        return (0..<span).compactMap { index in
            guard let day = cal.date(byAdding:.day,value:index-span+1-offset*span,to:today) else {return nil}
            return DailyTotal(day:day,seconds:records[day]?.reduce(0){$0+$1.seconds} ?? 0)
        }
    }
    var body:some View {
        let list = days, total = list.reduce(0){$0+$1.seconds}
        List {
            DeskBanner(symbol:"chart.bar.fill",title:deskTime(total),detail:"\(span)일 동안 집중한 시간")
            Section {
                Picker("기간",selection:$span) {Text("7일").tag(7); Text("30일").tag(30); Text("90일").tag(90)}
                    .pickerStyle(.segmented).onChange(of:span){_,_ in offset = 0; selected = nil}
                HStack {
                    Button { offset += 1; selected = nil } label:{Image(systemName:"chevron.left")}.accessibilityLabel("이전 기간")
                    Spacer()
                    Text((list.first?.day ?? .now).formatted(.dateTime.month().day().locale(locale)) + " – " + (list.last?.day ?? .now).formatted(.dateTime.month().day().locale(locale))).font(.subheadline)
                    Spacer()
                    Button {offset -= 1; selected = nil} label:{Image(systemName:"chevron.right")}.disabled(offset==0).accessibilityLabel("다음 기간")
                }.buttonStyle(.borderless)
                Chart(list) { d in
                    BarMark(x:.value("일자",d.day,unit:.day),y:.value("분",Double(d.seconds)/60))
                        .foregroundStyle(library.data.preferences.theme.accent.gradient).cornerRadius(3)
                }.chartXSelection(value:$selected).frame(height:186).padding(.vertical,8)
                if let selected, let item = list.first(where:{Calendar.current.isDate($0.day,inSameDayAs:selected)}) {
                    LabeledContent(item.day.formatted(.dateTime.year().month().day().locale(locale)),value:deskTime(item.seconds))
                }
                LabeledContent("하루 평균",value:deskTime(total/span))
                LabeledContent("10분 이상 공부한 날",value:"\(list.filter{$0.seconds>=600}.count)일")
                if let best = list.max(by:{$0.seconds<$1.seconds}), best.seconds>0 {
                    LabeledContent("최장 집중",value:"\(deskDate(best.day))  \(deskTime(best.seconds))")
                }
            }
            Section("날짜별 합계") {
                ForEach(Array(list.reversed()).filter{$0.seconds>0}) { d in
                    LabeledContent(d.day.formatted(.dateTime.year().month().day().locale(locale)),value:deskTime(d.seconds))
                }
            }
        }.studySurface().navigationTitle("학습 통계")
    }
}

struct PaperDesk:View {
    let library:CalixLibrary
    @State private var query = ""
    @State private var draft = false
    @State private var title = ""
    @State private var author = ""
    @State private var note = ""
    @State private var previous:DeskRow = [:]
    private var papers:[DeskRow] {
        let local = library.desk.items("research")
        let ids = Set(local.map{$0.field("id")})
        let pc = library.desk.records["research"]?.array.map(\.object).filter{!ids.contains($0.field("id"))} ?? []
        return (local+pc).filter{ row in
            query.isEmpty || ["title","author","note","doi","finding","quote"].map{row.field($0)}.joined(separator:" ").localizedCaseInsensitiveContains(query)
        }.sorted{$0.yes("pinned") && !$1.yes("pinned")}
    }
    private func open(_ row:DeskRow) {
        previous = row; title = row.field("title"); author = row.field("author"); note = row.field("note");draft = true
    }
    var body:some View {
        List {
            DeskBanner(symbol:"books.vertical",title:"\(papers.count)건",detail:"논문과 연구 노트")
            Section {
                Button {open([:])} label:{ Label("논문 등록",systemImage:"plus") }
                NavigationLink {InterpreterDesk(library:library)} label:{Label("Calix Interpreter",systemImage:"doc.richtext")}
            }
            ForEach(papers,id:\.self){ row in
                Button {open(row)} label:{
                    VStack(alignment:.leading,spacing:7) {
                        if row.yes("pinned") { Image(systemName:"pin.fill").foregroundStyle(.orange) }
                        Text(row.field("title")).font(.headline)
                        if !row.field("author").isEmpty { Text(row.field("author")).font(.subheadline) }
                        Text(row.field("note")).lineLimit(3).font(.caption).foregroundStyle(.secondary)
                    }.padding(.vertical,6)
                }.buttonStyle(.plain)
            }
        }.studySurface().navigationTitle("연구실").searchable(text:$query,prompt:"제목, 저자, DOI, 인용문")
        .sheet(isPresented:$draft) {
            NavigationStack{
                Form {
                    TextField("제목",text:$title,axis:.vertical)
                    TextField("저자",text:$author)
                    if !previous.field("id").isEmpty {NavigationLink("원문 PDF") {InterpreterDesk(library:library,paperID:previous.field("id"))}}
                    if !previous.field("doi").isEmpty {Text(previous.field("doi")).textSelection(.enabled)}
                    Section("연구 노트"){ TextEditor(text:$note).frame(minHeight:150) }
                    ForEach(["method","finding","limits","quote","question"],id:\.self) { key in
                        if !previous.field(key).isEmpty {
                            Section(["method":"연구 방법","finding":"결과","limits":"한계","quote":"인용","question":"연구 질문"][key] ?? key) {
                                Text(previous.field(key)).textSelection(.enabled)
                            }
                        }
                    }
                }.navigationTitle("문헌 정보").navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement:.cancellationAction){ Button("취소") {draft=false} }
                    ToolbarItem(placement:.confirmationAction){ Button("저장"){
                        var row = previous
                        if row["id"]==nil {row["id"] = .text(deskID());row["kind"] = .text("paper")}
                        row["title"] = .text(title.trimmed); row["author"] = .text(author); row["note"] = .text(note)
                        if library.revise({$0.save("research",row)}) {draft=false}
                    }.disabled(title.trimmed.isEmpty || title.count>300 || author.count>300 || note.count>12000) }
                }
            }
        }
    }
}
