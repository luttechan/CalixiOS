import SwiftUI
import AVFoundation

struct ExamRow:Identifiable {
    let paper:ExamPaper
    let row:DeskRow
    let assessment:ExamMark
    var id:String{row.field("id")}
    init?(_ value:DeskRow){
        guard let template=StudyDeskData.paper(value) else{return nil}
        paper=template;row=value;assessment=StudyDeskData.marks(value,template)
    }
}
struct ExamGrade:View {
    let library:CalixLibrary
    let item:ExamRow
    @State private var grade:ExamMark
    @State private var problem=""
    @Environment(\.dismiss) private var dismiss
    init(library:CalixLibrary,item:ExamRow){
        self.library=library;self.item=item
        _grade=State(initialValue:item.assessment)
    }
    private var p:ExamPaper{item.paper}
    private var result:ExamVerdict {ExamVerdict(p,grade)}
    var body:some View {
        Form {
            Section {
                VStack(alignment:.leading,spacing:12) {
                    Text(p.title).font(.headline)
                    HStack {
                        if p.rule=="rating"{Text(grade.rating.isEmpty ? "등급 선택":grade.rating).font(.title2.bold())}
                        else if let total=result.score {
                            Text(total.examText).font(.system(size:42,weight:.semibold,design:.rounded)).monospacedDigit()
                            Text("/ "+result.maximum.examText).foregroundStyle(.secondary)
                        }else{Text(p.rule=="separate" ? "영역별 채점":"가채점").font(.title.bold())}
                        Spacer()
                        if let yes=result.passed {Text(yes ? "기준 충족":"기준 미달").foregroundStyle(yes ? Color.mint:Color.orange)}
                        if !result.level.isEmpty {Text(result.level+"급").bold().foregroundStyle(.mint)}
                    }
                    if !result.groups.isEmpty {Text("파트 1  "+result.groups[0].examText+"    파트 2  "+result.groups[1].examText)}
                    if !result.note.isEmpty {Text(result.note).foregroundStyle(.orange).font(.subheadline)}
                }.padding(.vertical,8)
                if p.rule=="rating" {
                    Picker("등급",selection:$grade.rating){
                        Text("미입력").tag("")
                        ForEach(ExamVerdict.ratings,id:\.self){Text($0).tag($0)}
                    }
                } else if p.rule != "separate" && !result.marks.allSatisfy({$0.value != nil}) {
                    numeric("직접 입력 총점",$grade.overall)
                }
            }
            ForEach(p.fields.indices,id:\.self){i in
                if grade.marks.indices.contains(i) {answer(i)}
            }
            Section("시험 후기") {
                HStack {
                    ForEach(1...5,id:\.self){v in
                        Button{grade.stars=grade.stars==v ? 0:v}label:{
                            Image(systemName:v<=grade.stars ? "star.fill":"star").font(.title2).foregroundStyle(.yellow)
                                .frame(maxWidth:.infinity,minHeight:42)
                        }.buttonStyle(.plain).accessibilityLabel("만족도 \(v)점")
                    }
                }
                TextField("메모",text:$grade.note,axis:.vertical).lineLimit(3...9)
                if !problem.isEmpty {Text(problem).foregroundStyle(.orange)}
            }
        }.navigationTitle("가채점").navigationBarTitleDisplayMode(.inline)
            .interactiveDismissDisabled(grade != item.assessment)
            .toolbar {
                ToolbarItem(placement:.cancellationAction){Button("닫기"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("저장"){save()}.disabled(!result.note.isEmpty || grade.note.unicodeScalars.count>2500)}
            }
    }
    private func numeric(_ title:String,_ binding:Binding<Double?>)->some View {
        LabeledContent(title){
            TextField("미입력",value:binding,format:.number.grouping(.never)).keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing).frame(minWidth:73,maxWidth:138)
        }
    }
    private func answer(_ i:Int)->some View {
        let field=p.fields[i],score=result.marks[i]
        let form=$grade.marks[i]
        return Section {
            if field.count>0 {
                if grade.marks[i].answers.trimmed.isEmpty && grade.marks[i].key.trimmed.isEmpty {
                    LabeledContent("정답 수"){
                        TextField("미입력",value:form.hits,format:.number).keyboardType(.numberPad)
                            .multilineTextAlignment(.trailing).frame(width:92)
                        Text("/ \(field.count)")
                    }
                }else if let hits=score.hits {LabeledContent("정답 수",value:"\(hits) / \(field.count)")}
                DisclosureGroup("답안 대조"){
                    TextField("정답",text:form.key,axis:.vertical).lineLimit(2...6)
                    TextField("내 답",text:form.answers,axis:.vertical).lineLimit(2...6)
                    if field.method=="points"{TextField("문항별 배점",text:form.weights,axis:.vertical).lineLimit(2...6)}
                    Text("두 자리 이상은 공백으로 구분").font(.caption).foregroundStyle(.secondary)
                }.font(.subheadline).autocorrectionDisabled()
                if !score.wrong.isEmpty {
                    Text("오답  "+score.wrong.map(String.init).joined(separator:", ")).foregroundStyle(.orange).textSelection(.enabled)
                }
            }
            if score.derived,let n=score.value {LabeledContent("환산 점수",value:n.examText)}
            else if p.rule != "rating" {numeric(field.method=="scale" ? "기관 환산 점수":"점수",form.value)}
            if score.under {Label("과락",systemImage:"exclamationmark.circle").foregroundStyle(.orange)}
        }header:{
            HStack{Text(field.name);Spacer();Text(field.full.examText+"점 만점")}
        }
    }
    private func save(){
        guard result.note.isEmpty else{return}
        var updated=grade
        updated.overall=result.score
        for i in grade.marks.indices {
            updated.marks[i].value=result.marks[i].derived ? nil:grade.marks[i].value
            if !grade.marks[i].answers.isEmpty{updated.marks[i].hits=nil}
            updated.marks[i].answers=grade.marks[i].answers.replacingOccurrences(of:"\t",with:" ")
            updated.marks[i].key=grade.marks[i].key.replacingOccurrences(of:"\t",with:" ")
            updated.marks[i].weights=grade.marks[i].weights.replacingOccurrences(of:"\t",with:" ")
        }
        guard let value=DeskValue.encoded(updated),let template=DeskValue.encoded(p.compact) else{return}
        var copy=item.row
        copy["assessment"]=value;copy["paper"]=template
        if library.revise({$0.save("exam",copy)}) {dismiss()} else{problem="성적을 저장하지 못했습니다."}
    }
}

