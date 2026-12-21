import Foundation
import UIKit
import CryptoKit
import SwiftUI
import UniformTypeIdentifiers
import WebKit

struct ScholarNotebook:Codable {
    var latest:Data?
    var previous:Data?
    static func pack(_ text:String)throws->Data{
        guard text.utf8.count<=24*1024*1024 else{throw CourseProblem.size}
        let bytes=Data(text.utf8)
        guard let row=try JSONSerialization.jsonObject(with:bytes) as? [String:Any],
              row["format"] as? String=="calix.scholar.v1",
              let projects=row["projects"] as? [[String:Any]],!projects.isEmpty,
              let current=row["current"] as? String,projects.contains(where:{$0["id"] as? String==current}) else{throw CourseProblem.content}
        return try (bytes as NSData).compressed(using:.lzfse) as Data
    }
    static func unpack(_ data:Data?)throws->String?{
        guard let data else{return nil}
        guard data.count<25*1024*1024 else{throw CourseProblem.size}
        let original=try (data as NSData).decompressed(using:.lzfse) as Data
        guard original.count<=24*1024*1024,let value=String(data:original,encoding:.utf8) else{throw CourseProblem.content}
        return value
    }
    var revision:String {AcademicPlan.revision(latest)}
}

enum AcademicModule:String{
    case plans,scholar
    var title:String{self == .plans ? "수강신청 계획표":"Calix Scholar"}
    var root:URL?{Bundle.main.resourceURL?.appendingPathComponent("Academics").appendingPathComponent(rawValue,isDirectory:true)}
}
struct AcademicFile:FileDocument {
    static var readableContentTypes:[UTType]{[.data]}
    let bytes:Data
    init(_ bytes:Data){self.bytes=bytes}
    init(configuration:ReadConfiguration)throws{guard let data=configuration.file.regularFileContents else{throw CourseProblem.content};bytes=data}
    func fileWrapper(configuration:WriteConfiguration)throws->FileWrapper{FileWrapper(regularFileWithContents:bytes)}
}

