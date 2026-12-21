import Foundation
import UserNotifications

struct FocusSpan:Codable,Equatable {
    let start:Date
    let end:Date
    let rest:Bool
    var duration:TimeInterval{max(0,end.timeIntervalSince(start))}
}
struct FocusLabel:Codable,Hashable {
    var mode="open"
    var title=""
    var review=false
    var interval=10
    var minutes=25
    var activity:String{var result="";result.unicodeScalars.append(contentsOf:title.trimmed.unicodeScalars.prefix(160));return result}

    // Pomodoro and self-study share a subject. An assignment has its own draft.
    mutating func chooseMode(_ next: String, alternateTitle: inout String) {
        guard ["timer", "open", "task"].contains(next), mode != next else { return }
        if (mode == "task") != (next == "task") { swap(&title, &alternateTitle) }
        mode = next
    }
}
extension CalixFocus {
    enum Status:String,Codable {case active,paused,rest}
    var status:Status {mode ?? .active}
    var current:Date{changed ?? started}
    var currentRest:Date?{status == .rest ? current:nil}
    var endsAt:Date?{
        guard let seconds,status == .active else{return nil}
        return current.addingTimeInterval(max(0,Double(seconds)-completed(false)))
    }
    func completed(_ rest:Bool)->TimeInterval{
        (spans ?? []).reduce(0){$0+($1.rest==rest ? $1.duration:0)}
    }
    func elapsed(_ now:Date,rest:Bool=false)->Int{
        let running=(status == .active && !rest) || (status == .rest && rest)
        let count=completed(rest)+(running ? max(0,now.timeIntervalSince(current)):0)
        return min(!rest ? seconds ?? Int.max:Int.max,Int(count))
    }
    mutating func transition(_ next:Status,at date:Date) {
        guard next != status,date>=current else{return}
        if status != .paused {
            let end=min(date,endsAt ?? date)
            if end>current {
                if spans==nil{spans=[]}
                let span=FocusSpan(start:current,end:end,rest:status == .rest)
                spans?.append(span)
            }
        }
        changed=date;mode=next
    }
    struct Part {
        let date:Date
        var focus:TimeInterval=0
        var rest:TimeInterval=0
    }
    func segments(_ date:Date)->[Part]{
        var finished=self
        finished.transition(.paused,at:max(date,current))
        var parts=[String:Part]()
        let cal=StudyZone.calendar
        for span in finished.spans ?? [] {
            var cursor=span.start
            while cursor<span.end{
                let key=deskDate(cursor)
                guard let end=cal.dateInterval(of:.day,for:cursor)?.end,end>cursor else{break}
                let stop=min(end,span.end)
                let duration=stop.timeIntervalSince(cursor)
                var value=parts[key] ?? Part(date:cursor)
                if span.rest{value.rest+=duration}else{value.focus+=duration}
                parts[key]=value
                cursor=stop
            }
        }
        return parts.keys.sorted().compactMap{parts[$0]}
    }
    func record(into data:inout CalixData,at date:Date){
        guard data.focus?.id==id else{return}
        var studyResidue=0.0,timeOff=0.0
        var first=true
        var desk=data.studyDesk ?? StudyDeskData()
        for value in segments(date){
            let day=deskDate(value.date)
            let duration=Int(value.focus+studyResidue)
            studyResidue+=value.focus-Double(duration)
            if duration>0 {
                let local=first ? id:UUID()
                if !data.focusHistory.contains(where:{$0.id==local}){
                    data.focusHistory.append(CalixFocusRecord(id:local,started:value.date,seconds:min(86400,duration),
                        activity:task?.activity,review:task?.review))
                }
                first=false
            }
            let rest=Int(value.rest+timeOff)
            timeOff+=value.rest-Double(rest)
            if rest>0{
                let existing=desk.items("rest").filter{$0.field("day")==day}.reduce(0){$0+$1.number("seconds")}
                let base=desk.records.subtree("focus_rest").array.first{$0["day"].string==day}?.object.number("seconds") ?? 0
                let added=min(rest,86400-base-existing)
                if added>0{desk.save("rest",["id":.text(deskID()),"day":.text(day),"seconds":.whole(added)])}
            }
        }
        data.studyDesk=desk
        data.focus=nil
    }
    func clockLabel(_ date:Date)->String{
        let t=elapsed(date)
        return Self.label(seconds.map{max(0,$0-t)} ?? t)
    }
    static func label(_ seconds:Int)->String{
        seconds>=3600 ? String(format:"%d:%02d:%02d",seconds/3600,seconds/60%60,seconds%60):String(format:"%02d:%02d",seconds/60,seconds%60)
    }
}
extension StudyDeskData {
    var restTotals:[String:Int]{
        var daily=[String:Int]()
        for record in (records["focus_rest"]?.array.map(\.object) ?? [])+items("rest"){
            daily[record.field("day"),default:0]+=record.number("seconds")
        }
        return daily
    }
    var focusConfig:FocusLabel {
        var item=focusChoices ?? FocusLabel()
        if focusChoices==nil,let n=Int(records.field("focus_rest_alert")){item.interval=min(180,max(0,n))}
        return item
    }
}
extension CalixLibrary {
    func startFocus(seconds:Int?,task:FocusLabel?=nil) {
        guard desk.examStart==nil,data.focus==nil else{issue="진행 중인 학습을 먼저 종료하세요.";return}
        var focus=CalixFocus(seconds:seconds)
        focus.task=task ?? FocusLabel(mode:seconds==nil ? "open":"timer",interval:desk.focusConfig.interval)
        guard update({draft in
            draft.focus=focus
            if let task{
                var desk=draft.studyDesk ?? StudyDeskData()
                desk.focusChoices=task
                draft.studyDesk=desk
            }
        }) else{return}
        focusReminder()
    }
    func focusReminder(){
        let center=UNUserNotificationCenter.current()
        guard let focus=data.focus else{return}
        let token="calix.focus."+focus.id.uuidString
        center.removePendingNotificationRequests(withIdentifiers:[token])
        let gap=focus.task?.interval ?? 10
        let rest=focus.currentRest
        guard let deadline=focus.endsAt ?? rest?.addingTimeInterval(Double(gap)*60),
              (rest==nil || gap>0),deadline.timeIntervalSinceNow>1 else{return}
        let audible=data.preferences.notifySound
        Task{
            guard (try? await center.requestAuthorization(options:[.alert,.sound]))==true,
                  data.focus?.id==focus.id,data.focus?.status==focus.status,
                  data.focus?.current==focus.current,deadline.timeIntervalSinceNow>0 else{return}
            let note=UNMutableNotificationContent()
            note.title=rest==nil ? String(localized:"뽀모도로 완료",locale:Locale(identifier:data.preferences.language ?? "ko")):"휴식 \(gap)분 경과"
            if audible{note.sound = .default}
            let trigger=UNTimeIntervalNotificationTrigger(timeInterval:max(1,deadline.timeIntervalSinceNow),repeats:false)
            try? await center.add(UNNotificationRequest(identifier:token,content:note,trigger:trigger))
            if data.focus?.id != focus.id {center.removePendingNotificationRequests(withIdentifiers:[token])}
            else if data.focus?.current != focus.current{focusReminder()}
        }
    }
    func setFocusStatus(_ next:CalixFocus.Status,now:Date = .now) {
        guard let focus=data.focus else{return}
        if let end=focus.endsAt,end<=now{stopFocus(at:end);return}
        if update({$0.focus?.transition(next,at:now)}){focusReminder()}
    }
    func finishFocusIfNeeded(_ now:Date = .now){
        guard let end=data.focus?.endsAt,end<=now else{return}
        stopFocus(at:end)
    }
    func stopFocus(at date:Date = .now){
        guard let focus=data.focus else{return}
        update{focus.record(into:&$0,at:date)}
    }
}
#if DEBUG
enum SessionChecks {
    static func test()throws{
        var setup = FocusLabel(title: "통사론", review: true)
        var alternate = ""
        setup.chooseMode("timer", alternateTitle: &alternate)
        guard setup.title == "통사론" && setup.mode == "timer" else { throw ExchangeIssue.key }
        setup.chooseMode("task", alternateTitle: &alternate)
        guard setup.title.isEmpty else { throw ExchangeIssue.key }
        setup.title = "수형도 그리기"
        setup.chooseMode("open", alternateTitle: &alternate)
        guard setup.title == "통사론" else { throw ExchangeIssue.key }
        setup.chooseMode("task", alternateTitle: &alternate)
        guard setup.title == "수형도 그리기", setup.review else { throw ExchangeIssue.key }
        let start=Date(timeIntervalSince1970:15*3600-300)
        var f=CalixFocus(started:start,seconds:600)
        let stamp={ (s:Int) in start.addingTimeInterval(TimeInterval(s)) }
        f.task=FocusLabel(title:"진동",review:true)
        f.transition(.paused,at:stamp(180))
        guard f.endsAt==nil,f.elapsed(stamp(300))==180 else{throw ExchangeIssue.key}
        f.transition(.active,at:stamp(240))
        f.transition(.rest,at:stamp(420))
        f.transition(.active,at:stamp(540))
        guard f.endsAt==stamp(780),f.elapsed(stamp(900))==600,f.elapsed(stamp(900),rest:true)==120 else{throw ExchangeIssue.key}
        var data=CalixData()
        data.focus=f
        f.record(into:&data,at:stamp(900));f.record(into:&data,at:stamp(910))
        guard data.focusHistory.map(\.seconds)==[240,360],data.focusHistory.allSatisfy({$0.review==true && $0.activity=="진동"}),
              data.studyDesk?.restTotals["1970-01-02"]==120 else{throw ExchangeIssue.key}
        let old=try JSONDecoder().decode(CalixFocus.self,from:Data(#"{"id":"00000000-0000-0000-0000-000000000001","started":0,"seconds":60}"#.utf8))
        guard old.status == .active,old.endsAt==Date(timeIntervalSinceReferenceDate:60) else{throw ExchangeIssue.key}
    }
}
#endif
