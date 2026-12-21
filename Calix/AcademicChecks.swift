#if DEBUG
import Foundation

enum AcademicChecks {
    enum Fault:Error {case duplicate,grades,assets,workspace}
    static func test() throws {
        let name="2026학년도 2학기"
        let row:DeskRow=[
            "title":.text("언어학개론"),"code":.text("LG24"),"professor":.text(""),"area":.text("general"),
            "credits":.whole(3),"mode":.text("class"),"plans":.names(["A"]),
            "slots":.list([.map(["day":.whole(6),"start":.text("08:30"),"end":.text("09:55"),"room":.text("B1")])])
        ]
        let sheet:DeskRow=["courses":.list([.map(row)]),"areas":.list([.map(["id":.text("general"),"name":.text("교양")])]),"milestones":.list([])]
        let lessons=try AcademicPlan.lessons(sheet,option:"A",name:name,existing:[])
        let duplicate=try AcademicPlan.lessons(sheet,option:"A",name:name,existing:lessons.0)
        guard lessons.0.first?.weekday==1,lessons.0.first?.start==510,lessons.0.first?.end==595,
              duplicate.0.isEmpty,duplicate.2==1 else{throw Fault.duplicate}
        var other=lessons.0[0];other.title="모의고사"
        guard (try? AcademicPlan.lessons(sheet,option:"A",name:name,existing:[other]))==nil else{throw Fault.duplicate}
        var data=CalixData()
        for (term,mark) in [("2026학년도 1학기","A"),("대학원 2026학년도 1학기","A"),("2024학년도 2학기","F"),(name,"A"),("2026학년도 여름 계절학기","P")] {
            data.grades.append(CalixGrade(title:"연구",term:term,credits:3,mark:mark))
        }
        guard AcademicPlan.earned(data,until:name)["credits"] as? Double==6 else{throw Fault.grades}
        let a=#"{"format":"calix.scholar.v1","projects":[{"id":"one"}],"current":"one"}"#
        let compressed=try ScholarNotebook.pack(a)
        guard try ScholarNotebook.unpack(compressed)==a,(try? ScholarNotebook.pack("{}"))==nil else{throw Fault.workspace}
        for page in [AcademicModule.plans,.scholar] {
            guard let root=page.root,["index.html",page.rawValue+".js","style.css"].allSatisfy({FileManager.default.fileExists(atPath:root.appendingPathComponent($0).path)}) else{throw Fault.assets}
        }
    }
}
#endif
