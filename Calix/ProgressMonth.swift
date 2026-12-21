import SwiftUI

struct ProgressMonth:View {
    let library:CalixLibrary
    @State private var date=Date.now
    @State private var metric=0
    @Environment(\.vesperTheme) private var theme
    private let cal=StudyZone.calendar
    private var month:Date{cal.dateInterval(of:.month,for:date)?.start ?? date}
    private var day:String{deskDate(date)}
    private var daily:DeskRow{library.desk.items("day").first{$0.field("id")==day} ?? [:]}
    private func move(_ steps:Int){if let next=cal.date(byAdding:.month,value:steps,to:month){date=next}}
    private var counts:[String:Int]{
        let desk=library.desk
        switch metric{
        case 1:
            let records=desk.records["focus_activities"]?.array.map(\.object) ?? []
            return Dictionary(grouping:records.filter{$0.number("review")==1}){$0.field("day")}.mapValues{list in list.reduce(0){$0+$1.number("seconds")}}
        case 2:
            var pages=[String:Int]()
            for book in desk.items("book"){
                for (date,n) in book["log"]?.object ?? [:]{pages[date,default:0]+=Int(n.string) ?? 0}
            }
            return pages
        case 3:
            return Dictionary(grouping:desk.items("block").filter{$0.yes("done")}){$0.field("day")}.mapValues{$0.count}
        default:
            return Dictionary(grouping:library.data.focusHistory){deskDate($0.started)}.mapValues{list in list.reduce(0){$0+$1.seconds}}
        }
    }
    private func label(_ n:Int)->String{metric<2 ? deskTime(n):"\(n)"+(metric==2 ? "쪽":"건")}
    private func boxes(_ data:[String:Int],_ start:Date,_ n:Int)->some View{
        let width=Array(repeating:GridItem(.flexible(),spacing:5),count:7)
        let offset=(cal.component(.weekday,from:start)+5)%7
        let dates=(0..<n).compactMap{cal.date(byAdding:.day,value:$0,to:start)}
        let peak=max(1,dates.map{data[deskDate($0)] ?? 0}.max() ?? 1)
        return LazyVGrid(columns:width,spacing:6){
            ForEach(0..<7,id:\.self){i in Text(["월","화","수","목","금","토","일"][i]).font(.caption).foregroundStyle(.secondary)}
            ForEach(0..<offset,id:\.self){_ in Color.clear.frame(height:24)}
            ForEach(Array(dates.enumerated()),id:\.element){i,d in
                let key=deskDate(d)
                let amount=data[key] ?? 0
                let ratio=min(1,max(0,Double(amount)/Double(peak)))
                let intensity=amount<=0 ? 0.06:0.20+0.74*sqrt(ratio)
                Button{date=d}label:{
                    Text(String(i+1)).lineLimit(1).minimumScaleFactor(0.65).font(.system(.footnote,design:.rounded,weight:.medium))
                        .monospacedDigit().foregroundStyle(intensity>0.62 ? Color.black:Color.primary)
                        .frame(maxWidth:.infinity,minHeight:36)
                        .background(Color.mint.opacity(intensity),in:RoundedRectangle(cornerRadius:8))
                        .overlay(alignment:.bottom){if !(library.data.studyPrints?[key]?.isEmpty ?? true){Circle().fill(Color.orange).frame(width:4,height:4).padding(.bottom,3)}}
                        .overlay{if key==day{RoundedRectangle(cornerRadius:8).strokeBorder(Color.primary,lineWidth:1.6)}}
                }.buttonStyle(.plain).accessibilityLabel("\(i+1)일, "+label(amount))
                    .accessibilityAddTraits(day==key ? .isSelected:[])
                    .disabled(key>deskDate(.now))
            }
        }
    }
    private var report:some View{
        let byDay=counts
        let n=cal.range(of:.day,in:.month,for:month)?.count ?? 30
        let prefix=String(deskDate(month).prefix(7))
        let values=byDay.filter{$0.key.hasPrefix(prefix) && $0.value>0}
        let total=values.values.reduce(0,+)
        return Section{
            HStack{
                Button{move(-1)}label:{Image(systemName:"chevron.left").frame(width:32,height:42)}.accessibilityLabel("이전 달")
                Spacer()
                Text(deskDate(month).prefix(7)).font(.title3.weight(.semibold))
                    .onTapGesture{date = .now}
                Spacer()
                Button{move(1)}label:{Image(systemName:"chevron.right").frame(width:32,height:42)}.accessibilityLabel("다음 달")
                    .disabled(cal.isDate(month,equalTo:.now,toGranularity:.month))
            }.buttonStyle(.borderless)
            Picker("집계 기준",selection:$metric){
                Text("집중").tag(0);Text("복습").tag(1);Text("독서").tag(2);Text("계획").tag(3)
            }.pickerStyle(.segmented)
            VStack(spacing:12){
                HStack{
                    Text(label(total)).font(.title2.bold()).monospacedDigit()
                    Spacer()
                    Text("\(values.count)일 기록").font(.subheadline).foregroundStyle(.secondary)
                }
                boxes(byDay,month,n)
            }.padding(.vertical,4)
            NavigationLink{StudyDesk(library:library,date:date)}label:{
                LabeledContent(day,value:label(byDay[day] ?? 0))
            }
            if !daily.field("oneLine").isEmpty{Text(daily.field("oneLine")).lineLimit(3)}
        }
    }
    var body:some View{
        List{
            report
            NavigationLink{RecordStudio(library:library,date:date)}label:{Label("기록 카드 만들기",systemImage:"rectangle.portrait.on.rectangle.portrait")}
            DayPhotos(library:library,day:day)
        }.studySurface().environment(\.timeZone,StudyZone.calendar.timeZone).navigationTitle("학습 달력").navigationBarTitleDisplayMode(.inline)
            .toolbar{ToolbarItem(placement:.primaryAction){Button("오늘"){date = .now}}}
    }
}
