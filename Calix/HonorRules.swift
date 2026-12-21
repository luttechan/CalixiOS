import Foundation
import JavaScriptCore

struct OrchardMark:Decodable,Identifiable {
    let id,name,icon,group,goal:String
    let source:String?
    let colors:[String]?
    let fill:Double
    let ok:Bool
    let slots:Int?
    func fits(_ tab:HonorTab)->Bool{ ((slots ?? 8) & tab.bit) != 0 }
}
struct HonorBook:Decodable {
    let out,medals:[OrchardMark]
    var automatic:String {
        for group in ["story/stamp","story/negative","story/frame"].reversed() where out.contains(where:{$0.id==group && $0.ok}) {return group}
        return out.last(where:{$0.id.hasPrefix("story/") && Int($0.id.dropFirst(6)) != nil})?.id ??
            out.last(where:{$0.id.hasPrefix("space/") && $0.id != "space/departure" && $0.id != "space/all-finds"})?.id ?? ""
    }
    func mark(_ tab:HonorTab,_ selection:[String:String])->OrchardMark?{
        let key=selection[tab.slot] ?? ""
        let choice=key.isEmpty && tab == .title ? automatic:key
        return out.first{$0.id==choice && $0.ok && $0.fits(tab)}
    }
    static func read(_ data:DeskRow)throws->HonorBook {
        // Only structured values are passed to the immutable, bundled rules. No UI or account APIs are exposed.
        guard let url=CottageCatalogue.directory?.appendingPathComponent("Collection.js"),
              let source=try? String(contentsOf:url,encoding:.utf8),let context=JSContext() else{throw RoomIssue.unavailable}
        context.evaluateScript(source)
        let payload=try JSONEncoder().encode(["ledger":DeskValue.map(data),"produce":.names(CottageCatalogue.names)])
        guard context.exception==nil,let entry=context.objectForKeyedSubscript("gallery"),
              let result=entry.call(withArguments:[String(decoding:payload,as:UTF8.self)])?.toString(),
              context.exception==nil else{throw RoomIssue.unavailable}
        return try JSONDecoder().decode(Self.self,from:Data(result.utf8))
    }
}
enum HonorTab:String,CaseIterable,Identifiable{
    case title="칭호",frame="테두리",nameplate="이름표",medals="배지"
    var id:Self{self}
    var slot:String{switch self{case .title:"title";case .frame:"frame";case .nameplate:"nameplate";case .medals:"medals"}}
    var bit:Int{switch self{case .title:1;case .frame:2;case .nameplate:4;case .medals:8}}
}

