import SwiftUI

struct CalixStudy:View {
    let library:CalixLibrary
    @Environment(\.vesperTheme) private var theme
    @Environment(\.locale) private var locale
    @State private var setup:FocusLabel
    @State private var alternateTitle = ""
    @FocusState private var typingTitle: Bool
    private var studyMode: Binding<String> {
        Binding(get: { setup.mode }, set: { next in
            var draft = setup
            draft.chooseMode(next, alternateTitle: &alternateTitle)
            setup = draft
        })
    }
    @State private var expand=false
    @State private var detail=false
    @State private var setting=false
    @State private var editRest=10
    init(library:CalixLibrary){
        self.library=library
        _setup=State(initialValue:library.desk.focusConfig)
    }
    private var week:[CalixFocusRecord]{
        let now=Date.now
        let start=StudyZone.calendar.date(byAdding:.day,value:-6,to:StudyZone.calendar.startOfDay(for:now)) ?? now
        return library.data.focusHistory.filter{$0.started>=start && $0.started<=now}.sorted{$0.started>$1.started}
    }
    private var choices:[String]{
        guard !library.data.preferences.lockTimetable else{return []}
        let items=library.data.visibleLessons.filter{$0.term==library.data.preferences.mainTerm}
        return Array(Set(items.map(\.title)+library.desk.items("block").map{$0.field("subject")}).subtracting([""])).sorted()
    }
    private var todo:[String]{
        let events=library.data.events.filter{$0.kind == .assignment && !$0.done}.sorted{($0.due ?? .distantFuture)<($1.due ?? .distantFuture)}
        let tasks=library.data.tasks.filter{!$0.done}
        var seen=Set<String>()
        return (events.map(\.title)+tasks.map(\.title)).filter{!$0.isEmpty && seen.insert($0).inserted}
    }
    @ViewBuilder private var settings:some View{
        Picker("학습 유형",selection:studyMode){
            Text("뽀모도로").tag("timer");Text("개인 학습").tag("open");Text("과제").tag("task")
        }.pickerStyle(.segmented)
        if setup.mode=="timer"{
            Stepper("집중 \(setup.minutes)분",value:$setup.minutes,in:1...180)
            HStack{
                ForEach([15,25,45,60],id:\.self){n in
                    Button("\(n)분"){setup.minutes=n}.buttonStyle(.bordered)
                        .tint(setup.minutes==n ? theme.accent:Color.secondary)
                }
            }
        }
        let assignment=setup.mode=="task"
        let names = assignment ? todo : choices
        let hint = LocalizedStringKey(assignment ? "과제명" : "과목명 (선택)")
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        HStack(spacing: 8) {
            TextField(hint, text: Binding(get: { setup.title }, set: { setup.title = String($0.prefix(160)) }),
                      prompt: Text(hint).foregroundColor(Color.primary.opacity(0.70)))
                .focused($typingTitle)
                .textFieldStyle(.plain)
                .submitLabel(.done)
                .font(.body)
                .padding(.horizontal, 14)
                .frame(minHeight: 46)
                .background(Color.primary.opacity(0.075), in: shape)
                .overlay { shape.strokeBorder(typingTitle ? theme.accent : Color.secondary.opacity(0.28), lineWidth: 1).allowsHitTesting(false) }
                .contentShape(shape)
                .onTapGesture { typingTitle = true }
            if !names.isEmpty {
                Menu {
                    ForEach(names, id: \.self) { title in
                        Button {
                            setup.title = String(title.prefix(160))
                            typingTitle = false
                        } label: {
                            if title == setup.title { Label(title, systemImage: "checkmark") }
                            else { Text(verbatim: title) }
                        }
                    }
                } label: {
                    Image(systemName: assignment ? "list.bullet.clipboard" : "books.vertical")
                        .font(.body.weight(.medium)).foregroundStyle(theme.accent)
                        .frame(width: 46, height: 46)
                        .background(theme.accent.opacity(0.14), in: shape)
                        .contentShape(shape)
                }
                .accessibilityLabel(LocalizedStringKey(assignment ? "과제 선택" : "과목 선택"))
            }
        }
        Toggle("복습",isOn:$setup.review)
        Button{library.startFocus(seconds:setup.mode=="timer" ? setup.minutes*60:nil,task:setup)}label:{
            Label("집중 시작",systemImage:"play.fill").frame(maxWidth:.infinity)
        }.buttonStyle(VesperPrimaryAction()).disabled(assignment && setup.title.trimmed.isEmpty)
    }
    private var face:some View{
        VStack(spacing:18) {
            if let current=library.data.focus {
                SessionDisplay(library:library,focus:current,large:false)
                Button{expand=true}label:{Label("전체 화면",systemImage:"arrow.up.left.and.arrow.down.right")}.buttonStyle(.borderless)
            }else if library.desk.examStart != nil{
                NavigationLink{ExamDesk(library:library)}label:{
                    DeskBanner(symbol:"timer",title:"모의고사 진행 중",detail:library.desk.examTitle)
                }
            }else{
                Text(CalixFocus.label(setup.mode=="timer" ? setup.minutes*60:0))
                    .font(.system(size:62,weight:.semibold,design:.rounded)).monospacedDigit().minimumScaleFactor(0.58).lineLimit(1)
                settings
            }
        }.padding(20).frame(maxWidth:.infinity).vesperSurface(featured:true)
    }
    private var recent:some View{
        let list=week
        let rest=library.desk.restTotals[deskDate(.now)] ?? 0
        return VesperSection(title:"최근 7일"){
            VStack(spacing:0){
                LabeledContent("집중 합계",value:deskTime(list.reduce(0){$0+$1.seconds})).padding(16)
                if rest>0{
                    Divider().padding(.horizontal,16)
                    LabeledContent("오늘 휴식",value:CalixFocus.label(rest)).padding(16)
                }
                ForEach(detail ? list:Array(list.prefix(5))){r in
                    Divider().padding(.horizontal,16)
                    HStack{
                        VStack(alignment:.leading,spacing:5){
                            if let title=r.activity,!title.isEmpty {
                                HStack{
                                    if title.lowercased().hasPrefix("anki"){Image(systemName:"rectangle.stack.badge.play.fill").foregroundStyle(.blue)}
                                    Text(title).lineLimit(2).font(.subheadline.weight(.semibold))
                                }
                            }
                            HStack{
                                Text(deskDate(r.started)).font(.caption.monospacedDigit())
                                if r.review==true {Text("복습").font(.caption.bold()).foregroundStyle(.mint)}
                            }.foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(CalixFocus.label(r.seconds)).monospacedDigit().lineLimit(1)
                    }.padding(15)
                }
                if list.count>5 {
                    Button(LocalizedStringKey(detail ? "접기":"모두 보기")){detail.toggle()}.padding(12)
                }
            }.vesperSurface()
        }
    }
    var body:some View {
        VesperPage {
            face
            SoundShortcut(library:library)
            recent
        }.navigationTitle("집중 타이머")
        .toolbar{
            ToolbarItem(placement:.primaryAction){
                Button{editRest=setup.interval;setting=true}label:{Label("휴식 알림",systemImage:"bell.badge")}
            }
        }
        .sheet(isPresented:$setting){
            NavigationStack{
                Form{
                    Stepper(editRest==0 ? "휴식 알림 꺼짐":"휴식 \(editRest)분 후 알림",value:$editRest,in:0...180)
                    Picker("자주 쓰는 시간",selection:$editRest){
                        ForEach(Array(Set([0,5,10,15,20,30,editRest])).sorted(),id:\.self){n in Text(n==0 ? "끄기":"\(n)분").tag(n)}
                    }
                }.navigationTitle("휴식 알림").navigationBarTitleDisplayMode(.inline)
                .toolbar{
                    ToolbarItem(placement:.cancellationAction){Button("취소"){setting=false}}
                    ToolbarItem(placement:.confirmationAction){Button("저장"){
                        var options=setup;options.interval=editRest
                        if library.update({data in
                            var desk=data.studyDesk ?? StudyDeskData()
                            desk.focusChoices=options;data.studyDesk=desk
                            if data.focus != nil{data.focus?.task=optionsForActive(options)}
                        }){setup.interval=editRest;library.focusReminder();setting=false}
                    }}
                }
            }.presentationDetents([.medium])
        }
        .fullScreenCover(isPresented:$expand){
            ZStack{
                Color.black.ignoresSafeArea()
                if let focus=library.data.focus{
                    VStack{
                        HStack{Spacer();Button{expand=false}label:{Image(systemName:"xmark").frame(width:50,height:50)}.accessibilityLabel("닫기")}
                        Spacer()
                        SessionDisplay(library:library,focus:focus,large:true).padding(.horizontal,18)
                        Spacer()
                    }
                }
            }.preferredColorScheme(.dark).onChange(of:library.data.focus?.id,initial:true){_,id in if id==nil{expand=false}}
        }
    }
    private func optionsForActive(_ options:FocusLabel)->FocusLabel{
        var active=library.data.focus?.task ?? options
        active.interval=editRest
        return active
    }
}

struct SessionDisplay:View{
    let library:CalixLibrary
    let focus:CalixFocus
    let large:Bool
    @State private var confirm=false
    private var resting:Bool{focus.status == .rest}
    private var going:Bool{focus.status == .active}
    private var title:String{
        if resting{return "잠시 휴식"}
        if !going{return "일시정지"}
        if focus.task?.mode=="task"{return "과제"}
        return focus.seconds != nil ? "뽀모도로":"개인 학습"
    }
    private var controls:some View{
        ViewThatFits(in:.horizontal){
            HStack(spacing:8){actions}
            VStack(spacing:10){actions}
        }
    }
    @ViewBuilder private var actions:some View{
        Button{library.setFocusStatus(going ? .paused:.active)}label:{
            Label(going ? "일시정지":"계속",systemImage:going ? "pause.fill":"play.fill").font(.subheadline.bold()).frame(minHeight:34)
        }.buttonStyle(.borderedProminent).tint(.mint).foregroundStyle(.black)
        if !resting{
            Button{library.setFocusStatus(.rest)}label:{
                Label("잠시 휴식",systemImage:"moon.fill").font(.subheadline).frame(minHeight:34)
            }.buttonStyle(.bordered)
        }
        Button{confirm=true}label:{Image(systemName:"stop.fill").frame(width:24,height:34)}.buttonStyle(.bordered).accessibilityLabel("집중 종료")
    }
    var body:some View{
        TimelineView(.periodic(from:.now,by:1)){tick in
            let t=tick.date
            let work=focus.elapsed(t)
            let rest=focus.elapsed(t,rest:true)
            VStack(spacing:large ? 20:14){
                if let label=focus.task?.activity,!label.isEmpty{Text(label).font(.headline).lineLimit(2)}
                Label(title,systemImage:resting ? "moon.fill":going ? "hourglass":"pause.fill")
                    .foregroundStyle(going ? Color.mint:Color.secondary)
                Text(resting ? CalixFocus.label(rest):focus.clockLabel(t))
                    .font(.system(size:large ? 120:65,weight:.semibold,design:.rounded))
                    .lineLimit(1).monospacedDigit().minimumScaleFactor(0.30)
                if let total=focus.seconds,total>0{
                    ProgressView(value:min(1,Double(work)/Double(total))).tint(.mint)
                }
                if rest>0 || resting{
                    Text(resting ? "집중 "+CalixFocus.label(work):"휴식 "+CalixFocus.label(rest))
                        .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                controls
            }.onChange(of:t,initial:true){_,now in library.finishFocusIfNeeded(now)}
        }
        .confirmationDialog("집중을 끝낼까요?",isPresented:$confirm,titleVisibility:.visible){
            Button("저장하고 종료"){library.stopFocus()}
            Button("취소",role:.cancel){}
        }
    }
}
