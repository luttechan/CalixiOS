import Foundation

enum LifeLog {
    static func clock(_ time:String)->Bool {
        time.range(of:#"^([01][0-9]|2[0-3]):[0-5][0-9]$"#,options:.regularExpression) != nil
    }
    static func sleep(_ row:DeskRow)->String?{
        func minute(_ s:String)->Int?{
            guard clock(s),let a=Int(s.prefix(2)),let b=Int(s.suffix(2)) else{return nil}
            return a*60+b
        }
        guard let a=minute(row.field("bed")),let b=minute(row.field("wake")),a != b else{return nil}
        return deskTime(((b-a+1440)%1440)*60)
    }
    static func expected(_ med:DeskRow,day:String)->Bool {
        !med.yes("paused") && day>=med.field("start") && (med.field("until").isEmpty || day<=med.field("until"))
    }
    static func done(_ taken:[DeskValue],id:String,at:String)->DeskRow?{
        taken.first{$0["medicine"].string==id && $0["slot"].string==at}?.object
    }
    static func dose(_ row:DeskRow,med:DeskRow,time:String,state:String,at:String)->DeskRow?{
        let day=row.field("id"), id=med.field("id")
        guard expected(med,day:day),med["times"]?.array.contains(.text(time))==true else{return nil}
        var values=(row["doses"]?.array ?? []).filter{!($0["medicine"].string==id && $0["slot"].string==time)}
        if !state.isEmpty{
            guard values.count<256,["taken","skipped"].contains(state),at.isEmpty || clock(at) else{return nil}
            values.append(.map(["name":.text(med.field("name")),"medicine":.text(id),"slot":.text(time),
                "state":.text(state),"at":.text(state=="taken" ? at:""),"note":.text("")]))
        }
        return row.merging(["doses":.list(values)]){_,new in new}
    }
    static func reminders(_ desk:StudyDeskData,privateMode:Bool,now:Date,limit:Int=25)->[(Date,String,String)] {
        let meds=desk.items("medicine").filter{!$0.yes("paused")}
        guard !meds.isEmpty,limit>0 else{return []}
        let days=Dictionary(desk.items("day").map{($0.field("id"),$0["doses"]?.array ?? [])},uniquingKeysWith:{a,_ in a})
        let cal=StudyZone.calendar
        var alerts=[(Date,String,String)]()
        for med in meds {
            let id=med.field("id")
            let base=max(now,AuroraCodec.date(med.field("start")) ?? now)
            let name=med.yes("showName") && !privateMode ? med.field("name")+" 복용":"복약 시간"
            var count=0
            for offset in 0...(limit+1){
                guard let date=cal.date(byAdding:.day,value:offset,to:base) else{break}
                let day=deskDate(date)
                if !med.field("until").isEmpty && day>med.field("until"){break}
                guard expected(med,day:day) else{continue}
                for t in med["times"]?.array ?? []{
                    let time=t.string
                    guard clock(time),let h=Int(time.prefix(2)),let m=Int(time.suffix(2)),
                          let fire=cal.date(bySettingHour:h,minute:m,second:0,of:date),
                          fire.timeIntervalSince(now)>1,Int(fire.timeIntervalSince1970/60)>=med.number("active_from"),
                          done(days[day] ?? [],id:id,at:time)==nil else{continue}
                    alerts.append((fire,"dose-"+id+"-"+day+"-"+time,name))
                    count+=1
                }
                if count>=limit{break}
            }
        }
        return Array(alerts.sorted{$0.0==$1.0 ? $0.1<$1.1:$0.0<$1.0}.prefix(limit))
    }
    static func read(_ row:DeskRow,previous:DeskRow?,day:String)->DeskRow{
        var next=row
        var log=previous?["log"]?.object ?? [:]
        let page=row.number("page")
        var delta=page-(previous?.number("page") ?? page)
        if delta>0{log[day] = .whole(log.number(day)+delta)}
        if delta<0 {
            for date in log.keys.sorted(by:>) where delta<0{
                let used=min(log.number(date),-delta)
                let remaining=log.number(date)-used
                log[date] = remaining>0 ? .whole(remaining):nil
                delta+=used
            }
        }
        next["log"] = .map(log)
        next["readingDate"] = .text(day)
        next["updated"] = .text(day)
        let old=previous?.field("finished") ?? ""
        next["finished"] = .text(row.field("state")=="finished" ? (old.isEmpty ? day:old):"")
        if row.field("state") != "reading"{next["pinned"] = .flag(false)}
        return next
    }
}
extension StudyDeskData {
    mutating func plan(_ kind:String,_ row:DeskRow,delete:Bool=false,when day:String=deskDate(.now)) {
        var source=row
        let id=row.field("id")
        if kind=="book"{
            if delete {
                for q in items("quote") where q.field("book")==id{save("quote",q,delete:true)}
            }else{
                source=LifeLog.read(row,previous:items("book").first{$0.field("id")==id},day:day)
            }
        }
        if kind=="habit" && delete{
            for var daily in items("day") {
                if let checks=daily["checks"]?.array,checks.contains(.text(id)){
                    daily["checks"] = .list(checks.filter{$0 != .text(id)})
                    save("day",daily)
                }
            }
        }
        if !delete && ["book","goal"].contains(kind) && source.yes("pinned"){
            for var other in items(kind) where other.field("id") != id && other.yes("pinned") {
                other["pinned"] = .flag(false)
                save(kind,other)
            }
        }
        save(kind,source,delete:delete)
    }
}
#if DEBUG
enum PlannerChecks {
    static func test()throws{
        let date=deskDate(.now)
        let values:DeskRow=["carbs":.whole(2),"protein":.whole(3),"fat":.whole(10),"servings":.real(0.5)]
        let breakfast:DeskRow=["nutrition":.map(values)]
        let snack:DeskRow=["nutrition":.map(values.merging(["kcal":.whole(0)]){_,v in v})]
        let meals=DailyIntake([:])
        let first=meals.replacing([:],at:0,with:breakfast,state:1)
        let day=DailyIntake(first).replacing(first,at:3,with:snack,state:1)
        let summary=DailyIntake(day)
        guard summary.count==2,summary.estimated==1,summary.totals["kcal"]==55,summary.totals["protein"]==3,
              FoodValues.amount("1,250",grouped:true)==1250,FoodValues.amount("1,250")==1.25,
              FoodValues.amount("-1")==nil,FoodValues.amount("1.5555")==nil,
              FoodValues.rate(0,0,"50")==1228,FoodValues.rate(1,2,"70")==1407,
              LifeLog.sleep(["bed":.text("23:45"),"wake":.text("07:20")])==deskTime(27300) else{throw ExchangeIssue.key}
        var desk=StudyDeskData()
        let med:DeskRow=["id":.text("z"),"name":.text("예시"),"showName":.flag(true),"times":.list([.text("09:00"),.text("14:00")]),"start":.text(date),"until":.text(date)]
        let base=StudyZone.calendar.startOfDay(for:.now)
        desk.plan("medicine",med)
        let alerts=LifeLog.reminders(desk,privateMode:true,now:base)
        guard alerts.count==2,alerts[0].2=="복약 시간",let taken=LifeLog.dose(["id":.text(date)],med:med,time:"09:00",state:"taken",at:"08:44"),
              let skipped=LifeLog.dose(taken,med:med,time:"09:00",state:"skipped",at:"08:44"),skipped["doses"]?.array.count==1,
              skipped["doses"]?.array.first?["at"].string=="" else{throw ExchangeIssue.key}
        desk.save("day",taken)
        guard LifeLog.reminders(desk,privateMode:false,now:base).count==1 else{throw ExchangeIssue.key}
        var book:DeskRow=["id":.text("book"),"page":.whole(10)]
        desk.plan("book",book);book["page"] = .whole(35);desk.plan("book",book)
        book["page"] = .whole(21);desk.plan("book",book)
        guard desk.items("book").first?["log"]?.object.number(date)==11 else{throw ExchangeIssue.key}
        desk.plan("quote",["id":.text("spot"),"book":.text("book")])
        desk.plan("book",book,delete:true)
        guard desk.items("quote").isEmpty,desk.items("book").isEmpty else{throw ExchangeIssue.key}
    }
    static func fixture(_ desk:inout StudyDeskData){
        let day=deskDate(.now)
        let morning:DeskRow=["menu":.text("블루베리 그릭요거트"),"at":.text("08:10"),"nutrition":.map(["kcal":.whole(318),"carbs":.whole(42),"protein":.whole(24),"fat":.whole(6)])]
        let lunch:DeskRow=["menu":.text("닭가슴살 샌드위치"),"at":.text("12:35"),"nutrition":.map(["kcal":.whole(440),"carbs":.whole(52),"protein":.whole(31),"fat":.whole(12)])]
        desk.save("day",["id":.text(day),"oneLine":.text("도서관 창가에서 읽은 첫 장"),"bed":.text("23:20"),"wake":.text("06:50"),"mood":.whole(4),"water":.whole(3),
                "foods":.list([.map(morning),.map(lunch),.map([:])]),"meals":.list([.whole(1),.whole(1),.whole(0)])])
        desk.save("medicine",["id":.text("med"),"name":.text("비타민"),"start":.text(day),"times":.list([.text("08:00"),.text("19:00")])])
    }
}
#endif
