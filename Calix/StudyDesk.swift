import SwiftUI

func deskID() -> String { UUID().uuidString.replacingOccurrences(of:"-",with:"").lowercased() }
enum StudyZone {
    static let calendar:Calendar = {
        var cal=Calendar(identifier:.gregorian)
        cal.timeZone=TimeZone(identifier:"Asia/Seoul") ?? .current
        return cal
    }()
    static func key(_ value:Date)->String{
        let n=calendar.dateComponents([.year,.month,.day],from:value)
        return String(format:"%04d-%02d-%02d",n.year ?? 0,n.month ?? 0,n.day ?? 0)
    }
}
func deskDate(_ value: Date) -> String { StudyZone.key(value) }
func deskClock(_ value: Date) -> String {
    let cal = StudyZone.calendar
    return String(format:"%02d:%02d",cal.component(.hour,from:value),cal.component(.minute,from:value))
}
func deskTime(_ seconds: Int) -> String {
    seconds >= 3600 ? "\(seconds/3600)시간 \(seconds%3600/60)분" : "\(seconds/60)분"
}
extension CalixLibrary {
    var desk: StudyDeskData { data.studyDesk ?? StudyDeskData() }
    @discardableResult func revise(_ change: (inout StudyDeskData) -> Void) -> Bool {
        update { data in
            var draft = data.studyDesk ?? StudyDeskData()
            change(&draft)
            data.studyDesk = draft
        }
    }
}
struct DeskBanner: View {
    let symbol, title, detail: String
    @Environment(\.vesperTheme) private var theme
    var body: some View {
        HStack(spacing:16) {
            Image(systemName:symbol).font(.title2).frame(width:52,height:52)
                .background(.white.opacity(0.13),in:RoundedRectangle(cornerRadius:17))
            VStack(alignment:.leading,spacing:6) {
                Text(detail).font(.subheadline).foregroundStyle(.white.opacity(0.78))
                Text(title).font(.title2.bold()).monospacedDigit()
            }
            Spacer(minLength:0)
        }.padding(20).foregroundStyle(.white)
         .background(LinearGradient(colors:[Color(hue:theme.hue,saturation:0.39,brightness:0.30),Color(hue:theme.secondaryHue,saturation:0.46,brightness:0.18)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:22))
         .listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
    }
}
private struct Draft: Identifiable {
    var id = UUID()
    let kind:String
    let row:DeskRow
}
struct StudyDesk: View {
    let library:CalixLibrary
    @State private var date = Date()
    @State private var section = "block"
    @State private var draft:Draft?
    @State private var query = ""
    init(library:CalixLibrary,date:Date = .now){
        self.library=library
        _date=State(initialValue:date)
    }
    private var day:String { deskDate(date) }
    private var desk:StudyDeskData { library.desk }
    private var current:DeskRow { desk.items("day").first { $0.field("id")==day } ?? ["id":.text(day)] }
    private var rows:[DeskRow] {
        desk.items(section).filter {
            (section != "block" || $0.field("day")==day) && !$0.yes("archived") &&
            (query.isEmpty || [$0.field("title"),$0.field("text"),$0.field("author"),$0.field("note")].joined().localizedCaseInsensitiveContains(query))
        }.sorted {
            if $0.yes("pinned") != $1.yes("pinned") { return $0.yes("pinned") }
            return $0.field("at") < $1.field("at")
        }
    }
    private func edit(_ kind:String,_ row:DeskRow) { draft = Draft(kind:kind,row:row) }
    private func toggle(_ row:DeskRow) {
        if section == "habit" {
            var today = current, list = today["checks"]?.array ?? []
            let ref = DeskValue.text(row.field("id"))
            if list.contains(ref) { list.removeAll { $0 == ref } } else { list.append(ref) }
            today["checks"] = .list(list)
            library.revise { $0.save("day",today) }
        } else {
            var item = row
            item["done"] = .flag(!row.yes("done"))
            library.revise { $0.save("block",item) }
        }
    }
    @ViewBuilder private func item(_ row:DeskRow) -> some View {
        HStack(spacing:12) {
            if section == "block" || section == "habit" {
                let done = section=="habit" ? current["checks"]?.array.contains(.text(row.field("id"))) == true : row.yes("done")
                Button { toggle(row) } label: {
                    Image(systemName:done ? "checkmark.circle.fill" : "circle").font(.title2)
                }.buttonStyle(.borderless).accessibilityLabel(done ? "완료 취소":"완료")
                 .disabled(day > deskDate(.now) || (section=="habit" && (row.field("start") > day || !(row["weekdays"]?.array.contains(.whole((StudyZone.calendar.component(.weekday,from:date)+5)%7)) ?? true))))
            }
            Button { edit(section,row) } label: {
                VStack(alignment:.leading,spacing:6) {
                    Text(row.field(section=="memo" ? "text":"title")).font(.body.weight(.medium)).lineLimit(4)
                    if section == "book" {
                        Text("\(row.field("author"))  \(row.number("page")) / \(row.number("total"))쪽").font(.caption)
                        if row.number("total") > 0 { ProgressView(value:min(1,Double(row.number("page"))/Double(row.number("total")))) }
                    } else if section == "goal" {
                        let count = progress(row)
                        Text("\(row.field("end"))까지  \(count) / \(row.number("target"))").font(.caption)
                        ProgressView(value:min(1,Double(count)/Double(max(1,row.number("target")))))
                    } else if section == "block" {
                        Text("\(row.field("at"))  \(row.number("duration"))분  \(row.field("subject"))").font(.caption).foregroundStyle(.secondary)
                    } else if section == "memo" && row.yes("pinned") { Label("고정",systemImage:"pin.fill").font(.caption) }
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }.buttonStyle(.plain)
        }.padding(.vertical,5)
    }
    private func progress(_ row:DeskRow)  -> Int {
        func within(_ key:String)->Bool { key >= row.field("start") && key <= row.field("end") }
        let sessions = library.data.focusHistory.filter { within(deskDate($0.started)) }
        switch row.field("metric") {
        case "focus": return sessions.reduce(0){$0+$1.seconds}/60
        case "studyDays": return Dictionary(grouping:sessions,by:{deskDate($0.started)}).values.filter { $0.reduce(0) { $0+$1.seconds } >= 600 }.count
        case "books": return desk.items("book").filter{within($0.field("finished"))}.count
        case "pages": return desk.items("book").reduce(0) { n,book in n+(book["log"]?.object.filter{within($0.key)}.values.reduce(0){$0+(Int($1.string) ?? 0)} ?? 0) }
        case "steps": return row["steps"]?.array.filter{$0["done"] == .flag(true)}.count ?? 0
        case "review": return (desk.records["focus_activities"]?.array.filter{$0.object.number("review")==1 && within($0["day"].string)}.reduce(0){ $0+$1.object.number("seconds") } ?? 0)/60
        default: return row.number("count")
        }
    }
    var body: some View {
        List {
            let seconds = library.data.focusHistory.filter { deskDate($0.started)==day }.reduce(0){ $0+$1.seconds }
            DeskBanner(symbol:"book.pages",title:deskTime(seconds),detail:"선택한 날의 집중 시간")
            Section {
                DatePicker("날짜",selection:$date,displayedComponents:.date)
                NavigationLink{DailyMealDesk(library:library,date:date)}label:{
                    Label("식단과 영양",systemImage:"fork.knife")
                    Spacer()
                    if let value=DailyIntake(current).totals["kcal"]{Text(FoodValues.format(value)+" kcal").foregroundStyle(.secondary)}
                }.disabled(day > deskDate(.now))
                NavigationLink{RemedyDesk(library:library,date:date)}label:{Label("복약 관리",systemImage:"pills")}
                Button { edit("day",current) } label:{
                    Label(current.field("oneLine").isEmpty ? "오늘의 한 줄과 생활 기록" : current.field("oneLine"),systemImage:"square.and.pencil")
                }.disabled(day > deskDate(.now))
            }
            Section {
                Picker("항목",selection:$section) {
                    Text("계획").tag("block"); Text("메모").tag("memo"); Text("독서").tag("book")
                    Text("목표").tag("goal"); Text("습관").tag("habit")
                }.pickerStyle(.segmented).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                ForEach(rows,id:\.self) { row in item(row) }
                if rows.isEmpty {
                    ContentUnavailableView(query.isEmpty ? "첫 기록을 추가하세요" : "검색 결과 없음",systemImage:"square.and.pencil")
                }
                Button { edit(section,["id":.text(deskID()),"day":.text(day),"start":.text(day),"end":.text(day)]) } label:{ Label("기록 추가",systemImage:"plus") }
            }
            if day<=deskDate(.now){ DayPhotos(library:library,day:day) }
            if !desk.conflicts.isEmpty {
                Section("양쪽에서 수정된 기록") {
                    ForEach(desk.conflicts.keys.sorted(),id:\.self) { key in
                        if let edit = desk.conflicts[key] {
                            let row = edit.value ?? [:]
                            if edit.value == nil {Text("삭제 요청")} else if edit.kind=="care" {Text(["feed":"먹이 주기","water":"물 주기","pet":"쓰다듬기"][row.field("action")] ?? "돌보기")}
                            Text([row.field("title"),row.field("text"),row.field("oneLine"),row.field("note")].filter{!$0.isEmpty}.joined(separator:"\n"))
                            if !["care","room"].contains(edit.kind) && desk.edits[key] == nil { Button("iPhone 변경 재적용") { library.revise { data in
                                var change = edit; change.base = data.versions[key]; data.edits[key]=change; data.conflicts[key]=nil
                            } }
                            }
                            Button("PC 기록 유지") { library.revise { $0.conflicts[key]=nil } }
                        }
                    }
                }
            }
        }
        .studySurface().navigationTitle("플래너").environment(\.timeZone,StudyZone.calendar.timeZone)
        .toolbar{ToolbarItem(placement:.primaryAction){
            NavigationLink{ProgressMonth(library:library)}label:{Label("학습 달력",systemImage:"calendar")}
        }}
        .searchable(text:$query,prompt:"계획, 메모, 도서 검색")
        .sheet(item:$draft){ value in DeskEditor(library:library,kind:value.kind,row:value.row) }
    }
}

private struct DeskEditor: View {
    let library:CalixLibrary
    let kind:String
    @State var row:DeskRow
    @Environment(\.dismiss) private var dismiss
    @State private var deletion = false
    @State private var message = ""
    @State private var outside = ""
    private func string(_ key:String,_ limit:Int = 120) -> Binding<String> {
        Binding(get:{row.field(key)},set:{ row[key] = .text(String($0.prefix(limit))) })
    }
    private func flag(_ key:String) -> Binding<Bool> {
        Binding(get:{row.yes(key)},set:{row[key] = .flag($0)})
    }
    private func number(_ key:String,_ fallback:Int=0) -> Binding<Int> {
        Binding(get:{row[key] == nil ? fallback : row.number(key)},set:{row[key] = .whole($0)})
    }
    private func date(_ key:String) -> Binding<Date> {
        Binding(get:{AuroraCodec.date(row.field(key)) ?? Date()},set:{row[key] = .text(deskDate($0))})
    }
    @ViewBuilder private var daily:some View {
        Section(row.field("id")) {
            TextField("오늘의 한 줄",text:string("oneLine",80))
            TextField("메모",text:string("note",600),axis:.vertical)
            TextField("오늘 잘한 일",text:string("win",320),axis:.vertical)
            TextField("내일 할 일",text:string("tomorrow",320),axis:.vertical)
            Picker("날씨",selection:string("weather")){
                Text("선택 안 함").tag(""); Text("맑음").tag("sun"); Text("구름 조금").tag("partly")
                Text("흐림").tag("cloud"); Text("비").tag("rain"); Text("눈").tag("snow")
                Text("뇌우").tag("storm"); Text("안개").tag("fog"); Text("바람").tag("wind")
            }
            HStack{Text("기온"); TextField("°C",text:$outside).multilineTextAlignment(.trailing).keyboardType(.numbersAndPunctuation)}
            Stepper("기분 \(row.number("mood")) / 5",value:number("mood"),in:0...5)
        }
        Section("수면과 생활") {
            HStack { Text("취침"); TextField("23:00",text:string("bed",5)).multilineTextAlignment(.trailing) }
            HStack { Text("기상"); TextField("07:00",text:string("wake",5)).multilineTextAlignment(.trailing) }
            if let sleep=LifeLog.sleep(row){ LabeledContent("수면 시간",value:sleep) }
            Stepper("수면의 질 \(row.number("quality")) / 5",value:number("quality"),in:0...5)
            HStack {Text("오늘 취침");TextField("23:30",text:string("night",5)).multilineTextAlignment(.trailing)}
            Stepper("물 \(row.number("water"))잔",value:number("water"),in:0...99)
            Picker("음주",selection:string("alcohol")){ Text("미기록").tag(""); Text("예").tag("yes"); Text("아니요").tag("no") }
        }
        MealBook(row:$row)
        DailyReadings(row:$row)
        if !library.desk.health { Text("생활 기록은 건강 정보 동의 전까지 이 기기에만 저장됩니다.").font(.footnote) }
    }
    @ViewBuilder private var fields:some View {
        if kind=="day" { daily }
        else if kind=="memo" {
            Section("메모") {
                TextEditor(text:string("text",2000)).frame(minHeight:190)
                Toggle("상단 고정",isOn:flag("pinned"))
                PlanColor(row:$row,fallback:"lemon")
            }
        } else {
            Section {
                TextField("제목",text:string("title",kind=="habit" ? 54 : kind=="book" ? 140 : kind=="block" ? 96:80))
                PlanColor(row:$row,fallback:kind=="book" ? "sky":"mint")
                if kind=="block" {
                    Picker("분류",selection:Binding(get:{row["category"]?.string ?? "study"},set:{row["category"] = .text($0)})){
                        Text("공부").tag("study");Text("복습").tag("review");Text("시험").tag("exam");Text("과제").tag("assignment");Text("독서").tag("reading")
                    }
                    DatePicker("날짜",selection:date("day"),displayedComponents:.date)
                    TextField("과목",text:string("subject",48))
                    TextField("시작 시각 09:00",text:string("at",5))
                    Stepper("\(number("duration",30).wrappedValue)분",value:number("duration",30),in:0...1440,step:5)
                    Toggle("우선순위",isOn:flag("priority"))
                    TextField("메모",text:string("note",500),axis:.vertical)
                } else if kind=="book" {
                    TextField("저자",text:string("author",80))
                    HStack{ Text("읽은 쪽"); TextField("0",value:number("page"),format:.number).multilineTextAlignment(.trailing).keyboardType(.numberPad) }
                    HStack{ Text("전체 쪽"); TextField("0",value:number("total"),format:.number).multilineTextAlignment(.trailing).keyboardType(.numberPad) }
                    Picker("독서 상태",selection:string("state")) {
                        Text("읽는 중").tag("reading"); Text("읽을 예정").tag("later"); Text("완독").tag("finished")
                    }
                    if row.field("state")=="reading"{Toggle("대표 도서",isOn:flag("pinned"))}
                    if let saved=library.desk.items("book").first(where:{$0.field("id")==row.field("id")}){
                        NavigationLink { BookExcerpts(library:library,book:saved) } label:{Label("책 속 한 줄",systemImage:"quote.opening")}
                    }
                } else if kind=="habit" {
                    DatePicker("시작",selection:date("start"),displayedComponents:.date)
                    ForEach(0..<7,id:\.self){ i in
                        let days = row["weekdays"]?.array ?? []
                        Toggle(["월","화","수","목","금","토","일"][i],isOn:Binding(get:{days.contains(.whole(i))},set:{ on in
                            let rest = days.filter{$0 != .whole(i)}
                            row["weekdays"] = .list(on ? rest + [.whole(i)] : rest)
                        }))
                    }
                } else if kind=="goal" {
                    DatePicker("시작",selection:date("start"),displayedComponents:.date)
                    DatePicker("마감",selection:date("end"),displayedComponents:.date)
                    Picker("단위",selection:string("metric")) {
                        Text("집중 시간 (분)").tag("focus"); Text("10분 이상 공부한 날").tag("studyDays")
                        Text("복습 (분)").tag("review"); Text("독서량 (쪽)").tag("pages"); Text("완독 (권)").tag("books")
                        Text("직접 입력").tag("count")
                        Text("단계").tag("steps")
                    }
                    Toggle("대표 목표",isOn:flag("pinned"))
                    if row.field("metric")=="steps"{ PlanSteps(row:$row) } else {
                    HStack { Text("목표"); TextField("1",value:number("target",1),format:.number).keyboardType(.numberPad).multilineTextAlignment(.trailing) }
                    }
                    if row.field("metric")=="count" { TextField("단위",text:string("unit",12));Stepper("달성 \(row.number("count"))",value:number("count"),in:0...100000) }
                }
            }
        }
    }
    private func submit() {
        func validClock(_ key:String) -> Bool {
            let text = row.field(key)
            return text.isEmpty || text.range(of:"^([01][0-9]|2[0-3]):[0-5][0-9]$",options:.regularExpression) != nil
        }
        if kind != "day" && row.field(kind=="memo" ? "text":"title").trimmed.isEmpty { message="제목 또는 내용을 입력하세요."; return }
        if kind=="day" {
            if outside.trimmed.isEmpty{row["temperature"] = .null}
            else if let t=Double(outside.trimmed.replacingOccurrences(of:",",with:".")),(-100...70).contains(t), (t*10).rounded()/10==t {row["temperature"] = .real(t)}
            else {message="기온은 -100~70°C, 소수 첫째 자리까지 입력하세요.";return}
        }
        if !["at","bed","wake","night"].allSatisfy(validClock) || (!row.field("bed").isEmpty && row.field("bed")==row.field("wake")) {message="시각을 확인하세요. 예시 09:00"; return}
        if kind=="habit" && (row["weekdays"]?.array.isEmpty ?? true) {message="요일을 선택하세요.";return}
        if kind=="block" {
            let clock = row.field("at").split(separator:":").compactMap{Int($0)}
            if clock.count==2 && clock[0]*60+clock[1]+number("duration",30).wrappedValue > 1440 {message="자정 전까지 계획을 나눠주세요.";return}
            row["duration"] = .whole(number("duration",30).wrappedValue)
        }
        if kind=="goal" {
            if row.field("end") < row.field("start") || number("target",1).wrappedValue < 1 {message="기간과 목표를 확인하세요.";return}
            var target=number("target",1).wrappedValue
            if row.field("metric")=="steps"{
                let steps=row["steps"]?.array ?? []
                guard !steps.isEmpty,steps.allSatisfy({!$0["text"].string.trimmed.isEmpty}) else{message="단계를 입력하세요.";return}
                target=steps.count
            }
            if row.field("metric")=="studyDays",let start=AuroraCodec.date(row.field("start")),let end=AuroraCodec.date(row.field("end")),
              target>(StudyZone.calendar.dateComponents([.day],from:start,to:end).day ?? 0)+1 {message="설정 기간보다 목표 일수가 많습니다.";return}
            guard target<=1_000_000 else{message="목표는 100만까지 입력할 수 있습니다.";return}
            row["target"] = .whole(target)
        }
        if kind=="book" {
            if row.field("state")=="finished" && row.number("total")>0 { row["page"] = row["total"] }
            if row.number("total")>1000000 || row.number("page")>1000000 || row.number("page")<0 || row.number("total")<0 || (row.number("total")>0 && row.number("page")>row.number("total")) || (row.field("state")=="later" && row.number("page")>0) {message="쪽수를 확인하세요.";return}
        }
        if library.revise({ $0.plan(kind,row) }) { dismiss() } else { message="저장하지 못했습니다." }
    }
    var body:some View {
        NavigationStack {
            Form {
                fields
                if !message.isEmpty {Text(message).foregroundStyle(.red)}
                if library.desk.items(kind).contains(where:{$0.field("id")==row.field("id")}) {
                    Button("기록 삭제",role:.destructive) { deletion = true }
                }
            }.navigationTitle("플래너 기록").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("취소"){dismiss()} }
                ToolbarItem(placement:.confirmationAction) { Button("저장",action:submit) }
            }
            .onAppear {
                if kind=="day" {outside=row.field("temperature")}
                if kind=="habit" && row["weekdays"]==nil {row["weekdays"] = .list((0..<7).map{.whole($0)})}
                if kind=="book" && row["state"]==nil {row["state"] = .text("reading")}
                if kind=="goal" && row["metric"]==nil {row["metric"] = .text("focus")}
            }
            .confirmationDialog(kind=="book" ? "책과 저장한 구절을 모두 삭제할까요?":"기록을 삭제할까요?",isPresented:$deletion,titleVisibility:.visible) {
                Button("삭제",role:.destructive){ if library.revise({$0.plan(kind,row,delete:true)}) {dismiss()} }
            }
        }
    }
}


