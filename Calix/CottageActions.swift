import SwiftUI

struct RoomChange {
    var action:String
    var item:DeskValue
    init(_ action:String,_ item:DeskValue = .null){self.action=action;self.item=item}
    init(_ action:String,_ id:String){self.init(action,.text(id))}
    static func place(_ slot:String,_ x:Int,_ y:Int)->Self {
        let range=["desk":(-21,22,14),"wall":(-22,18,14),"floor":(-22,15,13),"rug":(-22,22,10)][slot] ?? (-22,22,14)
        return Self("layout",.map(["slot":.text(slot),"offset":.list([.whole(min(range.1,max(range.0,x))),.whole(min(range.2,max(-range.2,y)))])]))
    }
}
extension Cottage {
    static func practice(_ totals:[String:Int],through today:String)->(earned:Int,today:Int,days:Int){
        var earned=0,current=0,weeks=[Int:Int]()
        let cal=StudyZone.calendar
        func week(_ key:String)->Int? {
            let values=key.split(separator:"-").compactMap{Int($0)}
            guard values.count==3,let date=cal.date(from:DateComponents(year:values[0],month:values[1],day:values[2])) else{return nil}
            let offset=(cal.component(.weekday,from:date)+5)%7
            return Int(date.timeIntervalSince1970)-offset*86400
        }
        for (date,seconds) in totals where date<=today && seconds>=600{
            let daily=8+(seconds>=1800 ? 12:0)+(seconds>=3600 ? 20:0)
            earned+=daily
            if date==today{current=daily}
            if seconds>=1800,let key=week(date){weeks[key,default:0]+=1}
        }
        for days in weeks.values where days>=3 {earned+=days>=5 ? 100:30}
        return (earned,current,week(today).flatMap{weeks[$0]} ?? 0)
    }
    mutating func awardFocus(_ sessions:[CalixFocusRecord],_ c:CottageCatalogue) {
        guard !hasPC else{return}
        var totals=[String:Int]()
        var total=0
        let today=deskDate(.now)
        for record in sessions where (1...86400).contains(record.seconds) {
            total+=record.seconds
            totals[deskDate(record.started),default:0]+=record.seconds
            if record.seconds<1800 || counted.contains(record.id) {continue}
            if let site=c.bySite[mine] {
                var random=RoomRoll(record.id.uuidString)
                for m in site.materials {
                    for _ in 0..<(record.seconds/1800) {
                        let count=siteMisses[m.id] ?? 0
                        if count+1>=m.cap || random.below(100)<m.chance {minerals[m.id,default:0]+=1;siteMisses[m.id]=0}
                        else {siteMisses[m.id]=count+1}
                    }
                }
                counted.insert(record.id)
            }
        }
        let practice=Self.practice(totals,through:today)
        let old=personalStats.number("practicePaid")
        let practiceDelta=max(0,practice.earned-old)
        personalStats["practiceToday"] = .whole(practice.today)
        personalStats["practiceDays"] = .whole(practice.days)
        let units=total/600
        let credited=totalCredited/600
        func studyScore(_ n:Int)->Int {
            let ramp=min(6000,n)
            return n*100+ramp*ramp*75/12000+(n-ramp)*75
        }
        if total>=totalCredited {
            points+=units-credited
            boxes+=total/1800-totalCredited/1800
            let score=personalStats.number("score")+studyScore(units)-studyScore(credited)+practiceDelta*100
            personalStats["practicePaid"] = .whole(old+practiceDelta)
            personalStats["score"] = .whole(score)
            growth=score/100
            totalCredited=total
        }
        due=1800-totalCredited%1800
        stats["days"] = .whole(totals.values.filter{$0>=600}.count)
        stats["fruit"] = .whole(level)
        stats["bond"] = .whole(c.ranks.filter{max(affinity,secondary?.affinity ?? 0)>=$0}.count)
        if personalStats.field("today") != today {
            personalStats["today"] = .text(today)
            personalStats["watered_today"] = .flag(false)
            personalStats["pets_left"] = .whole(3)
            if !personalStats.yes("free"){points+=1}
            personalStats["free"] = .flag(true)
        }
        personalStats["todaySeconds"] = .whole(totals[today] ?? 0)
        updateTray(c)
    }
    mutating func updateTray(_ c:CottageCatalogue){
        if hasPC {return}
        let milestones:[(String,Int,Int)]=[("pencil",1,1),("cup",stats.number("days"),1),("umbrella",stats.number("days"),3),("jar",personalStats.number("care"),3),("ticket",stats.number("days"),7),("tape",owned.count,12),("lamp",room.pieces.count,4),("parcel",stats.number("bond"),2),("blossom",stats.number("bond"),3),("watch",stats.number("days"),30),("letter",stats.number("bond"),4),("camera",stats.number("bond"),5),("telescope",seenDeparture ? 1:0,1),("radio",owned.filter{c.item($0)?.condition=="space"}.count,5)]
        let existing=memories.subtree("tray").array.map{$0["id"].string}
        memories["tray"] = .list(milestones.compactMap{key,count,goal in
            count>=goal || existing.contains(key) ? .map(["id":.text(key)]):nil
        })
    }
    mutating func localCare(_ command:String,_ count:Int,c:CottageCatalogue)throws {
        let base:Int
        switch command {
        case "feed":
            guard count>=1,points>=count else{throw RoomIssue.amount}
            base=200;points-=count
            personalStats["free"] = .flag(false)
        case "water":
            guard !personalStats.yes("watered_today") else {throw RoomIssue.reached}
            base=400;personalStats["watered_today"] = .flag(true)
        case "pet":
            let left=personalStats.number("pets_left")
            guard left>0 else {throw RoomIssue.reached}
            base=200;personalStats["pets_left"] = .whole(left-1)
        default:throw RoomIssue.item
        }
        let amount=(base+base*Int((bonus(c)*2).rounded())/200)*count
        recordCare(command,count:count,day:deskDate(.now),perFood:amount/max(1,count),firstScore:personalStats.number("score"))
        let score=personalStats.number("score")+amount
        personalStats["score"] = .whole(score)
        growth=score/100
        personalStats["care"] = .whole(personalStats.number("care")+1)
        if command=="feed" {
            let penalty=Int(((Double(personalStats.field("growth_penalty")) ?? 0)*100).rounded())
            let rank=CottageCatalogue.growth.prefix(while:{$0*100<=displayScore+penalty}).count
            level=max(level,min(level<20 ? 20:30,rank))
            stats["fruit"] = .whole(level)
        }
    }
    mutating func command(_ change:RoomChange,c:CottageCatalogue,day:String) throws -> (DeskRow,RoomPrize?) {
        let action=change.action,item=change.item,key=item.string
        var random=RoomRoll(roll)
        var request:DeskRow=["id":.text(deskID()),"action":.text(action),"item":item,"who":.text(who),"version":.whole(1),"day":.text(day),"turn":.text(roll),"sequence":.whole(serial+1)]
        var prize:RoomPrize?
        switch action {
        case "name":
            guard !key.trimmed.isEmpty,key==key.trimmed,key.unicodeScalars.count<=28,!key.unicodeScalars.contains(where:CharacterSet.controlCharacters.contains) else{throw RoomIssue.title}
            request["before"] = .text(name)
            if !name.isEmpty && key != name {guard tickets>0 else {throw RoomIssue.sold};tickets-=1}
            name=key
        case "open","open_ten","open_all":
            let n=action=="open" ? 1:action=="open_ten" ? 10:boxes
            request["item"] = .map(["boxes":.whole(boxes),"revision":.whole(fusionRev)])
            let won=try unseal(n,c,&random)
            request["expect"] = .map(won.report);prize=won
        case "equip","clear":
            guard let thing=c.item(key),owned.contains(key) else{throw RoomIssue.item}
            let part=thing.slot
            if action=="clear" && equipped(part) != key {throw RoomIssue.expired}
            if thing.gear {gear[part]=action=="equip" ? key:nil}
            else {
                room.pieces[part]=action=="equip" ? key:nil
                if action=="clear" {room.offsets[part]=nil}
            }
        case "arrange":
            for (slot,value) in item.object {
                guard let piece=c.item(value.string),!piece.gear,piece.slot==slot,owned.contains(piece.id) else{throw RoomIssue.item}
            }
            room.pieces=item.object.mapValues(\.string)
        case "lighting":
            guard ["day","night","dusk"].contains(key) else{throw RoomIssue.item}
            room.lighting=key
        case "wallpaper":
            guard CottageCatalogue.wallpapers.contains(key) else{throw RoomIssue.item}
            room.wallpaper=key;room.finish["paper"]=nil;fusionRev+=1
        case "interior":
            let slot=c.parts[key] != nil ? key:c.parts.first{$0.value.contains(key)}?.key
            guard let slot,slot==key || finishes.contains(key) else{throw RoomIssue.item}
            if slot=="structure",room.plan != nil {room.plan?["frame"]=slot==key ? nil:.text(key)}
            else {room.finish[slot]=slot==key ? nil:key}
            fusionRev+=1
        case "layout":
            let slot=item["slot"].string,offset=item["offset"].integers
            guard offset.count==2,room.pieces[slot] != nil,(-22...22).contains(offset[0]),(-14...14).contains(offset[1]) else{throw RoomIssue.item}
            room.offsets[slot]=offset
        case "layout_reset":room.offsets.removeAll()
        case "remodel":
            let plan=item["after"].object
            guard (room.plan ?? [:])==item["before"].object else{throw RoomIssue.expired}
            if plan.isEmpty {room.plan=nil}
            else {
                let ownedParts=Set(c.starters+components)
                guard !plan.field("plan").isEmpty else{throw RoomIssue.item}
                for (slot,id) in plan {
                    if let kind=c.slotsBuild[slot] {
                        guard ownedParts.contains(id.string),id.string.hasPrefix(kind+"-") else{throw RoomIssue.item}
                    } else if let bounds=c.limits[slot],bounds.count==2 {
                        guard case .whole(let n)=id,(bounds[0]...bounds[1]).contains(n) else {throw RoomIssue.item}
                    } else if slot=="frame" {guard finishes.contains(id.string) else{throw RoomIssue.item}}
                    else if slot=="palette" {guard c.palettes.contains(id.string) else{throw RoomIssue.item}}
                    else if slot != "reverse" {throw RoomIssue.item}
                }
                room.plan=plan
            }
            fusionRev+=1
        case "save_preset","apply_preset","remove_preset":
            guard ["1","2","3"].contains(key) else{throw RoomIssue.item}
            if action=="save_preset" {presets[key]=room}
            if action=="apply_preset" {guard let saved=presets[key] else{throw RoomIssue.item};room=saved}
            if action=="remove_preset" {presets[key]=nil}
            fusionRev+=1
        case "region","space","star_site":
            let place=action=="star_site" ? item["id"].string:key
            guard canVisit(place,in:c) else{throw RoomIssue.region}
            if action=="region" {region=place;sky=""}
            if action=="space" {sky=place}
            if action=="star_site" {request["item"] = .map(["id":.text(place),"rev":.whole(mineRev)])}
            if personalStats.field("mineSet") != place {mineRev+=1}
            personalStats["mineSet"] = .text(place);mine=place
        case "background":
            let final=JourneyTitle.key.firstIndex(of:key)
            guard key.isEmpty || (canVisit(key,in:c) && c.bySky[key] != nil) || (final ?? 10)<route || (key=="first-sky" && route>=4) else{throw RoomIssue.region}
            background=key
        case "space_departure":seenDeparture=true
        case "fuse":
            var recipe=item.object
            recipe["revision"] = .whole(fusionRev)
            request["item"] = .map(recipe)
            let won=try fuse(item["ids"].strings,theme:item["theme"].string,c:c,random:&random)
            request["expect"] = .map(["kind":.text(won.result),"item":.text(won.items.first ?? "")]);prize=won
        case "star_up":
            var intent=item.object
            let id=item["id"].string
            intent["rev"] = .whole(mineRev);intent["star"] = .whole((levels[id] ?? 0)+1)
            request["item"] = .map(intent)
            let result=try upgrade(id,sub:item["substitute"].string,c:c,random:&random)
            request["expect"] = .map(result)
            var receipt=RoomPrize();receipt.items=[id];receipt.result=result.yes("win") ? "upgrade":"retry";prize=receipt
        case "pin","read_page":
            guard key.isEmpty || memories.subtree("tray").array.contains(where:{$0["id"].string==key}) else{throw RoomIssue.item}
            if action=="pin"{memories["pin"]=item}
            else {memories["seen"] = .names(memories.subtree("seen").strings+[key])}
        case "bond":
            if bondDay != day {bondDay=day;used=[];studied=personalStats.field("claimedDay")==day}
            let act=item["action"].string
            guard let earned=["greet":2,"walk":3,"gift":2,"study":4][act],!used.contains(act),affinity<(c.ranks.last ?? 185) else {throw RoomIssue.reached}
            if act=="study" {guard !studied,personalStats.number("todaySeconds")>=600 else{throw RoomIssue.bond};studied=true;personalStats["claimedDay"] = .text(day)}
            else {used.append(act)}
            let extra=act=="gift" && item["gift"].string==(who=="clone" ? "ribbon":"chocolate")
            affinity=min(c.ranks.last ?? 185,affinity+earned+(extra ? 1:0))
            stats["bond"] = .whole(max(stats.number("bond"),c.ranks.filter{affinity>=$0}.count))
        case "world_end":
            let i=item.object.number("stage")
            guard eligible(i) else {throw RoomIssue.region}
            if i==6 {
                let keys=item["stops"].strings
                guard keys.count==3,Set(keys).count==3,keys.allSatisfy({c.bySky[$0] != nil}) else{throw RoomIssue.region}
                routeState["stops"] = .names(keys)
            }
            route+=1;routeState["done"] = .whole(route);routeState["recorded"] = .whole(route)
        case "spring":
            guard let state=memories["spring"]?.object,!state.isEmpty else {throw RoomIssue.region}
            let done=state.number("done")
            guard (0..<3).contains(done),item.object.number("chapter")==done,state.number("days") >= [0,1,3][done],done != 0 || state.subtree("stops").strings.contains(item["stop"].string) else{throw RoomIssue.region}
            var updated=state;updated["done"] = .whole(done+1)
            if done==0 {updated["stop"]=item["stop"];updated["days"] = .whole(0)}
            memories["spring"] = .map(updated)
            let newID=["stamp","negative","frame"][done]
            memories["tray"] = .list(memories.subtree("tray").array+[.map(["id":.text(newID)])])
        default:throw RoomIssue.item
        }
        updateTray(c)
        serial+=1;roll=random.next
        return (request,prize)
    }
}
extension StudyDeskData {
    mutating func receiveCottage(_ snapshot:DeskRow) {
        guard var updated=Cottage(snapshot),let c=CottageCatalogue.shared else {connectedRoom=nil;return}
        updated.loadSecondary(snapshot)
        let visible=companionID ?? updated.who
        let queue=edits.filter{$0.value.kind=="room" || $0.value.kind=="care"}.sorted{a,b in
            let first=Int(a.value.value?.field("sequence") ?? "") ?? Int.max
            let second=Int(b.value.value?.field("sequence") ?? "") ?? Int.max
            return first==second ? a.key<b.key:first<second
        }
        for (key,entry) in queue {
            guard let row=entry.value else{continue}
            var draft=updated
            draft.select(row.field("who"))
            if entry.kind=="care"{
                let qty=row.number("count")
                guard (1...1_000_000).contains(qty),
                      (row.field("action")=="feed" || qty==1),
                      (try? draft.localCare(row.field("action"),qty,c:c)) != nil else {
                    conflicts[key]=entry;edits[key]=nil;continue
                }
                draft.serial=max(updated.serial+1,row.number("sequence"))
                updated=draft
                continue
            }
            guard draft.who==row.field("who"),draft.roll==row.field("turn"),
                  let replay=try? draft.command(RoomChange(row.field("action"),row.subtree("item")),c:c,day:row.field("day")),
                  replay.0["expect"]==row["expect"] else {
                conflicts[key]=entry;edits[key]=nil;continue
            }
            draft.serial=row.number("sequence")
            updated=draft
        }
        updated.select(visible)
        connectedRoom=updated
    }
}
@MainActor @Observable final class CottageStore {
    let library:CalixLibrary
    let catalog:CottageCatalogue
    var state:Cottage
    var issue=""
    var lastPrize:RoomPrize?
    var haptic=0
    var localOnly: Bool { library.desk.deviceOrchardActive == true }
    var reaction=FriendBeat()
    var selectedFood=0
    var ledger:DeskRow=[:]
    var honors:HonorBook?
    func readHonors(){
        let next=state.honors(library.data,catalog)
        if next==ledger && honors != nil{return}
        ledger=next;honors=try? HonorBook.read(next)
    }
    var selectedPet:String{
        if let key=library.desk.regalia(linked:state.hasPC)["pet"]{return key}
        return library.desk.favoriteFruit.map{String($0)} ?? ""
    }
    var visibleGrape:Bool{ state.grape && (selectedPet=="grape" || (selectedPet.isEmpty && state.level==1)) }
    var activeTier:Int {
        if visibleGrape{return 0}
        let chosen=Int(selectedPet) ?? -1
        return chosen>=0 && chosen<state.level ? chosen:state.level-1
    }
    var preview:FurnishedRoom?
    var current:FurnishedRoom {preview ?? state.room}
    var local:Bool{!state.hasPC}
    var pending:Int {library.desk.edits.values.filter{$0.kind=="room" || $0.kind=="care"}.count}
    var day:String{deskDate(.now)}
    init(_ library:CalixLibrary,_ catalog:CottageCatalogue) {
        self.library=library;self.catalog=catalog;self.state=Cottage()
        refresh()
    }
    func refresh() {
        let desk=library.desk
        let linked=localOnly ? nil:desk.connectedRoom ?? Cottage(desk.records)
        var input=linked ?? desk.localRoom ?? Cottage()
        if input.hasPC {
            // The linked orchard still needs the PC pack or the original credential.
            let wantsGana=(desk.companionID ?? input.who)=="gana"
            let hasPack=desk.records.subtree("workshop")["who"].string=="gana"
            input.select(wantsGana && (hasPack || AssistantPass.resident() != nil) ? "gana":"clone")
        } else {
            let previousDay=input.personalStats.field("today")
            let previousBonus=input.personalStats.number("practicePaid")
            input.awardFocus(library.data.focusHistory,catalog)
            if previousDay != day || previousBonus != input.personalStats.number("practicePaid") || input.totalCredited != library.desk.localRoom?.totalCredited {
                library.revise{$0.localRoom=input}
            }
        }
        #if DEBUG
        if let shot=CalixScreenshot.page,["cottage","atelier","cottage-map","loot","interior","souvenir","forge","craft","garden","cocoa","closet","vista","medals"].contains(shot),input.name.isEmpty {input=CottageChecks.display(catalog)
            if shot=="cocoa" {input.select(desk.iPhoneCompanion);input.name="코코아 다락방";input.room.plan=nil}
        }
        #endif
        if state.who != input.who || state.hasPC != input.hasPC {
            preview=nil
            lastPrize=nil
            issue=""
            reaction=FriendBeat()
        }
        state=input
        readHonors()
    }
    @discardableResult func send(_ change:RoomChange)->Bool {
        do {
            guard !state.hasPC || pending<2500 else{throw RoomIssue.full}
            var draft=state
            let command=try draft.command(change,c:catalog,day:day)
            var row=command.0
            let prize=command.1
            if draft.who=="gana" && draft.hasPC, let ticket=AssistantPass.receipt(row) {row["castTicket"]=ticket}
            guard library.revise({desk in
                if draft.hasPC {desk.connectedRoom=draft;desk.save("room",row)}
                else {desk.localRoom=draft}
            }) else{throw RoomIssue.save}
            state=draft;preview=nil
            if let prize{lastPrize=prize}
            if change.action=="bond" { reaction=FriendBeat(action:change.item["action"].string,variant:["ribbon","chocolate","bookmark"].firstIndex(of:change.item["gift"].string) ?? 0) }
            haptic+=1
            return true
        } catch {issue=error.localizedDescription;return false}
    }
    @discardableResult func care(_ action:String,count:Int=1)->Bool {
        do {
            var draft=state
            guard !draft.hasPC || pending<2500 else{throw RoomIssue.full}
            guard (1...1_000_000).contains(count),action=="feed" || count==1 else{throw RoomIssue.amount}
            try draft.localCare(action,count,c:catalog)
            if draft.hasPC{draft.serial+=1}
            guard library.revise({desk in
                if draft.hasPC {
                    desk.connectedRoom=draft
                    desk.save("care",["id":.text(deskID()),"action":.text(action),"count":.whole(count),"day":.text(day),"who":.text(draft.who),"sequence":.whole(draft.serial)])
                } else {desk.localRoom=draft}
            }) else{throw RoomIssue.save}
            state=draft;readHonors();haptic+=1;reaction=FriendBeat(action:action,variant:selectedFood);return true
        } catch {issue=error.localizedDescription;return false}
    }
}