struct ExamClock:View {
    let run:ExamRun
    let library:CalixLibrary
    let close:()->Void
    let done:(ExamRun)->Void
    @Environment(\.scenePhase) private var scene
    @State private var stopping=false
    @State private var skipping=false
    @State private var didDisable=false
    @State private var audio:AVAudioPlayer?
    @State private var theme=0
    private var active:ExamRun {library.desk.sitting ?? run}
    private let palettes:[[Color]]=[[.black,Color(red:0.04,green:0.11,blue:0.14)],[.indigo.opacity(0.4),.black],[Color(red:0.08,green:0.20,blue:0.17),.black],[.black,.black]]
    var body:some View{
        TimelineView(.periodic(from:.now,by:1)){context in
            let now=context.date
            let period=active.period(now)
            let remaining=max(0,(period?.end ?? active.paper.total)-active.elapsed(now))
            VStack(spacing:12){
                HStack {
                    Button(action:close){Image(systemName:"chevron.down").frame(width:44,height:44)}.accessibilityLabel("작게 보기")
                    Spacer()
                    Text(active.paper.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                    Spacer()
                    Button{theme=(theme+1)%palettes.count}label:{Image(systemName:"paintpalette").frame(width:44,height:44)}.accessibilityLabel("배경 변경")
                    Button{change{$0.muted.toggle()}}label:{Image(systemName:active.muted ? "speaker.slash":"speaker.wave.2").frame(width:44,height:44)}
                        .accessibilityLabel(active.muted ? "알림음 켜기":"알림음 끄기")
                }.foregroundStyle(.white)
                Spacer(minLength:0)
                VStack(spacing:10){
                    if active.running==nil{Text("일시정지").foregroundStyle(.orange)}
                    HStack {
                        if let period,period.work {Text("\(period.index+1)교시").foregroundStyle(.mint)}
                        Text(period?.title ?? "시험 종료")
                    }.font(.title3.weight(.medium))
                    Text(ExamDesk.clock(remaining))
                        .font(.system(size:182,weight:.semibold,design:.rounded)).monospacedDigit().lineLimit(1)
                        .minimumScaleFactor(0.12).allowsTightening(true).foregroundStyle(remaining<=60 && remaining>0 ? Color.orange:Color.white)
                        .contentTransition(.numericText(countsDown:true))
                    if let period{
                        ProgressView(value:Double(remaining),total:Double(max(1,period.end-period.begin))).tint(period.work ? .mint:.cyan)
                    }
                    Text("실제 응시  "+ExamDesk.clock(active.worked(now))).monospacedDigit().foregroundStyle(.secondary)
                }
                Spacer(minLength:0)
                HStack {
                    if let period {
                        Button{change{$0.toggle(.now)}}label:{
                            Image(systemName:active.running==nil ? "play.fill":"pause.fill").frame(width:48,height:52)
                        }.accessibilityLabel(active.running==nil ? "계속":"일시정지")
                        if period.end<active.paper.total {
                            Button("다음 구간"){skipping=true}.frame(minHeight:50)
                        }
                        Spacer()
                    }
                    Button(period==nil ? "기록 저장":"종료"){if period==nil {done(active)}else{stopping=true}}
                        .buttonStyle(.borderedProminent).controlSize(.large).tint(.mint).foregroundStyle(.black)
                }
            }.padding(.horizontal,22).padding(.vertical,10)
                .frame(maxWidth:.infinity,maxHeight:.infinity)
                .background(LinearGradient(colors:palettes[theme],startPoint:.topLeading,endPoint:.bottomTrailing).ignoresSafeArea())
                .onChange(of:period?.id){old,id in
                    guard scene == .active else{return}
                    if !active.muted,let previous=active.paper.periods.first(where:{$0.id==old}),!previous.silent {play(start:period?.work==true)}
                    if id==nil{UIApplication.shared.isIdleTimerDisabled=didDisable}
                }
        }.preferredColorScheme(.dark).interactiveDismissDisabled()
            .onAppear{didDisable=UIApplication.shared.isIdleTimerDisabled;UIApplication.shared.isIdleTimerDisabled=true
                if !active.muted,active.elapsed(.now)<3,active.period(.now)?.work==true {play(start:true)}
            }
            .onDisappear{UIApplication.shared.isIdleTimerDisabled=didDisable;audio?.stop()}
            .onChange(of:scene){_,next in UIApplication.shared.isIdleTimerDisabled=next == .active && active.period(.now) != nil ? true:didDisable}
            .confirmationDialog("시험을 종료할까요?",isPresented:$stopping,titleVisibility:.visible){
                Button("응시 기록 저장"){done(active)}
                Button("계속",role:.cancel){}
            }
            .confirmationDialog("남은 시간을 건너뛸까요?",isPresented:$skipping,titleVisibility:.visible){
                Button("다음 구간"){change{$0.next(.now)}}
                Button("취소",role:.cancel){}
            }
    }
    private func change(_ action:(inout ExamRun)->Void) {
        var updated=active
        action(&updated)
        if updated.muted {audio?.stop()}
        library.revise{desk in if desk.examStart==updated.started {desk.setExam(updated)}}
    }
    private func play(start:Bool){
        guard let url=Bundle.main.url(forResource:start ? "notify_1":"notify_2",withExtension:"mp3",subdirectory:"Academics") else{return}
        audio=try? AVAudioPlayer(contentsOf:url);audio?.volume=0.46;audio?.play()
    }
}
