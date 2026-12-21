import Foundation
import SwiftUI
import PDFKit

enum LabKind:String,CaseIterable,Identifiable {
    case paper,project,note,meeting,task,chapter,requirement,degree
    var id:String {rawValue}
    var graduate:Bool {self == .chapter || self == .requirement || self == .degree}
    var label:String {
        switch self {
        case .paper:return "논문"
        case .project:return "연구 과제"
        case .note:return "연구 노트"
        case .meeting:return "미팅"
        case .task:return "할 일"
        case .chapter:return "학위논문 집필"
        case .requirement:return "수료 요건"
        case .degree:return "학위 과정"
        }
    }
    var icon:String {
        switch self {
        case .paper:return "doc.text"
        case .project:return "folder"
        case .note:return "square.and.pencil"
        case .meeting:return "person.2"
        case .task:return "checkmark.circle"
        case .chapter:return "text.book.closed"
        case .requirement:return "list.bullet.clipboard"
        case .degree:return "graduationcap"
        }
    }
    var tint:Color {
        switch self {
        case .paper,.chapter:return .cyan
        case .project,.degree:return .mint
        case .note,.requirement:return .purple
        case .meeting,.task:return .orange
        }
    }
    var variants:[(String,String)] {
        switch self {
        case .note:return [("idea","아이디어"),("experiment","실험"),("reading","문헌"),("analysis","분석"),("writing","집필")]
        case .meeting:return [("advisor","지도교수 면담"),("seminar","세미나"),("lab","연구실"),("conference","학회"),("other","기타")]
        case .degree:return [("master","석사"),("doctoral","박사"),("integrated","석박사 통합")]
        default:return []
        }
    }
    var fields:[(String,String)] {
        switch self {
        case .paper:return [("question","연구 질문"),("method","연구 방법"),("finding","주요 결과"),("limits","한계"),("quote","인용문")]
        case .project,.chapter:return [("topic","주제"),("question","연구 질문"),("action","다음 단계")]
        case .meeting:return [("people","참석자"),("location","장소"),("topic","안건"),("action","후속 조치")]
        case .note:return [("topic","주제"),("question","가설"),("method","연구 방법"),("finding","결과"),("limits","한계"),("quote","발췌"),("action","다음 단계")]
        case .task:return [("action","세부 계획")]
        case .degree,.requirement:return [("people","담당자"),("action","준비 사항")]
        }
    }
}
struct LabGroup:Identifiable,Hashable,Codable {
    var id=deskID()
    var name:String
    var role:String
    var papers:[String]=[]
}
struct LabManuscript:Hashable,Codable {
    var source=""
    var groups:[LabGroup]=[.init(name:"참고문헌",role:"cite"),.init(name:"읽는 중",role:"read")]
    mutating func choose(_ key:String){
        source=key
        for i in groups.indices{groups[i].papers.removeAll{$0==key}}
    }
    var message:String? {
        var keys=Set<String>()
        for g in groups {
            guard !g.name.trimmed.isEmpty,g.name.unicodeScalars.count<=60 else{return "분류 이름은 1~60자로 입력하세요."}
            guard keys.insert(g.role+"-"+g.name.trimmed.lowercased()).inserted else{return "분류 이름이 중복됩니다."}
            guard g.papers.count<=1000,!g.papers.contains(source) else{return "분류된 논문을 확인하세요."}
        }
        if groups.reduce(0,{$0+$1.papers.count})>4000 {return "원고 한 편에 연결할 수 있는 논문은 4,000편입니다."}
        return nil
    }
}
struct LabRecord:Identifiable,Hashable {
    var row:DeskRow
    var id:String{row.field("id")}
    var kind:LabKind{LabKind(rawValue:row.field("kind")) ?? .paper}
    var title:String{row.field("title")}
    var pinned:Bool{row.yes("pinned")}
    var archived:Bool{row.yes("archived")}
    var done:Bool{row.field("status")=="done"}
    var links:[String]{row.subtree("links").strings}
    var tags:[String]{row.subtree("tags").strings}
    var manuscript:LabManuscript?{
        guard let json=try? JSONEncoder().encode(row["manuscript"]) else{return nil}
        return try? JSONDecoder().decode(LabManuscript.self,from:json)
    }
    var summary:String {
        let fields=kind == .paper ? ["author","year","venue"]:["day","at","topic","people"]
        let parts=fields.map{row.field($0)}.filter{!$0.isEmpty}
        return parts.isEmpty ? row.field("note"):parts.joined(separator:"   ")
    }
    var citation:String {
        var parts=["author","year","title","venue"].map{row.field($0)}.filter{!$0.isEmpty}
        if !row.field("doi").isEmpty {parts.append("https://doi.org/"+row.field("doi"))}
        else if let url=arxivURL{parts.append(url.absoluteString)}
        return parts.joined(separator:". ")
    }
    var bibtex:String {
        var fields=[("title","title"),("author","author"),("year","year"),("journal","venue"),("doi","doi"),("eprint","arxiv")]
        if !row.field("arxiv").isEmpty {fields.append(("archivePrefix","archivePrefix"))}
        let lines=fields.compactMap{attr,key->String? in
            let value=(key=="archivePrefix" ? "arXiv":row.field(key)).trimmed
            guard !value.isEmpty else{return nil}
            let safe=value.replacingOccurrences(of:"\\",with:"\\textbackslash{}").replacingOccurrences(of:"{",with:"\\{").replacingOccurrences(of:"}",with:"\\}").replacingOccurrences(of:"&",with:"\\&").replacingOccurrences(of:"%",with:"\\%").replacingOccurrences(of:"#",with:"\\#").replacingOccurrences(of:"_",with:"\\_")
            return "  \(attr) = {\(safe)}"
        }
        return "@article{calix\(id.prefix(12)),\n"+lines.joined(separator:",\n")+"\n}"
    }
    var arxivURL:URL? {
        let key=row.field("arxiv")
        guard Self.validArxiv(key) else{return nil}
        return URL(string:"https://arxiv.org/abs/"+key)
    }
    static func validArxiv(_ key:String)->Bool {
        key.range(of:#"^(?:[0-9]{4}\.[0-9]{4,5}|[a-zA-Z][a-zA-Z0-9.-]{0,39}/[0-9]{7})(?:v[1-9][0-9]{0,4})?$"#,options:.regularExpression) != nil
    }
    var arxivBase:String{row.field("arxiv").lowercased().replacingOccurrences(of:"v[0-9]+$",with:"",options:.regularExpression)}
    init(_ kind:LabKind,title:String="") {
        row=["id":.text(deskID()),"kind":.text(kind.id),"status":.text("todo"),"title":.text(title)]
        if let code=kind.variants.first?.0 {row["type"] = .text(code)}
        if kind == .meeting || kind == .note || kind == .task {row["day"] = .text(deskDate(.now))}
    }
    init(row:DeskRow){self.row=row}
    static let sizes=["title":300,"author":300,"venue":180,"doi":200,"location":160,"people":180,"note":12000,"action":1500,"method":2400,"finding":3000,"question":1500,"limits":2000,"quote":2500,"topic":160]
    func validate(_ entries:[LabRecord])->String? {
        if title.trimmed.isEmpty {return "제목을 입력하세요."}
        for (k,size) in Self.sizes where row.field(k).unicodeScalars.count>size {return "입력 한도를 넘겼습니다. \(size)자 이내로 줄여 주세요."}
        if !row.field("doi").isEmpty && row.field("doi").range(of:#"^10\.[0-9]{4,9}/[^\s]+$"#,options:.regularExpression)==nil {return "DOI 형식이 올바르지 않습니다."}
        if !row.field("year").isEmpty && row.field("year").range(of:"^[12][0-9]{3}$",options:.regularExpression)==nil {return "발행 연도를 확인하세요."}
        if !row.field("arxiv").isEmpty {
            if arxivURL==nil{return "arXiv ID를 확인하세요."}
            if entries.contains(where:{$0.id != id && $0.arxivBase==arxivBase}) {return "이미 등록한 논문입니다."}
        }
        if kind == .degree && !archived && entries.contains(where:{$0.kind == .degree && !$0.archived && $0.id != id}) {return "진행 중인 학위 과정을 먼저 보관하세요."}
        if tags.count>18 || tags.contains(where:{$0.unicodeScalars.count>40}) {return "태그는 개당 40자, 최대 18개입니다."}
        if links.count>100 {return "연결 문헌은 최대 100편입니다."}
        if let m=manuscript,let issue=m.message{return issue}
        return nil
    }
}
extension StudyDeskData {
    var researchRecords:[LabRecord] {
        let changes=edits.values.filter{$0.kind=="research"}
        let changed=Set(changes.map(\.id))
        let saved=records.subtree("research").array.map(\.object).filter{!changed.contains($0.field("id"))}
        return (changes.compactMap(\.value)+saved).map(LabRecord.init(row:)).sorted{a,b in
            if a.pinned != b.pinned{return a.pinned}
            if a.row.field("updated") != b.row.field("updated"){return a.row.field("updated")>b.row.field("updated")}
            return a.id<b.id
        }
    }
    mutating func storeResearch(_ record:LabRecord) {
        var row=record.row
        row["updated"] = .text(Date.now.ISO8601Format())
        save("research",row)
    }
    var graduate:Bool {records.field("researchProgram").isEmpty ? localGraduate==true:records.field("researchProgram")=="graduate"}
}
