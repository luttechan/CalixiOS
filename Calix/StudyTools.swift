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

struct ExamDesk:View {
    @Environment(\.locale) private var locale
    let library:CalixLibrary
    @State private var minutes = 60
    @State private var title = ""
    @State private var full = false
    @State private var stopping = false
    @State private var score = ""
    @State private var note = ""
    @State private var reviewID = ""
    private var desk:StudyDeskData { library.desk }
    private let presets:[(String,Int)] = [("TOEIC",120),("IELTS",60),("HSK",90),("JLPT",105),("수능 국어",80),("수능 수학",100),("수능 영어",70)]
    private func finish(){
        guard let start = desk.examStart else {return}
        let spent = min(desk.examDuration,max(0,Int(Date().timeIntervalSince(start))))
        let id = UUID()
        if library.update({ data in
            guard var state = data.studyDesk, state.examStart==start else {return}
            if spent > 0 {
                data.focusHistory.append(CalixFocusRecord(id:id,started:start,seconds:spent))
                let key = id.uuidString.replacingOccurrences(of:"-",with:"").lowercased()
                state.save("exam",["id":.text(key),"title":.text(state.examTitle),"duration":.whole(state.examDuration/60),
                      "spent":.whole(spent*1000),"stamp":.whole(Int(start.timeIntervalSince1970*1000))])
            }
            state.examStart = nil
            data.studyDesk = state
        }) { full = false }
    }
    private var history:[DeskRow] {
        let remote = desk.records["practice"]?["record"].array.map(\.object) ?? []
        var all = remote.filter { desk.edits["exam/"+$0.field("id")] == nil }
        all.append(contentsOf:desk.items("exam"))
        return all.sorted{$0.number("stamp")>$1.number("stamp")}
    }
    var body:some View {
        List {
            if let start = desk.examStart {
                Button("시험 화면으로 돌아가기") { full = true }
                Text(start.addingTimeInterval(Double(desk.examDuration)),style:.time)
            } else {
                DeskBanner(symbol:"timer",title:"\(minutes)분",detail:title.trimmed.isEmpty ? "모의고사 제한 시간" : title)
                Section("시험 설정") {
                    Menu("시험 선택") {
                        ForEach(presets.indices,id:\.self){ i in
                            Button(presets[i].0){title = presets[i].0; minutes = presets[i].1}
                        }
                        ForEach(desk.records["practice"]?["plan"].array ?? [],id:\.self) { plan in
                            Button(plan["paper"]["title"].string) {
                                title = plan["paper"]["title"].string
                                minutes = min(720,max(1,plan["paper"]["stages"].array.reduce(0){$0+$1.object.number("minutes")}))
                            }
                        }
                    }
                    TextField("시험명",text:$title)
                    Stepper("순수 시험 시간 \(minutes)분",value:$minutes,in:1...720)
                    if library.data.focus != nil { Text("집중 타이머 실행 중").foregroundStyle(.secondary) }
                    Button("시험 시작") {
                        guard library.data.focus == nil, desk.examStart == nil else {return}
                        if library.revise({ $0.examStart = Date(); $0.examDuration = minutes*60; $0.examTitle = title.trimmed }) { full = true }
                    }.disabled(library.data.focus != nil || title.trimmed.isEmpty || title.count>90)
                }
            }
            Section("응시 기록") {
                if history.isEmpty { Label("아직 응시 기록이 없습니다.",systemImage:"doc.text").foregroundStyle(.secondary) }
                ForEach(history,id:\.self){ row in
                    let label = row.field("title").isEmpty ? row["paper"]?["title"].string ?? "" : row.field("title")
                    VStack(alignment:.leading,spacing:6) {
                        Text(label).font(.headline)
                        Text(Date(timeIntervalSince1970:Double(row.number("stamp"))/1000).formatted(.dateTime.month().day().hour().minute().locale(locale)) + "  " + deskTime(row.number("spent")/1000)).font(.caption)
                        let mark = row["assessment"]?["overall"].string ?? row.field("score")
                        if !mark.isEmpty {Text("점수 \(mark)")}
                        let memo = row["assessment"]?["note"].string ?? row.field("note")
                        if !memo.isEmpty {Text(memo)}
                        if row["paper"]?["code"].string == "ios" || row["paper"] == nil {
                            if reviewID == row.field("id") {
                                TextField("점수 (100점 만점)",text:$score).keyboardType(.decimalPad)
                                TextField("오답과 소감",text:$note,axis:.vertical)
                                Button("저장") {
                                    var item = row
                                    item["assessment"] = nil
                                    item["score"] = .text(score); item["note"] = .text(String(note.prefix(2500)))
                                    if library.revise({$0.save("exam",item)}){reviewID=""}
                                }.disabled(!score.isEmpty && !(0...100).contains(Double(score) ?? -1))
                            } else {
                                Button("가채점") { reviewID=row.field("id");score=mark;note=memo }
                            }
                        }
                    }.padding(.vertical,4)
                }
            }
        }.studySurface().navigationTitle("실전 모의고사")
        .fullScreenCover(isPresented:$full) {
            if let start = desk.examStart {
                TimelineView(.periodic(from:.now,by:1)) { now in
                    let rest = max(0,desk.examDuration-Int(now.date.timeIntervalSince(start)))
                    VStack(spacing:32) {
                        Text(desk.examTitle).font(.title2.bold())
                        Text(String(format:"%02d:%02d:%02d",rest/3600,rest%3600/60,rest%60))
                            .font(.system(size:110,weight:.bold,design:.rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.25)
                        ProgressView(value:Double(rest),total:Double(max(1,desk.examDuration))).tint(.mint)
                        Button(rest==0 ? "기록 저장" : "시험 종료"){ if rest==0 {finish()} else { stopping=true } }.buttonStyle(.bordered)
                    }.padding(24).frame(maxWidth:.infinity,maxHeight:.infinity).background(Color.black.ignoresSafeArea()).foregroundStyle(.white)
                }.confirmationDialog("시험을 종료할까요?",isPresented:$stopping) {
                    Button("종료",role:.destructive,action:finish)
                }
            }
        }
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
    @State private var importer = false
    @State private var document:PDFDocument?
    @State private var showing = false
    @State private var error = ""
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
                Button {importer=true} label:{Label("기기에서 PDF 열기",systemImage:"doc.richtext")}
                if !error.isEmpty {Text(error).foregroundStyle(.red)}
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
        .fileImporter(isPresented:$importer,allowedContentTypes:[.pdf]){ result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer {if access {url.stopAccessingSecurityScopedResource()}}
                guard let pdf = PDFDocument(data:try Data(contentsOf:url,options:.mappedIfSafe)), !pdf.isLocked, pdf.pageCount>0 else { throw AuroraLinkError.response }
                document = pdf;showing=true;error=""
            } catch {self.error="PDF를 열지 못했습니다."}
        }
        .sheet(isPresented:$showing,onDismiss:{document=nil}) {
            NavigationStack {
                if let document { PaperViewer(document:document).toolbar{Button("닫기"){showing=false}} }
            }
        }
    }
}
private struct PaperViewer:UIViewRepresentable {
    let document:PDFDocument
    func makeUIView(context:Context) -> PDFView {
        let view = PDFView()
        view.document = document; view.autoScales = true;view.displayMode = .singlePageContinuous
        return view
    }
    func updateUIView(_ view:PDFView,context:Context){}
}

