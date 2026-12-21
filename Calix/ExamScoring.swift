import Foundation

extension Double {
    var examText:String {formatted(.number.precision(.fractionLength(0...3)).grouping(.never))}
    fileprivate var roundedScore:Double{(self*1000).rounded()/1000}
}
struct ExamSectionResult {
    var value:Double?
    var hits:Int?
    var wrong=[Int]()
    var error=""
    var under=false
    var derived=false
    static func tokens(_ raw:String,_ count:Int)->[String] {
        let chars=CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn:",;|/"))
        let parts=raw.precomposedStringWithCompatibilityMapping.uppercased().components(separatedBy:chars).filter{!$0.isEmpty}
        if count>1 && count != parts.count && parts.joined().count==count && parts.joined().allSatisfy({"0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ?.*-".contains($0)}) {
            return parts.joined().map{String($0)}
        }
        return parts
    }
    static func evaluate(_ f:ExamField,_ mark:ExamAnswer,band:Bool=false,lower:Double=0)->Self {
        var r=Self(value:mark.value,hits:mark.hits)
        let count=f.count
        let answer=tokens(mark.answers,count),key=tokens(mark.key,count),weights=tokens(mark.weights,count)
        let compare = !answer.isEmpty || !key.isEmpty
        let limit=count*12+150
        if [mark.key,mark.answers,mark.weights].contains(where:{$0.unicodeScalars.count>limit}){r.error="답안이 너무 깁니다.";return r}
        if compare {
            guard key.count==count,answer.count==count else{r.error="정답과 내 답을 각각 \(count)개 입력하세요.";return r}
            guard !key.contains(where:{["?","-","."].contains($0)}) else{r.error="정답에 빈칸이 있습니다.";return r}
            for i in key.indices where key[i] != "*" && key[i] != answer[i]{r.wrong.append(i+1)}
            r.hits=count-r.wrong.count
        }
        if let n=r.hits,!(0...count).contains(n) {r.error="정답 수는 0~\(count)개입니다.";return r}
        if f.method=="equal",let n=r.hits,count>0 {r.value=(f.full*Double(n)/Double(count)).roundedScore;r.derived=true}
        if f.method=="points",!weights.isEmpty {
            let points=weights.compactMap(Double.init)
            guard weights.count==count,points.count==count,points.allSatisfy({$0>0 && $0<=f.full}),points.reduce(0,+).roundedScore==f.full else {r.error="배점 \(count)개, 합계 \(f.full.examText)점이 필요합니다.";return r}
            guard compare else{r.error="정답과 내 답을 입력하세요.";return r}
            r.value=(f.full-r.wrong.reduce(0.0){$0+points[$1-1]}).roundedScore;r.derived=true
        }
        if let score=r.value {
            if score<lower || score>f.full || score.roundedScore != score{r.error="점수 범위를 확인하세요."}
            if band && (score*2).rounded() != score*2 {r.error="0.5점 단위로 입력하세요."}
            r.under=score<f.cut
        }
        return r
    }
}
struct ExamVerdict {
    var score:Double?
    var passed:Bool?
    var level=""
    var note=""
    var marks=[ExamSectionResult]()
    var groups=[Double]()
    var maximum:Double
    static let ratings=["NL","NM","NH","IL","IM1","IM2","IM3","IH","AL"]
    init(_ paper:ExamPaper,_ answers:ExamMark){
        let fields=paper.fields
        let full=fields.map(\.full)
        maximum=paper.rule=="sum" ? full.reduce(0,+).roundedScore:(full.max() ?? 0)
        let lower:Double=paper.code=="toefl-26" ? 1:0
        let band=paper.rule=="band"
        marks=fields.indices.map{i in
            ExamSectionResult.evaluate(fields[i],answers.marks.indices.contains(i) ? answers.marks[i]:ExamAnswer(),band:band,lower:lower)
        }
        note=marks.first(where:{!$0.error.isEmpty})?.error ?? ""
        if let typed=answers.overall {
            if typed<lower || typed>maximum || typed.roundedScore != typed {note="총점 범위를 확인하세요."}
            if band && typed*2 != (typed*2).rounded(){note="0.5점 단위로 입력하세요."}
        }
        let values=marks.compactMap(\.value)
        let complete=values.count==fields.count && !fields.isEmpty
        let cuts=fields.contains{$0.cut>0}
        let sum=values.reduce(0,+)
        let raw=["mean","cambridge","band"].contains(paper.rule) ? sum/Double(max(1,fields.count)):sum
        let computed=band ? (raw*2).rounded()/2:paper.rule=="cambridge" ? raw.rounded():raw.roundedScore
        score=["rating","separate"].contains(paper.rule) ? nil:complete ? computed:answers.overall
        let failed=marks.contains{$0.under}
        if complete && paper.code.hasPrefix("dele-") && paper.code != "dele-c2" && fields.count==4 {
            groups=[values[0]+values[2],values[1]+values[3]]
            passed=groups.allSatisfy{$0>=30}
        }else if complete && (cuts || paper.target>0){passed = !failed && computed>=paper.target}
        else if !cuts,let score,paper.target>0 {passed=score>=paper.target}
        else if failed {passed=false}
        let thresholds:[String:[Double]]=["topik-paper-0":[80,140],"topik-paper-1":[120,150,190,230],"topik-ibt-0":[121,236],"topik-ibt-1":[191,291,361,431],"topik-speak":[20,50,90,110,130,160]]
        if let score,let marks=thresholds[paper.code],score>=marks[0] {level=String(marks.filter{score>=$0}.count+(marks.count==4 ? 2:0))}
        if let score,paper.code.hasPrefix("history-"),score>=60 {level=String((paper.code=="history-1" ? 1:4)+(score>=80 ? 0:score>=70 ? 1:2))}
    }
}

