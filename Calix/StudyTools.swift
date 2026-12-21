import SwiftUI
import Charts
import PDFKit
import UniformTypeIdentifiers

private struct DailyTotal: Identifiable {
    var day:Date
    var seconds:Int
    var id:Date { day }
}
struct StudyTrends:View {
    @Environment(\.locale) private var locale
    let library:CalixLibrary
    @State private var span = 7
    @State private var offset = 0
    @State private var selected:Date?
    private var days:[DailyTotal] {
        let cal = StudyZone.calendar
        let today = cal.startOfDay(for:Date())
        let records = Dictionary(grouping:library.data.focusHistory) {cal.startOfDay(for:$0.started)}
        return (0..<span).compactMap { index in
            guard let day = cal.date(byAdding:.day,value:index-span+1-offset*span,to:today) else {return nil}
            return DailyTotal(day:day,seconds:records[day]?.reduce(0){$0+$1.seconds} ?? 0)
        }
    }
    var body:some View {
        let list = days, total = list.reduce(0){$0+$1.seconds}
        List {
            DeskBanner(symbol:"chart.bar.fill",title:deskTime(total),detail:"\(span)일 동안 집중한 시간")
            Section {
                Picker("기간",selection:$span) {Text("7일").tag(7); Text("30일").tag(30); Text("90일").tag(90)}
                    .pickerStyle(.segmented).onChange(of:span){_,_ in offset = 0; selected = nil}
                HStack {
                    Button { offset += 1; selected = nil } label:{Image(systemName:"chevron.left")}.accessibilityLabel("이전 기간")
                    Spacer()
                    Text((list.first?.day ?? .now).formatted(.dateTime.month().day().locale(locale)) + " – " + (list.last?.day ?? .now).formatted(.dateTime.month().day().locale(locale))).font(.subheadline)
                    Spacer()
                    Button {offset -= 1; selected = nil} label:{Image(systemName:"chevron.right")}.disabled(offset==0).accessibilityLabel("다음 기간")
                }.buttonStyle(.borderless)
                Chart(list) { d in
                    BarMark(x:.value("일자",d.day,unit:.day),y:.value("분",Double(d.seconds)/60))
                        .foregroundStyle(library.data.preferences.theme.accent.gradient).cornerRadius(3)
                }.chartXAxis{
                    AxisMarks(values:.automatic(desiredCount:4)) {value in
                        AxisValueLabel{
                            if let stamp=value.as(Date.self){
                                Text(deskDate(stamp).suffix(5)).font(.caption2.monospacedDigit())
                            }
                        }
                    }
                }.chartXSelection(value:$selected).frame(height:186).padding(.vertical,8)
                if let selected, let item = list.first(where:{StudyZone.calendar.isDate($0.day,inSameDayAs:selected)}) {
                    LabeledContent(item.day.formatted(.dateTime.year().month().day().locale(locale)),value:deskTime(item.seconds))
                }
                LabeledContent("하루 평균",value:deskTime(total/span))
                LabeledContent("10분 이상 공부한 날",value:"\(list.filter{$0.seconds>=600}.count)일")
                if let best = list.max(by:{$0.seconds<$1.seconds}), best.seconds>0 {
                    LabeledContent("최장 집중",value:"\(deskDate(best.day))  \(deskTime(best.seconds))")
                }
            }
            Section{
                NavigationLink{ProgressMonth(library:library)}label:{Label("학습 달력",systemImage:"calendar")}
                NavigationLink{RecordStudio(library:library)}label:{Label("기록 카드 만들기",systemImage:"rectangle.on.rectangle")}
            }
            Section("날짜별 합계") {
                ForEach(Array(list.reversed()).filter{$0.seconds>0}) { d in
                    LabeledContent(d.day.formatted(.dateTime.year().month().day().locale(locale)),value:deskTime(d.seconds))
                }
            }
        }.studySurface().environment(\.timeZone,StudyZone.calendar.timeZone).navigationTitle("학습 통계")
    }
}