struct OrchardDesk:View {
    let library:CalixLibrary
    @State private var message = ""
    private var stats:DeskRow { library.desk.records["rewards"]?.object ?? [:] }
    private let names = ["토마토","바나나","망고","키위","파인애플","마라탕","과일 탕후루","소요산","월하백련","황금사과","별의 열매","암브로시아","엘릭서","이그드라실","천상의 이슬","퀸테센스","아스트룸","엠피레움","아이테르니타스","캘릭스","루멘 프리마","아스트롤라비움","성해수","오케아노스","엘리시움","크로노스","모나드","아페이론","압솔루툼","Calix Omnium"]
    private func reserve(_ action:String) {
        let row:DeskRow = ["id":.text(deskID()),"action":.text(action),"day":.text(deskDate(Date()))]
        if library.revise({$0.save("care",row)}) { message = "다음 동기화에서 적용됩니다." }
    }
    var body:some View {
        let tier = min(29,max(0,stats.number("earnedTier")))
        let queued = library.desk.items("care")
        List {
            if stats.isEmpty {
                ContentUnavailableView("과수원 연결",systemImage:"leaf",description:Text("Aurora에서 과수원 데이터를 동기화하세요."))
                NavigationLink("CalixCloud") { MobileCloudView(library:library) }
            } else {
                VStack(spacing:16) {
                    ZStack {
                        Circle().fill(.mint.opacity(0.12)).frame(width:138,height:138)
                        Circle().stroke(.mint.opacity(0.3),lineWidth:1).frame(width:126,height:126)
                        Ellipse().fill(.black.opacity(0.25)).frame(width:68,height:9).offset(y:42)
                        Image("Pet\(tier)").interpolation(.none).resizable().scaledToFit()
                            .frame(width:120,height:96).accessibilityHidden(true)
                    }
                    Text("Lv. \(tier+1)  \(names[tier])").font(.title2.bold())
                    if let next = Double(stats.field("next")),let current = Double(stats.field("current")), next>current {
                        let growth = Double(stats.field("stageGrowth")) ?? 0
                        ProgressView(value:min(1,max(0,(growth-current)/(next-current)))).tint(.mint)
                        Text("다음 단계까지 \(Int(max(0,next-growth)))").font(.caption)
                    }
                }.frame(maxWidth:.infinity).padding(24).foregroundStyle(.white)
                    .background(LinearGradient(colors:[Color(red:0.09,green:0.21,blue:0.24),Color(red:0.07,green:0.08,blue:0.14),.black],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:22))
                    .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                Section("돌보기") {
                    LabeledContent("사용 가능",value:"\(max(0,stats.number("balance")-queued.filter{$0.field("action")=="feed"}.count)) P")
                    Button {reserve("feed")} label:{Label("먹이 주기",systemImage:"carrot")}
                        .disabled(queued.filter{$0.field("action")=="feed"}.count>=stats.number("balance"))
                    Button {reserve("pet")} label:{Label("쓰다듬기",systemImage:"heart")}
                        .disabled(queued.filter{$0.field("action")=="pet"}.count>=stats.number("pets_left"))
                    Button {reserve("water")} label:{Label("물 주기",systemImage:"drop")}
                        .disabled(stats.yes("watered_today") || queued.contains{$0.field("action")=="water"})
                    if !queued.isEmpty {LabeledContent("반영 대기",value:"\(queued.count)건")}
                    if !message.isEmpty { Text(message).font(.footnote) }
                }
                Section("집중 기록") {
                    LabeledContent("연속 학습",value:"\(stats.number("streak"))일")
                    LabeledContent("집중 포인트",value:stats.field("paidBalance")+" P")
                }
            }
        }.studySurface().navigationTitle("별빛 과수원")
    }
}
