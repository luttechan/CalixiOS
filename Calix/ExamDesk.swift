import SwiftUI
import AudioToolbox

struct ExamDesk:View {
    let library:CalixLibrary
    @Environment(\.vesperTheme) private var theme
    @State private var tab=0
    @State private var query=""
    @State private var category=""
    @State private var setup:ExamPaper?
    @State private var saved=""
    @State private var full=false
    @State private var grading:ExamRow?
    @State private var preview:ExamRun?
    @State private var reviewKey=""
    private var desk:StudyDeskData {library.desk}
    private var exam:ExamRun? {preview ?? desk.sitting}
    private var book:ExamCatalog{.shared}
    private var papers:[ExamPaper] {
        book.papers.filter{p in
            (category.isEmpty || p.category==category) && (query.trimmed.isEmpty || (p.title+" "+(p.keywords ?? "")).localizedCaseInsensitiveContains(query.trimmed))
        }
    }
    var body:some View {
        List {
            if let exam {
                Section {
                    Button{full=true}label:{
                        TimelineView(.periodic(from:.now,by:1)){context in
                            let name=exam.period(context.date)?.title ?? "응시 완료"
                            DeskBanner(symbol:"clock",title:exam.paper.title,detail:name+"  "+Self.clock(exam.paper.total-exam.elapsed(context.date)))
                        }
                    }.buttonStyle(.plain).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
                }
            }
            Section {
                Picker("시험",selection:$tab) {
                    Text("시험 찾기").tag(0);Text("내 양식").tag(1);Text("응시 기록").tag(2)
                }.pickerStyle(.segmented).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            }
            if tab==0 {catalogue}
            else if tab==1 {plans}
            else {records}
        }.studySurface().navigationTitle("실전 모의고사")
        .toolbar{ToolbarItem(placement:.primaryAction){
            Button{saved="";setup=ExamPaper.simple()}label:{Image(systemName:"plus")}.accessibilityLabel("시험 만들기")
        }}
        .sheet(item:$setup){paper in
            NavigationStack{ExamSetup(library:library,paper:paper,id:saved){run in
                if let run {
                    guard library.data.focus==nil,library.desk.examStart==nil else{return false}
                    guard library.revise({$0.setExam(run)}) else{return false}
                    setup=nil
                    full=true
                }else{setup=nil;tab=1}
                return true
            }}
        }
        .sheet(item:$grading){item in NavigationStack{ExamGrade(library:library,item:item)}}
        .fullScreenCover(isPresented:$full,onDismiss:{
            if let result=desk.practiceRecords.first(where:{$0.field("id")==reviewKey}){grading=ExamRow(result)}
            reviewKey=""
        }){
            if let run=exam {
                ExamClock(run:run,library:library,close:{full=false}){result in
                    guard let live=library.desk.sitting,live.started==result.started else{preview=nil;full=false;return}
                    var key:String?
                    if library.update({data in
                        guard var desk=data.studyDesk,desk.examStart==live.started else{return}
                        key=desk.closeExam(live,.now,history:&data.focusHistory)
                        data.studyDesk=desk
                    }){reviewKey=key ?? "";tab=2;full=false}
                }
            }
        }
        #if DEBUG
        .task{
            try? await Task.sleep(for:.milliseconds(350))
            if let paper=book.papers.first(where:{$0.code=="csat-2027"}){
                switch CalixScreenshot.page {
                case "paper-setup": setup=paper
                case "sitting":preview=ExamRun(paper,start:Date().addingTimeInterval(Double(-60*paper.intro-1420)),muted:true);full=true
                case "omr":
                    let test=ExamPaper(title:"실전 영어",stages:[ExamStage(name:"독해",minutes:70)],fields:[ExamField(name:"독해",count:10,full:100,method:"equal")])
                    grading=ExamRow(["id":.text("test"),"paper":.encoded(test) ?? .null,"assessment":.encoded(ExamMark(stars:4,marks:[ExamAnswer(answers:"12345 31432",key:"12345 41434")])) ?? .null])
                default:break
                }
            }
        }
        #endif
    }
    static func clock(_ raw:Int)->String {
        let n=max(0,raw)
        return String(format:"%02d:%02d:%02d",n/3600,n%3600/60,n%60)
    }
    @ViewBuilder private var catalogue:some View {
        Section {
            HStack {
                Image(systemName:"magnifyingglass").foregroundStyle(.secondary)
                TextField("시험명 검색",text:$query).autocorrectionDisabled()
                if !query.isEmpty{Button{query=""}label:{Image(systemName:"xmark.circle.fill")}.buttonStyle(.plain).accessibilityLabel("검색어 지우기")}
            }
            ScrollView(.horizontal,showsIndicators:false) {
                HStack{
                    ForEach(["","entrance","english","asia","europe","it","commerce","national"],id:\.self){id in
                        Button{category=id}label:{
                            Text(book.categories[id] ?? "전체").font(.subheadline.weight(.medium))
                                .foregroundStyle(category==id ? Color.black:Color.primary)
                                .padding(.horizontal,14).frame(minHeight:40)
                                .background(category==id ? Color.mint:Color.primary.opacity(0.07),in:Capsule())
                        }.buttonStyle(.plain).accessibilityAddTraits(category==id ? .isSelected:[])
                    }
                }
            }.listRowBackground(Color.clear).listRowInsets(EdgeInsets(top:12,leading:0,bottom:0,trailing:0))
        }
        if papers.isEmpty {ContentUnavailableView.search(text:query)}
        else {Section("시험 양식 \(papers.count)개"){ForEach(papers){paper in row(paper)}}}
    }
    @ViewBuilder private var plans:some View {
        let rows=desk.practicePlans
        Section {
            Button{saved="";setup=ExamPaper.simple()}label:{Label("시험 만들기",systemImage:"doc.badge.plus")}
            ForEach(rows,id:\.self){item in
                if let p=StudyDeskData.paper(item) {
                    row(p,key:item.field("id")).swipeActions{
                        Button(role:.destructive){library.revise{$0.save("examPlan",item,delete:true)}}label:{Label("삭제",systemImage:"trash")}
                    }
                }
            }
        }
    }
    @ViewBuilder private var records:some View {
        let rows=desk.practiceRecords
        if rows.isEmpty {ContentUnavailableView("응시 기록 없음",systemImage:"clock.arrow.circlepath")}
        else {
            Section {
                ForEach(rows,id:\.self){item in
                    if let row=ExamRow(item){
                        Button{grading=row}label:{
                            VStack(alignment:.leading,spacing:8){
                                Text(row.paper.title).font(.headline)
                                HStack{
                                    Text(Date(timeIntervalSince1970:Double(item.number("stamp"))/1000).formatted(date:.abbreviated,time:.shortened))
                                    Spacer()
                                    if let score=row.assessment.overall {Text(score.examText+"점").bold()}
                                    Text(deskTime(item.number("spent")/1000))
                                }.foregroundStyle(.secondary).font(.caption)
                            }.padding(.vertical,5)
                        }.buttonStyle(.plain)
                    }
                }
            }
        }
    }
    private func row(_ paper:ExamPaper,key:String="")->some View {
        Button {saved=key;setup=paper} label:{
            HStack(spacing:12) {
                let icon=["entrance":"graduationcap","english":"character.bubble","asia":"globe.asia.australia","europe":"globe.europe.africa","it":"desktopcomputer","commerce":"building.columns","national":"checkmark.seal"]
                Image(systemName:icon[paper.category ?? ""] ?? "doc.text").font(.title3).foregroundStyle(theme.accent)
                    .frame(width:42,height:42).background(theme.accent.opacity(0.13),in:.rect(cornerRadius:12))
                VStack(alignment:.leading,spacing:5){
                    Text(paper.title).font(.body.weight(.medium)).multilineTextAlignment(.leading)
                    Text("\(paper.stages.count)교시   응시 \(deskTime(paper.work))").font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName:"chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
            }.padding(.vertical,6)
        }.buttonStyle(.plain)
    }
}
private struct ExamSetup:View {
    let library:CalixLibrary
    @State var paper:ExamPaper
    let id:String
    let commit:(ExamRun?)->Bool
    @Environment(\.dismiss) private var dismiss
    @State private var muted=false
    @State private var ready=false
    @State private var error=""
    @State private var expanded=Set<Int>()
    private var busy:Bool{library.data.focus != nil || library.desk.examStart != nil}
    var body:some View {
        Form{
            Section {
                TextField("시험 이름",text:$paper.title,axis:.vertical).font(.headline)
                LabeledContent("응시 시간",value:deskTime(paper.work))
                if paper.total>paper.work {LabeledContent("휴식과 준비 포함",value:deskTime(paper.total))}
                if let note=paper.note,!note.isEmpty {Text(note).font(.footnote).foregroundStyle(.secondary)}
            }
            Section("시간표") {
                if paper.intro>0 {Stepper("안내 \(paper.intro)분",value:$paper.intro,in:0...120)}
                ForEach(paper.stages.indices,id:\.self){i in
                    DisclosureGroup(isExpanded:Binding(get:{expanded.contains(i)},set:{opening in
                        if opening{expanded.insert(i)}else{expanded.remove(i)}
                    })){
                        if paper.stages.indices.contains(i){stageEditor(i)}
                    }label:{
                        VStack(alignment:.leading,spacing:5){
                            LabeledContent(paper.stages[i].name,value:"\(paper.stages[i].minutes)분").font(.body.weight(.medium))
                            if i<paper.stages.count-1 {
                                Text("휴식 \(paper.stages[i].rest)분   준비 \(paper.stages[i].prep)분").foregroundStyle(.secondary).font(.caption)
                            }
                        }.padding(.vertical,6)
                    }
                }.onDelete {indexes in if indexes.count<paper.stages.count {expanded=[];paper.stages.remove(atOffsets:indexes)}}
                .onMove{offset,target in expanded=[];paper.stages.move(fromOffsets:offset,toOffset:target)}
                if paper.stages.count<20 {
                    Button{let n=paper.stages.count;paper.stages.append(ExamStage(name:"\(n+1)교시",minutes:50));expanded=[n]}
                    label:{Label("교시 추가",systemImage:"plus")}
                }
            }
            if paper.code=="ios" {fields}
            Section {
                Toggle("시험 알림음 끄기",isOn:$muted)
                if busy {Text("진행 중인 학습을 먼저 종료하세요.").foregroundStyle(.orange)}
                if !paper.valid {Text("시험 이름과 시간표를 확인하세요. 하루 최대 24시간입니다.").foregroundStyle(.orange)}
                if !error.isEmpty {Text(error).foregroundStyle(.orange)}
                Button(id.isEmpty ? "내 양식에 저장":"양식 저장"){save()}.disabled(!paper.valid)
            }
            if let refs=paper.refs,!refs.isEmpty {
                Section("출제 기관 자료"){
                    ForEach(refs,id:\.self){ref in if let url=URL(string:ref),url.scheme=="https",let domain=url.host(){Link(domain,destination:url)}}
                }
            }
        }.navigationTitle("시험 준비").navigationBarTitleDisplayMode(.inline)
        .toolbar{
            ToolbarItem(placement:.cancellationAction){Button("닫기"){dismiss()}}
            ToolbarItem(placement:.topBarTrailing){EditButton()}
        }
        .safeAreaInset(edge:.bottom){
            Button("시험 시작"){ready=true}.buttonStyle(OrchardPill()).disabled(!paper.valid || busy)
                .padding(.horizontal).padding(.vertical,10).background(.bar)
        }
        .alert("시험을 시작할까요?",isPresented:$ready){
            Button("시작"){start()}
            if !muted {Button("무음으로 시작"){muted=true;start()}}
            Button("취소",role:.cancel){}
        }message:{Text(paper.title+"  "+deskTime(paper.total)+(muted ? "\n무음":"\n전환 알림이 울립니다. 기기 음량을 확인하세요."))}
    }
    private func start(){
        guard !busy,paper.valid,commit(ExamRun(paper.compact,start:.now,muted:muted)) else{error="시험을 시작하지 못했습니다.";return}
    }
    private func save(){
        guard let value=DeskValue.encoded(paper.compact),paper.valid else{return}
        let key=id.isEmpty ? deskID():id
        if library.revise({$0.save("examPlan",["id":.text(key),"stamp":.whole(Int(Date().timeIntervalSince1970*1000)),"paper":value])}){_=commit(nil)}
        else{error="양식을 저장하지 못했습니다."}
    }
    private func stageEditor(_ index:Int)->some View {
        let stage=$paper.stages[index]
        return VStack(alignment:.leading,spacing:14) {
            TextField("과목명",text:stage.name).textFieldStyle(.roundedBorder)
            Stepper("시험 \(stage.wrappedValue.minutes)분",value:stage.minutes,in:1...720)
            if index<paper.stages.count-1 {
                Stepper("휴식 \(stage.wrappedValue.rest)분",value:stage.rest,in:0...240)
                Stepper("준비 \(stage.wrappedValue.prep)분",value:stage.prep,in:0...120)
            }
        }.padding(.vertical,10)
    }
    private var fields:some View {
        Section("가채점") {
            ForEach(paper.fields.indices,id:\.self){i in
                DisclosureGroup(paper.fields[i].name){
                    TextField("영역",text:$paper.fields[i].name)
                    Stepper("\(paper.fields[i].count)문항",value:$paper.fields[i].count,in:0...500)
                    LabeledContent("만점"){
                        TextField("만점",value:$paper.fields[i].full,format:.number).multilineTextAlignment(.trailing).keyboardType(.decimalPad)
                    }
                    Picker("채점",selection:$paper.fields[i].method){
                        Text("직접 입력").tag("manual");Text("균등 배점").tag("equal");Text("문항별 배점").tag("points")
                    }
                }
            }.onDelete{if $0.count<paper.fields.count{paper.fields.remove(atOffsets:$0)}}
            Button("영역 추가"){paper.fields.append(ExamField(name:"영역 \(paper.fields.count+1)",count:10,full:100,method:"equal"))}.disabled(paper.fields.count>=24)
            Picker("계산",selection:$paper.rule){Text("합계").tag("sum");Text("평균").tag("mean");Text("개별").tag("separate")}
        }
    }
}