private struct DailyReadings: View {
    @Binding var row:DeskRow
    @State private var kind = "pressure"
    @State private var first = ""
    @State private var second = ""
    @State private var unit = "mg/dL"
    @State private var pulse=""
    @State private var context=""
    @State private var instant = Date()
    @State private var note = ""
    private var field:String {kind=="dose" ? "doses":"readings"}
    private var items:[DeskValue] {row[field]?.array ?? []}
    private func label(_ v:DeskValue) -> String {
        let r = v.object
        if field=="doses" {return r.field("name") + (r.field("state")=="taken" ? " 복용":" 건너뜀")}
        if r.field("kind")=="pressure" {return "\(r.field("systolic")) / \(r.field("diastolic")) mmHg"+(r.field("pulse").isEmpty ? "":"  "+r.field("pulse")+" bpm")}
        return "\(r.field("value")) \(r.field("unit"))"
    }
    private var draft:DeskValue? {
        guard items.count < 256 else {return nil}
        var r:DeskRow = ["at":.text(deskClock(instant)),"note":.text(String(note.prefix(160)))]
        if kind=="pressure" {
            guard let a=Int(first),let b=Int(second),(1...999).contains(a),(1...999).contains(b) else {return nil}
            if !pulse.isEmpty {guard let p=Int(pulse),(1...999).contains(p) else{return nil};r["pulse"] = .whole(p)}
            r["kind"] = .text(kind); r["systolic"] = .whole(a); r["diastolic"] = .whole(b)
        } else if kind=="glucose" {
            guard let a=Double(first.replacingOccurrences(of:",",with:".")),a>=0.01,a<=9999.99,(a*100).rounded()/100==a else {return nil}
            r["kind"] = .text(kind);r["context"] = .text(context);r["unit"] = .text(unit);r["value"] = .real((a*100).rounded()/100)
        } else {
            guard !first.trimmed.isEmpty,first.count<=80 else {return nil}
            r["name"] = .text(first.trimmed);r["state"] = .text("taken")
        }
        return .map(r)
    }
    var body:some View {
        Section("건강 기록") {
            ForEach(items.indices,id:\.self){ i in
                let item = items[i]
                HStack {
                    Text(item["at"].string).font(.caption.monospacedDigit())
                    VStack(alignment:.leading) {
                        Text(label(item))
                        if !item["note"].string.isEmpty { Text(item["note"].string).font(.caption).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Button(role:.destructive) {
                        var copy=items
                        if copy.indices.contains(i) {copy.remove(at:i);row[field] = .list(copy)}
                    } label:{Image(systemName:"minus.circle")}.buttonStyle(.borderless).accessibilityLabel("기록 삭제")
                }
            }
            Picker("항목",selection:$kind) {
                Text("혈압").tag("pressure");Text("혈당").tag("glucose");Text("복약").tag("dose")
            }.pickerStyle(.segmented).onChange(of:kind) {_,_ in first="";second="";note="";pulse="";context=""}
            DatePicker("시각",selection:$instant,displayedComponents:.hourAndMinute)
            if kind=="pressure" {
                TextField("수축기 혈압",text:$first).keyboardType(.numberPad)
                TextField("이완기 혈압",text:$second).keyboardType(.numberPad)
                TextField("맥박 (선택)",text:$pulse).keyboardType(.numberPad)
            } else if kind=="glucose" {
                TextField("혈당",text:$first).keyboardType(.decimalPad)
                Picker("측정 시점",selection:$context){
                    Text("미지정").tag("");Text("공복").tag("fasting");Text("식전").tag("before");Text("식후").tag("after");Text("취침 전").tag("bedtime")
                }
                Picker("단위",selection:$unit){ Text("mg/dL").tag("mg/dL");Text("mmol/L").tag("mmol/L") }
            } else {TextField("복용한 약",text:$first)}
            TextField("메모",text:$note)
            Button("기록 추가") {
                if let draft { row[field] = .list(items+[draft]);first="";second="";note="";pulse="";context="" }
            }.disabled(draft == nil)
        }
    }
}
