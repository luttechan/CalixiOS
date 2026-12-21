import Foundation
import UIKit
import CryptoKit

enum CourseProblem:String, LocalizedError {
    case stale="수강 계획이 변경되었습니다. 다시 열어 확인하세요."
    case store="기기에 저장할 수 없습니다."
    case value="수강 과목과 학기 정보를 확인하세요."
    case collision="겹치는 수업이 있습니다."
    case duplicate="이미 등록한 과목의 시간과 다릅니다."
    case content="연구 자료를 확인하세요."
    case size="자료 용량이 저장 한도를 초과합니다."
    var errorDescription:String?{rawValue}
}

struct AcademicPlan {
    static func value<T:Encodable>(_ object:T)throws->Any {
        try JSONSerialization.jsonObject(with:JSONEncoder().encode(object),options:.fragmentsAllowed)
    }
    static func row(_ value:Any)throws->DeskRow {
        guard JSONSerialization.isValidJSONObject(value) else{throw CourseProblem.value}
        let bytes=try JSONSerialization.data(withJSONObject:value)
        guard bytes.count<=4_000_000 else{throw CourseProblem.size}
        return try JSONDecoder().decode(DeskRow.self,from:bytes)
    }
    static func revision(_ data:Data?)->String {
        SHA256.hash(data:data ?? Data()).map{String(format:"%02x",$0)}.joined()
    }
    static func term(_ label:String)->Int {
        let value=label.hasPrefix("대학원 ") ? String(label.dropFirst(4)):label
        let parts=value.components(separatedBy:"학년도 ")
        guard parts.count==2,let year=Int(parts[0]),let part=["1학기","여름 계절학기","2학기","겨울 계절학기"].firstIndex(of:parts[1]) else{return 0}
        return year*4+part
    }
    static func format(_ minutes:Int)->String {String(format:"%02d:%02d",minutes/60,minutes%60)}
    static func minutes(_ time:String)throws->Int {
        let values=time.split(separator:":")
        guard values.count==2,let h=Int(values[0]),let m=Int(values[1]),(0..<24).contains(h),(0..<60).contains(m),time==format(h*60+m) else{throw CourseProblem.value}
        return h*60+m
    }
    static func validTerm(_ name:String)->Bool {
        !name.trimmed.isEmpty && name==name.trimmed && name.count<=40 && name.rangeOfCharacter(from:.controlCharacters)==nil
    }
    static func eligible(_ name:String,for main:String)->Bool {name.hasPrefix("대학원 ")==main.hasPrefix("대학원 ")}
    static func earned(_ data:CalixData,until name:String)->[String:Any]{
        var groups=[String:Double]()
        let limit=term(name)
        for g in data.grades where g.excluded != true && eligible(g.term,for:name) && term(g.term)>0 && term(g.term)<limit {
            let scale=data.gradeScales?[g.term] ?? data.preferences.gradeScale
            guard g.mark=="P" || (gradePoints(g.mark,scale:scale) ?? 0)>0 else{continue}
            let category=g.category?.trimmed ?? ""
            groups[category.isEmpty ? "일반":category,default:0]+=g.credits
        }
        groups=groups.mapValues{($0*100).rounded()/100}
        return ["credits":(groups.values.reduce(0,+)*100).rounded()/100,"areas":groups]
    }
    static func context(_ data:CalixData,initial:String?)->[String:Any]{
        var main=initial ?? data.preferences.mainTerm
        let lessons=data.visibleLessons
        let app=data.studyDesk ?? StudyDeskData()
        let plans=app.semesterPlans
        let terms=Set(lessons.map(\.term)+Array((data.preferences.timetableOffDays ?? [:]).keys)+Array(plans.keys)+data.grades.map(\.term))
        if main=="기본 학기" && !terms.contains(main) {
            let now=Calendar.current.dateComponents([.year,.month],from:.now)
            let year=now.year ?? 2026,month=now.month ?? 1
            let season=month<3 || month>=9 ? "2학기":"1학기"
            let derived=(app.graduate ? "대학원 ":"")+"\(year-(month<3 ? 1:0))학년도 "+season
            main=terms.filter{eligible($0,for:derived)}.max(by:{term($0)<term($1)}) ?? derived
        }
        let sessions:[[String:Any]]=lessons.map{s in
            ["semester":s.term,"title":s.title,"day":(s.weekday+5)%7,"start_time":s.online ? "":format(s.start),
             "end_time":s.online ? "":format(s.end),"room":s.room,"is_online":s.online,"id":s.id.uuidString]
        }
        return ["mainTerm":main,"timetableTerms":terms.union([main]).sorted().map{["name":$0]},
                "courses":[],"sessions":sessions,"timetableConfigured":true,"plannerContext":"vesper"]
    }
    static func key(_ value:String)->String {
        value.precomposedStringWithCanonicalMapping.lowercased().split(whereSeparator:\.isWhitespace).joined()
    }
    static func verify(_ sheet:DeskRow)throws {
        guard case .list(let areas)=sheet["areas"],(1...48).contains(areas.count),
              case .list(let courses)=sheet["courses"],courses.count<=120,
              case .list(let goals)=sheet["milestones"],goals.count<=40 else{throw CourseProblem.value}
        let keys=Set(areas.map{$0["id"].string})
        guard keys.count==areas.count,!keys.contains(""),Set(areas.map{key($0["name"].string)}).count==areas.count else{throw CourseProblem.value}
        for course in courses {
            let row=course.object,slots=row.subtree("slots").array
            guard !row.field("title").trimmed.isEmpty,row.field("title").count<=120,
                  let count=Double(row.field("credits")),(0...30).contains(count),keys.contains(row.field("area")),
                  row.subtree("plans").strings.allSatisfy({["A","B","C"].contains($0)}),
                  ["class","pending","online"].contains(row.field("mode")),
                  row.field("mode")=="class" ? (1...14).contains(slots.count):slots.isEmpty else{throw CourseProblem.value}
            for (i,slot) in slots.enumerated(){
                let d=slot.object.number("day"),start=try minutes(slot["start"].string),end=try minutes(slot["end"].string)
                guard (0...6).contains(d),end>start else{throw CourseProblem.value}
                for other in slots.prefix(i) where other.object.number("day")==d {
                    if slot["start"].string < other["end"].string && other["start"].string < slot["end"].string {throw CourseProblem.collision}
                }
            }
        }
    }
    static func lessons(_ sheet:DeskRow,option:String,name:String,existing:[CalixLesson])throws->([CalixLesson],Int,Int){
        try verify(sheet)
        let chosen=sheet.subtree("courses").array.map(\.object).filter{$0.subtree("plans").strings.contains(option)}
        guard !chosen.isEmpty else{throw CourseProblem.value}
        if !sheet.subtree("bufs").object.yes("enabled"),let limit=Double(sheet.field("limit")),chosen.reduce(0.0,{$0+(Double($1.field("credits")) ?? 0)})>limit+0.001{throw CourseProblem.value}
        var kept=0,titles=Set<String>(),codes=Set<String>(),generated=[CalixLesson]()
        let known=existing.filter{$0.term==name}
        for course in chosen {
            let title=course.field("title"),code=key(course.field("code")),online=course.field("mode")=="online"
            guard titles.insert(key(title)).inserted,code.isEmpty || codes.insert(code).inserted,course.field("mode") != "pending" else{throw CourseProblem.value}
            var lessons=[CalixLesson]()
            if online {
                lessons.append(CalixLesson(title:title,term:name,lecturer:course.field("professor"),online:true))
            }else{
                for slot in course.subtree("slots").array {
                    lessons.append(CalixLesson(title:title,term:name,weekday:(slot.object.number("day")+1)%7+1,start:try minutes(slot["start"].string),end:try minutes(slot["end"].string),room:slot["room"].string,lecturer:course.field("professor")))
                }
            }
            let current=known.filter{key($0.title)==key(title)}
            if !current.isEmpty {
                func signature(_ a:CalixLesson)->String {a.online ? "online":"\(a.weekday) \(a.start) \(a.end)"}
                guard current.map(signature).sorted()==lessons.map(signature).sorted() else{throw CourseProblem.duplicate}
                kept+=1;continue
            }
            for lesson in lessons {
                if !lesson.online && (known+generated).contains(where:{!$0.online && $0.weekday==lesson.weekday && $0.start<lesson.end && lesson.start<$0.end}){throw CourseProblem.collision}
                generated.append(lesson)
            }
        }
        return(generated,chosen.count-kept,kept)
    }
}
extension StudyDeskData{
    var semesterPlans:[String:DeskRow] {
        var plans=records.subtree("enrollment").object.mapValues(\.object)
        for edit in edits.values where edit.kind=="enrollment" {plans[edit.id]=edit.value}
        return plans
    }
}