#if DEBUG
enum ExamChecks {
    static func test()throws {
        let catalog=ExamCatalog.shared
        guard catalog.papers.count==150,catalog.checks.count==150,Set(catalog.papers.map(\.code)).count==150 else{throw StudioChecks.Failure.failed("catalogue")}
        for (p,reference) in zip(catalog.papers,catalog.checks){
            let result=ExamVerdict(p,reference.assessment)
            guard p.valid,p.code==reference.code,result.note.isEmpty,result.score==reference.score,result.passed==reference.passed,result.level==reference.level else{throw StudioChecks.Failure.failed("scoring "+p.code)}
        }
        let a=ExamAnswer(answers:"１２３ ４",key:"1231",weights:"2 3 2 3")
        let graded=ExamSectionResult.evaluate(ExamField(name:"배점",count:4,full:10,method:"points"),a)
        guard graded.value==7,graded.wrong==[4] else{throw StudioChecks.Failure.failed("omr")}
        let paper=ExamPaper(title:"모의고사",stages:[ExamStage(name:"1교시",minutes:20,rest:10,prep:5),ExamStage(name:"2교시",minutes:20,rest:10)])
        let start=Date(timeIntervalSince1970:1750000000)
        var session=ExamRun(paper,start:start,muted:true)
        session.toggle(start.addingTimeInterval(1200));session.toggle(start.addingTimeInterval(1260))
        session.next(start.addingTimeInterval(1320))
        let now=start.addingTimeInterval(2220)
        guard session.worked(now)==1800,paper.total==3300,session.elapsed(now)==2700 else {throw StudioChecks.Failure.failed("break time")}
        var desk=StudyDeskData(),history=[CalixFocusRecord]()
        desk.setExam(session)
        _=desk.closeExam(session,now,history:&history)
        _=desk.closeExam(session,now,history:&history)
        guard desk.practiceRecords.count==1,history.count==1,history[0].seconds==1800 else{throw StudioChecks.Failure.failed("exam replay")}
    }
}
#endif
