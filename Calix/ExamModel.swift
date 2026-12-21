import Foundation

extension DeskValue {
    static func encoded<T:Encodable>(_ object:T) -> DeskValue? {
        guard let data=try? JSONEncoder().encode(object) else{return nil}
        return try? JSONDecoder().decode(DeskValue.self,from:data)
    }
}
struct ExamStage:Codable,Hashable {
    var name:String
    var minutes:Int
    var rest=0
    var prep=0
    var call=""
    var sound="auto"
}
struct ExamField:Codable,Hashable {
    var name:String
    var count:Int
    var full:Double
    var method:String
    var cut:Double=0
}
struct ExamPaper:Codable,Equatable,Identifiable {
    var code="ios"
    var title:String
    var stages:[ExamStage]
    var fields=[ExamField(name:"총점",count:0,full:100,method:"manual")]
    var intro=0
    var rule="sum"
    var target:Double=0
    var category:String?
    var keywords:String?
    var refs:[String]?
    var note:String?
    var id:String{code}
    static func simple(_ title:String="직접 설정",_ minutes:Int=60)->Self {
        Self(title:title,stages:[ExamStage(name:"시험",minutes:minutes)])
    }
    struct Period:Identifiable {
        let index:Int
        let title:String
        let begin:Int
        let end:Int
        let work:Bool
        let silent:Bool
        var id:Int{begin}
    }
    var periods:[Period] {
        var result=[Period]()
        var cursor=0
        func insert(_ index:Int,_ label:String,_ minutes:Int,_ work:Bool=false,_ silent:Bool=false) {
            guard minutes>0,minutes<=720 else{return}
            let end=cursor+60*minutes
            result.append(Period(index:index,title:label,begin:cursor,end:end,work:work,silent:silent))
            cursor=end
        }
        insert(0,"시험 안내",intro)
        for (i,section) in stages.enumerated(){
            insert(i,section.name,section.minutes,true,section.sound=="silent")
            if i<stages.count-1{insert(i,"쉬는 시간",section.rest);insert(i+1,"다음 시험 준비",section.prep)}
        }
        return result
    }
    var total:Int {periods.last?.end ?? 0}
    var work:Int {periods.filter(\.work).reduce(0){$0+$1.end-$1.begin}}
    func completed(_ elapsed:Int)->Int{
        periods.filter(\.work).reduce(0){$0+max(0,min(elapsed,$1.end)-$1.begin)}
    }
    var valid:Bool {
        (1...90).contains(title.trimmed.unicodeScalars.count) && (1...20).contains(stages.count) &&
        (1...24).contains(fields.count) && (0...120).contains(intro) &&
        stages.allSatisfy{(1...720).contains($0.minutes) && (0...240).contains($0.rest) && (0...120).contains($0.prep) && (1...48).contains($0.name.trimmed.unicodeScalars.count)} &&
        fields.allSatisfy{(0...500).contains($0.count) && (0.1...10000).contains($0.full) && (0...$0.full).contains($0.cut) && (1...48).contains($0.name.trimmed.unicodeScalars.count)} &&
        fields.reduce(0){$0+$1.count}<=2000 && total<=86400 && total>0 && target>=0 && target<=100000
    }
    var compact:Self {
        var value=self
        value.category=nil;value.refs=nil;value.keywords=nil;value.note=nil
        return value
    }
}
struct ExamAnswer:Codable,Equatable {
    var value:Double?
    var hits:Int?
    var answers=""
    var key=""
    var weights=""
}
struct ExamMark:Codable,Equatable {
    var stars=0
    var note=""
    var overall:Double?
    var rating=""
    var marks:[ExamAnswer]=[]
    mutating func fill(_ count:Int) {
        if marks.count != count {marks=Array(marks.prefix(count))+Array(repeating:ExamAnswer(),count:max(0,count-marks.count))}
    }
}
struct ExamReference:Decodable {
    let code:String
    let assessment:ExamMark
    let score:Double?
    let passed:Bool?
    let level:String
}
struct ExamCatalog:Decodable {
    static let shared:Self = {
        if let url=Bundle.main.url(forResource:"Exams",withExtension:"json",subdirectory:"Academics"),
           let data=try? Data(contentsOf:url),let book=try? JSONDecoder().decode(Self.self,from:data) {return book}
        return Self(papers:[],categories:[:],checks:[])
    }()
    let papers:[ExamPaper]
    let categories:[String:String]
    let checks:[ExamReference]
}
struct ExamRun:Codable {
    var id=UUID()
    let paper:ExamPaper
    let started:Date
    var running:Date?
    var offset=0
    var skipped=0
    var muted=false
    init(_ paper:ExamPaper,start:Date,muted:Bool){
        self.paper=paper;started=start;running=start;self.muted=muted
    }
    func elapsed(_ now:Date)->Int{
        min(paper.total,offset+max(0,Int(now.timeIntervalSince(running ?? now))))
    }
    func worked(_ now:Date)->Int {max(0,paper.completed(elapsed(now))-skipped)}
    func end(_ now:Date)->Date?{running==nil ? nil:now.addingTimeInterval(Double(paper.total-elapsed(now)))}
    func period(_ now:Date)->ExamPaper.Period? {let t=elapsed(now);return paper.periods.first{$0.end>t}}
    mutating func toggle(_ now:Date){
        let active=running != nil
        offset=elapsed(now);running=active ? nil:now
    }
    mutating func next(_ now:Date){
        guard let current=period(now) else{return}
        if current.work{skipped+=current.end-elapsed(now)}
        offset=current.end
        if running != nil{running=now}
    }
    func timeline(_ date:Date)->[(Date,String,String)] {
        guard running != nil else{return []}
        let clock=elapsed(date)
        var result=[(Date,String,String)]()
        for period in paper.periods where period.end>clock {
            let end=date.addingTimeInterval(Double(period.end-clock))
            if period.work && period.end-period.begin>300 && period.end-clock>300 {
                result.append((end.addingTimeInterval(-300),"exam-\(period.begin)-warning","시험 종료 5분 전"))
            }
            let next=paper.periods.first{$0.begin==period.end}
            let title=next.map{$0.work ? "다음 시험 시작":$0.title} ?? "시험 종료"
            result.append((end,"exam-\(period.begin)",title))
        }
        return result
    }
}
extension StudyDeskData {
    var sitting:ExamRun? {
        if let examRun{return examRun}
        guard let start=examStart else{return nil}
        return ExamRun(.simple(examTitle,max(1,min(720,examDuration/60))),start:start,muted:true)
    }
    func documents(_ kind:String,in category:String,section:String)->[DeskRow] {
        let remote=records[category]?[section].array.map(\.object) ?? []
        return (remote.filter {edits[kind+"/"+$0.field("id")]==nil}+edits.values.filter{$0.kind==kind}.compactMap(\.value)).sorted{$0.number("stamp")>$1.number("stamp")}
    }
    var practiceRecords:[DeskRow]{documents("exam",in:"practice",section:"record")}
    var practicePlans:[DeskRow]{documents("examPlan",in:"practice",section:"plan")}
    static func paper(_ row:DeskRow)->ExamPaper?{
        if let p=row["paper"]?.decode(ExamPaper.self),p.valid{return p}
        let minutes=row.number("duration")
        return minutes>0 ? .simple(row.field("title"),min(minutes,720)):nil
    }
    static func marks(_ row:DeskRow,_ paper:ExamPaper)->ExamMark{
        var m=row["assessment"]?.decode(ExamMark.self) ?? ExamMark(note:row.field("note"),overall:Double(row.field("score")))
        m.fill(paper.fields.count)
        return m
    }
    mutating func setExam(_ run:ExamRun?) {
        examRun=run;examStart=run?.started;examDuration=run?.paper.total ?? 0;examTitle=run?.paper.title ?? ""
    }
    mutating func closeExam(_ run:ExamRun,_ date:Date,history:inout [CalixFocusRecord])->String? {
        guard examStart==run.started,run.paper.valid else{return nil}
        let seconds=run.worked(date)
        let key=run.id.uuidString.replacingOccurrences(of:"-",with:"").lowercased()
        if seconds>0 {
            guard let paper=DeskValue.encoded(run.paper.compact),let mark=DeskValue.encoded(ExamMark()) else{return nil}
            if !history.contains(where:{$0.id==run.id}){
                history.append(CalixFocusRecord(id:run.id,started:run.started,seconds:seconds,activity:String(("모의고사 / "+run.paper.title).prefix(160)),review:false))
            }
            save("exam",["id":.text(key),"paper":paper,"assessment":mark,"spent":.whole(seconds*1000),
                         "stamp":.whole(Int(run.started.timeIntervalSince1970*1000)),"label":.text("")])
        }
        setExam(nil)
        return seconds>0 ? key:nil
    }
}