extension Cottage {
    var grape:Bool{personalStats.yes("grape")}
    mutating func recordCare(_ action:String,count:Int,day:String,perFood:Int,firstScore:Int){
        guard !hasPC else{return}
        if action=="water"{ personalStats["watered"] = .flag(true);return }
        let key=action=="pet" ? "petDates":"feedDates"
        var dates=personalStats.subtree(key).amounts
        dates[day,default:0]+=count
        personalStats[key] = .quantities(dates)
        if action=="feed" && level==1 && !grape && perFood>0 {
            let remaining=max(0,(CottageCatalogue.growth[1]*100-firstScore+perFood-1)/perFood)
            if (0..<min(count,remaining)).contains(where:{_ in Int.random(in:0..<100)==0}) { personalStats["grape"] = .flag(true) }
        }
    }
    static func tallySessions(_ data:CalixData,care:Set<String>)->DeskRow{
        let cal=StudyZone.calendar
        var active=[Int:Int](),reviews=[Int:Int](),weeks=[Int:(Int,Int)]()
        var labels=Set<String>(), cared=Set<Int>()
        for r in data.focusHistory where r.seconds>0 && r.seconds<=86400{
            let start=cal.startOfDay(for:r.started)
            let key=Int(floor(start.timeIntervalSince1970/86400.0))
            active[key,default:0]+=r.seconds
            if r.review == true{reviews[key,default:0]+=r.seconds}
            if let label=r.activity?.trimmed,!label.isEmpty{labels.insert(label.lowercased())}
            if care.contains(deskDate(start)){cared.insert(key)}
        }
        func streak(_ days:[Int],step:Int=1)->Int{
            var best=0,current=0,last:Int?
            for day in days.sorted(){
                current=last.map{day-$0==step}==true ? current+1:1
                last=day;best=max(best,current)
            }
            return best
        }
        for (day,seconds) in active{
            // UTC day index for midnight in Korea is one less than the local civil day index.
            let date=Date(timeIntervalSince1970:Double(day*86400+54000))
            let monday=day-(cal.component(.weekday,from:date)+5)%7
            let old=weeks[monday] ?? (0,0)
            weeks[monday]=(old.0+seconds,old.1+(seconds>=1800 ? 1:0))
        }
        let study=active.filter{$0.value>=600}.map(\.key)
        let long=active.filter{$0.value>=14400}.map(\.key)
        let total=active.values.reduce(0,+)
        let qualified=weeks.filter{$0.value.0>=12*3600 && $0.value.1>=3}.map(\.key)
        let trials:[DeskValue]=[(100,6,24),(200,9,42),(300,12,64)].map{days,hours,target in
            let count=weeks.values.filter{$0.0>=hours*3600 && $0.1>=3}.count
            return .map(["days":.whole(days),"hours":.whole(hours),"weeks":.whole(target),"longDays":.whole(long.count),
                    "qualifiedWeeks":.whole(count),"unlocked":.flag(long.count>=days || count>=target)])
        }
        let hyper=trials.filter{$0.object.yes("unlocked")}.count
        var row:[String:Int]=[
            "study_days":study.count,"review_days":reviews.values.filter{$0>=600}.count,"activities":labels.count,
            "focused_seconds":total,"best_day_seconds":active.values.max() ?? 0,"hyper_days":long.count,
            "deep_days":active.values.filter{$0>=21600}.count,"steady_days":active.values.filter{$0>=7200}.count,
            "longest_streak":streak(study),"longest_endurance_streak":streak(long),"longest_hyper_weeks":streak(qualified,step:7),
            "shared_days":cared.intersection(study).count,"hyper":hyper]
        row["checklist"]=data.tasks.filter{$0.done}.count
        row["terms"]=Set(data.visibleLessons.map(\.term)).count
        row["assignments"]=data.events.filter{$0.kind == .assignment && $0.done}.count
        row["videos"]=data.events.filter{$0.kind == .video && $0.done}.count
        row["rest_days"]=data.studyDesk?.restTotals.values.filter{$0>=60}.count ?? 0
        var result=row.mapValues(DeskValue.whole)
        result["trials"] = .list(trials)
        return result
    }
    func honors(_ data:CalixData,_ c:CottageCatalogue)->DeskRow{
        let desk=data.studyDesk ?? StudyDeskData()
        var r=hasPC ? desk.records.subtree("workshop")["ledger"].object:[:]
        if r.isEmpty{
            let feed=personalStats.subtree("feedDates").amounts,pet=personalStats.subtree("petDates").amounts
            r=Self.tallySessions(data,care:Set(feed.keys).union(pet.keys))
            r["meals"] = .whole(feed.values.reduce(0,+))
            r["pets"] = .whole(pet.values.reduce(0,+))
            r["pet_days"] = .whole(pet.count)
            r["biggest_meal_day"] = .whole(feed.values.max() ?? 0)
            r["watered"] = .flag(personalStats.yes("watered"))
            r["grape"] = .flag(grape)
            r["oath"] = .whole(level<20 ? 0:min(r.number("hyper"),[320,700,1200].filter{$0*3600<=r.number("focused_seconds")}.count))
        }
        let content=owned.compactMap{c.item($0)}
        let inventory=Set(finishes)
        r["interiors"] = .quantities(c.parts.mapValues{inventory.intersection($0).count})
        r["level"] = .whole(level)
        r["regions"] = .names(CottageCatalogue.regionKeys.filter{canVisit($0,in:c)})
        let sky=c.chapters.flatMap(\.destinations).filter{route>0 || canVisit($0.id,in:c)}
        r["destinations"] = .list(sky.map{x in .map(["name":.text(x.name),"title":.text(x.epithet),"chapter":.whole(x.chapter),"id":.text(x.id),"latin":.text(x.title)])})
        r["collection"] = .whole(owned.count)
        r["collectionSize"] = .whole(c.items.count)
        r["furniture"] = .whole(content.filter{!$0.gear}.count)
        r["equipment"] = .whole(content.filter{$0.gear}.count)
        r["craft"] = .whole(content.filter{$0.condition=="craft"}.count)
        r["finds"] = .whole(Set(content.filter{$0.condition=="space"}.map(\.target)).count)
        r["departure"] = .flag(seenDeparture || route>0 || secondary?.seenDeparture == true)
        let points=max(affinity,secondary?.affinity ?? 0)
        r["bond"] = .whole(points>0 ? c.ranks.filter{points>=$0}.count:0)
        r["route"] = .whole(route)
        r["relics"] = r["relics"] ?? .names(route>=7 ? ["lock","key"]:[])
        let books=[memories,secondary?.memories ?? [:]]
        let keys=books.flatMap{$0.subtree("tray").array.map{$0["id"].string}}
        r["memories"] = .names(Array(Set(r.subtree("memories").strings+keys)).sorted())
        let spring=books.map{$0.subtree("spring").object.number("done")}.max() ?? 0
        r["afterword"] = .whole(max(r.number("afterword"),spring))
        return r
    }
}