@MainActor @Observable final class AcademicTransport {
    var library:CalixLibrary
    let module:AcademicModule
    var initial:String?
    var loading=true
    var reason=""
    var quit=false
    var reload=UUID()
    var exporting=false
    var file:AcademicFile?
    var content:UTType = .data
    var filename=""
    @ObservationIgnored var complete:CheckedContinuation<Bool,Never>?
    @ObservationIgnored weak var active:WKWebView?
    init(library:CalixLibrary,module:AcademicModule,initial:String?=nil) {
        self.library=library;self.module=module;self.initial=initial
    }
    func finish(_ ok:Bool){
        let callback=complete;complete=nil
        file=nil;exporting=false;callback?.resume(returning:ok)
    }
    func invoke(_ method:String,_ body:[String:Any])async throws->Any {
        guard !library.locked else{throw CourseProblem.store}
        if method=="dismiss" {
            if let name=body["semester"] as? String{initial=name}
            quit=true;return true
        }
        if method=="copy",let s=body["text"] as? String,s.utf8.count<16*1024*1024 {
            UIPasteboard.general.string=s
            return true
        }
        if module == .plans{return try await plan(method,body)}
        let book=library.data.scholarNotebook ?? ScholarNotebook()
        if method=="read_scholar" {
            let snapshot=(body["previous"] as? Bool)==true ? book.previous:book.latest
            let text=try await Task.detached(priority:.userInitiated){try ScholarNotebook.unpack(snapshot)}.value
            return ["data":text as Any? ?? NSNull(),"revision":book.revision] as [String:Any]
        }
        if method=="save_scholar",let value=body["data"] as? String,let rev=body["revision"] as? String {
            let data=try await Task.detached(priority:.utility){try ScholarNotebook.pack(value)}.value
            guard rev==(library.data.scholarNotebook ?? ScholarNotebook()).revision else{throw CourseProblem.content}
            if data==book.latest {return rev}
            let next=ScholarNotebook(latest:data,previous:(body["recovery"] as? Bool)==true ? book.previous:book.latest)
            guard library.update({$0.scholarNotebook=next}) else{throw CourseProblem.store}
            return next.revision
        }
        if method=="export_scholar",let name=body["name"] as? String,let ext=body["ext"] as? String,
            ["json","csv","tsv","txt","tex","svg","png","wav","vtt","textgrid","TextGrid","conllu","md","pdf"].contains(ext),
            complete==nil,let encoded=body["data"] as? String,encoded.utf8.count<=90_000_000,
            let data=Data(base64Encoded:encoded),!data.isEmpty,data.count<=64*1024*1024 {
            let safe=name.filter{$0.isLetter || $0.isNumber || $0=="_" || $0=="-"}
            filename=(safe.isEmpty ? "Calix":String(safe.prefix(60)))+"."+ext
            content=UTType(filenameExtension:ext) ?? .data
            file=AcademicFile(data)
            return await withCheckedContinuation{(c:CheckedContinuation<Bool,Never>) in complete=c;exporting=true}
        }
        throw CourseProblem.content
    }
    private func plan(_ method:String,_ body:[String:Any])async throws->Any{
        if method=="context" {return AcademicPlan.context(library.data,initial:initial)}
        if method=="timetable.plan.source",let page=body["page"] as? String,
           let url=Bundle.main.url(forResource:"Sources",withExtension:"json",subdirectory:"Academics"),
           let links=try? JSONDecoder().decode([String:String].self,from:Data(contentsOf:url)),
           let address=links[page],let link=URL(string:address),link.scheme=="https",link.host=="www.bufs.ac.kr" {
            return await UIApplication.shared.open(link)
        }
        guard let name=body["semester"] as? String,AcademicPlan.validTerm(name) else{throw CourseProblem.value}
        let desk=library.desk
        let plans=desk.semesterPlans
        let existing=plans[name]
        let revision=existing?["updated"]?.string ?? ""
        let other=plans.keys.filter{$0 != name && AcademicPlan.eligible($0,for:name)}.sorted()
        if method=="timetable.plan.read" {
            let sheet=existing?["sheet"] ?? .null
            return ["semester":name,"sheet":try AcademicPlan.value(sheet),"revision":revision,"available":other] as [String:Any]
        }
        if method=="timetable.plan.earned" {
            guard await library.authenticate("이전 학기 취득 학점 불러오기") else{throw CourseProblem.value}
            return AcademicPlan.earned(library.data,until:name)
        }
        guard body["revision"] as? String==revision else{throw CourseProblem.stale}
        if method=="timetable.plan.save",let raw=body["sheet"] {
            let sheet=try AcademicPlan.row(raw)
            try AcademicPlan.verify(sheet)
            let stamp=deskID()
            var copy=desk
            copy.save("enrollment",["id":.text(name),"sheet":.map(sheet),"updated":.text(stamp)])
            let all=copy.semesterPlans
            guard all.count<=100,try JSONEncoder().encode(all).count<=4_000_000 else{throw CourseProblem.size}
            guard library.update({$0.studyDesk=copy}) else{throw CourseProblem.store}
            return ["semester":name,"sheet":raw,"revision":stamp,"available":other] as [String:Any]
        }
        if method=="timetable.plan.apply",let saved=existing,let choice=body["choice"] as? String {
            let result=try AcademicPlan.lessons(saved.subtree("sheet").object,option:choice,name:name,existing:library.data.visibleLessons)
            if !result.0.isEmpty {
                guard library.update({data in
                    var settings=data.preferences.timetableOffDays ?? [:]
                    settings[name]=settings[name] ?? []
                    data.preferences.timetableOffDays=settings
                    data.lessons.append(contentsOf:result.0)
                }) else{throw CourseProblem.store}
            }
            initial=name
            return ["added":result.1,"kept":result.2]
        }
        throw CourseProblem.value
    }
}
