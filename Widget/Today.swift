import SwiftUI
import WidgetKit

private struct Summary: TimelineEntry {
    let date: Date
    var seconds = 0
    var tasks = 0
    var events = 0
    var end: Date?
    var start: Date?
    var elapsed: Int?
    var resting = false
    var caption:String{
        if end != nil{return "남은 시간"}
        if start != nil{return resting ? "잠시 휴식":"집중 중"}
        return elapsed == nil ? "오늘 집중":"일시정지"
    }
    var visible = false
}
private struct Provider: TimelineProvider {
    func placeholder(in context: Context) -> Summary { Summary(date:.now,seconds:5400,tasks:3,events:2,visible:true) }
    func getSnapshot(in context: Context, completion: @escaping (Summary)->Void) {
        completion(context.isPreview ? placeholder(in:context) : current())
    }
    func getTimeline(in context: Context, completion: @escaping (Timeline<Summary>)->Void) {
        let entry = current()
        let tomorrow = Calendar.current.dateInterval(of:.day,for:Date())?.end ?? Date().addingTimeInterval(86400)
        let target = min(entry.end ?? tomorrow,tomorrow)
        completion(Timeline(entries:[entry],policy:.after(max(Date().addingTimeInterval(60),target))))
    }
    private func current() -> Summary {
        var entry = Summary(date:.now)
        guard let file = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier:"group.io.github.luttechan.calix.ios")?.appendingPathComponent("today.json"),
              let bytes = try? Data(contentsOf:file), let summary = try? JSONDecoder().decode([String:Int].self,from:bytes),
              let saved = summary["updated"],Calendar.current.isDateInToday(Date(timeIntervalSince1970:Double(saved))) else {return entry}
        entry.visible = true
        entry.seconds = summary["seconds"] ?? 0
        entry.tasks = summary["tasks"] ?? 0
        entry.events = summary["events"] ?? 0
        if let pause=summary["paused"]{entry.elapsed=pause}
        if let start=summary["started"] ?? summary["rest"]{
            entry.start=Date(timeIntervalSince1970:Double(start))
            entry.resting=summary["rest"] != nil
        }
        if let end = summary["end"],Double(end)>Date().timeIntervalSince1970 {entry.end = Date(timeIntervalSince1970:Double(end))}
        return entry
    }
}
private struct TodayView:View {
    @Environment(\.widgetFamily) private var family
    let entry:Summary
    private let mint = Color(red:0.60,green:0.94,blue:0.83)
    private var duration:String {String(format:"%d:%02d",entry.seconds/3600,entry.seconds%3600/60)}
    @ViewBuilder private var clock:some View {
        if let end = entry.end {
            Text(timerInterval:entry.date...end,countsDown:true).monospacedDigit()
        } else if let start=entry.start{
            Text(start,style:.timer).monospacedDigit()
        } else if let seconds=entry.elapsed{
            Text(String(format:"%02d:%02d",seconds/60,seconds%60)).monospacedDigit()
        } else {Text(duration).monospacedDigit()}
    }
    var body: some View {
        Group {
            if !entry.visible {
                Label("Calix",systemImage:"moon.stars.fill").font(.headline)
            } else if family == .accessoryCircular {
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing:0){ Image(systemName:"timer");clock.font(.caption2) }.minimumScaleFactor(0.6)
                }
            } else if family == .accessoryRectangular {
                VStack(alignment:.leading) {
                    Text(entry.caption).font(.caption)
                    clock.font(.headline)
                    Text("일정 \(entry.events)  할 일 \(entry.tasks)").font(.caption)
                }
            } else {
                HStack(spacing:16) {
                    VStack(alignment:.leading,spacing:6) {
                        HStack {
                            Image(systemName:"moon.stars.fill").foregroundStyle(mint)
                            Text("Calix").font(.system(.subheadline,design:.rounded).bold())
                            Spacer()
                            Text(entry.date,format:.dateTime.weekday()).font(.caption)
                        }
                        Spacer()
                        Text(entry.caption).font(.caption).foregroundStyle(.white.opacity(0.75))
                        clock.font(.system(size:32,weight:.bold,design:.rounded)).lineLimit(1).minimumScaleFactor(0.55)
                        if family == .systemSmall {
                            Text("일정 \(entry.events)   할 일 \(entry.tasks)").font(.caption2.weight(.medium)).foregroundStyle(mint)
                        }
                    }
                    if family == .systemMedium {
                        VStack(spacing:8) {
                            Link(destination:URL(string:"calix-vesper://open/planner")!) {
                                HStack { Label("계획",systemImage:"book.pages"); Spacer(); Text("\(entry.tasks)") }
                            }
                            Divider().overlay(.white.opacity(0.18))
                            Link(destination:URL(string:"calix-vesper://open/calendar")!) {
                                HStack { Label("일정",systemImage:"calendar"); Spacer(); Text("\(entry.events)") }
                            }
                        }.font(.subheadline.weight(.medium)).padding(12)
                        .background(.white.opacity(0.09),in:RoundedRectangle(cornerRadius:18))
                    }
                }.foregroundStyle(.white)
            }
        }.privacySensitive().widgetURL(URL(string:"calix-vesper://open/study"))
        .containerBackground(for:.widget) {
            LinearGradient(colors:[Color(red:0.07,green:0.10,blue:0.16),Color(red:0.11,green:0.19,blue:0.26)],startPoint:.topLeading,endPoint:.bottomTrailing)
        }
    }
}
@main
struct TodayWidget:Widget {
    var body:some WidgetConfiguration {
        StaticConfiguration(kind:"CalixToday",provider:Provider()){ entry in TodayView(entry:entry) }
        .configurationDisplayName("오늘의 캘릭스")
        .description("집중 시간, 남은 시간, 오늘의 일정과 할 일")
        .supportedFamilies([.systemSmall,.systemMedium,.accessoryRectangular,.accessoryCircular])
    }
}