#if DEBUG
enum GalleryChecks{
    @MainActor static func test()throws{
        guard let c=CottageCatalogue.shared else{throw RoomIssue.unavailable}
        let first=try HonorBook.read(Cottage().honors(CalixData(),c))
        guard first.medals.count==33,first.out.contains(where:{$0.id=="growth/1" && $0.ok}),
              !first.out.contains(where:{$0.id=="afterlight" && $0.ok}) else{throw RoomIssue.item}
        var sample=CalixData(),game=Cottage()
        let d=Date(timeIntervalSince1970:1770134400)
        for day in 0..<175{
            sample.focusHistory.append(CalixFocusRecord(id:UUID(),started:d.addingTimeInterval(Double(day*86400)),seconds:6700,activity:"English",review:true))
        }
        game.level=30;game.route=8;game.growth=52000
        game.personalStats["grape"] = .flag(true)
        let stats=game.honors(sample,c),report=try HonorBook.read(stats)
        guard stats.number("longest_streak")==175,stats.number("hyper")==1,stats.number("oath")==1,report.medals.count==35,
              report.out.contains(where:{$0.id=="growth/grape"}),report.out.contains(where:{$0.id=="growth/30" && $0.fits(.frame)}),
              report.out.contains(where:{$0.id=="story/8"}),report.out.contains(where:{$0.id=="tide" && $0.ok}),
              report.out.filter({$0.id.hasPrefix("space/")}).count>=30,
              Set(report.out.map(\.id)).count==report.out.count else{throw RoomIssue.completed}
        var desk=StudyDeskData()
        desk.choose("frame","summit",linked:false)
        desk.choose("pet","grape",linked:true)
        guard desk.shareable.count==1,desk.regalia(linked:false)["frame"]=="summit",
              desk.regalia(linked:true)["pet"]=="grape",desk.regalia(linked:true)["frame"]==nil else{throw RoomIssue.expired}
        guard VistaEntry.all.allSatisfy({CottagePictures.fetch($0.filename,maxWidth:240) != nil}),
              CottagePictures.fetch("vista-grape.png") != nil else{throw RoomIssue.unavailable}
    }
}
#endif
