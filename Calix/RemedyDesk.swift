import SwiftUI

private struct MedicineDraft:Identifiable{
    let row:DeskRow
    var id:String{row.field("id")}
}
struct RemedyDesk:View {
    let library:CalixLibrary
    @State var date:Date
    @State private var draft:MedicineDraft?
    @State private var error=""
    private var day:String {deskDate(date)}
    private var current:DeskRow{ library.desk.items("day").first{$0.field("id")==day} ?? ["id":.text(day)] }
    private var meds:[DeskRow]{ library.desk.items("medicine").sorted{$0.field("name")<$1.field("name")} }
    private var slots:[(id:String,med:DeskRow,time:String)]{
        meds.filter{LifeLog.expected($0,day:day)}.flatMap{med in
            (med["times"]?.array ?? []).map{(med.field("id")+$0.string,med,$0.string)}
        }.sorted{$0.2<$1.2}
    }
    private func mark(_ med:DeskRow,_ slot:String,_ state:String) {
        let at=day==deskDate(.now) ? deskClock(.now):""
        guard let dayRow=LifeLog.dose(current,med:med,time:slot,state:state,at:at),
              library.revise({$0.save("day",dayRow)}) else{error="이 날짜의 복약 기록을 저장할 수 없습니다.";return}
        error=""
    }
    private var schedule:some View {
        Section("복용 일정"){
            DatePicker("날짜",selection:$date,displayedComponents:.date)
            if slots.isEmpty{Text("예정된 복약 없음").foregroundStyle(.secondary)}
            ForEach(slots,id:\.id){entry in
                let med=entry.med
                let taken=LifeLog.done(current["doses"]?.array ?? [],id:med.field("id"),at:entry.time)
                HStack(spacing:12){
                    Text(entry.time).monospacedDigit().foregroundStyle(.mint)
                    Text(med.field("name"))
                    Spacer()
                    Menu {
                        Button("복용"){mark(med,entry.time,"taken")}
                        Button("건너뜀"){mark(med,entry.time,"skipped")}
                        if taken != nil{Button("기록 취소",role:.destructive){mark(med,entry.time,"")}}
                    } label:{
                        HStack{
                            Text(taken==nil ? "기록":taken?.field("state")=="taken" ? "복용":"건너뜀")
                            Image(systemName:taken==nil ? "chevron.down":"checkmark.circle.fill")
                        }.font(.subheadline.weight(.semibold))
                        .frame(minHeight:44)
                    }.disabled(day>deskDate(.now))
                }
            }
            if !error.isEmpty{Text(error).foregroundStyle(.orange)}
        }
    }
    var body:some View {
        List{
            schedule
            Section{
                Toggle("복약 알림",isOn:Binding(get:{library.data.preferences.medicationAlerts==true},set:{on in Task{await library.setMedicineAlerts(on)}}))
                ForEach(meds,id:\.self){med in
                    Button{draft=MedicineDraft(row:med)}label:{
                        VStack(alignment:.leading,spacing:5){
                            HStack{
                                Text(med.field("name")).fontWeight(.semibold)
                                Spacer()
                                if med.yes("paused"){Text("일시 정지").font(.caption)}
                                else if !med.field("until").isEmpty && med.field("until")<deskDate(.now){Text("종료").font(.caption)}
                                Image(systemName:"chevron.right").font(.caption).foregroundStyle(.secondary)
                            }
                            Text(med["times"]?.array.map(\.string).joined(separator:"   ") ?? "").monospacedDigit()
                            Text(med.field("start")+" ~ "+med.field("until")).foregroundStyle(.secondary).font(.footnote)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Button{draft=MedicineDraft(row:["id":.text(deskID()),"start":.text(day),"times":.list([.text("09:00")])])}label:{
                    Label("복약 일정 추가",systemImage:"plus")
                }.disabled(meds.count>=100)
            }header:{Text("반복 설정")}footer:{
                if library.data.preferences.medicationAlerts==true{Text("가까운 일정부터 알림을 예약합니다. 앱을 열 때마다 갱신됩니다.")}
                else if !library.desk.health{Text("건강 기록 동기화 꺼짐")}
            }
            let history=current["doses"]?.array ?? []
            if !history.isEmpty {
                Section("복용 기록"){
                    ForEach(history.indices,id:\.self){i in
                        let record=history[i].object
                        HStack {
                            Text(record.field("name"))
                            Spacer()
                            if !record.field("at").isEmpty{Text(record.field("at")).monospacedDigit()}
                            Text(record.field("state")=="taken" ? "복용":"건너뜀").foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }.studySurface().environment(\.timeZone,StudyZone.calendar.timeZone).navigationTitle("복약 관리")
        .sheet(item:$draft){item in MedicineEditor(library:library,row:item.row)}
    }
}
private struct MedicineEditor:View{
    let library:CalixLibrary
    @State var row:DeskRow
    @State private var deletion=false
    @Environment(\.dismiss) private var dismiss
    private var times:[DeskValue]{row["times"]?.array ?? []}
    private func date(_ key:String)->Binding<Date>{
        Binding(get:{AuroraCodec.date(row.field(key)) ?? .now},set:{row[key] = .text(deskDate($0))})
    }
    private func flag(_ key:String)->Binding<Bool>{Binding(get:{row.yes(key)},set:{row[key] = .flag($0)})}
    private func slot(_ index:Int)->Binding<Date>{
        Binding(get:{
            guard times.indices.contains(index) else{return .now}
            let t=times[index].string
            return StudyZone.calendar.date(bySettingHour:Int(t.prefix(2)) ?? 0,minute:Int(t.suffix(2)) ?? 0,second:0,of:.now) ?? .now
        },set:{date in
            var copy=times
            guard copy.indices.contains(index) else{return}
            copy[index] = .text(deskClock(date))
            row["times"] = .list(copy)
        })
    }
    private var previous:DeskRow?{library.desk.items("medicine").first{$0.field("id")==row.field("id")}}
    private var problem:String?{
        if !row.field("until").isEmpty && row.field("until")<row.field("start"){return "종료일을 확인하세요."}
        if Set(times).count != times.count{return "같은 시각이 중복됩니다."}
        return nil
    }
    private func save(_ remove:Bool=false){
        var med=row
        med["times"] = .list(times.sorted{$0.string<$1.string})
        if ["times","start","until","paused"].contains(where:{previous?[$0] != med[$0]}) {
            med["active_from"] = .whole(Int(Date.now.timeIntervalSince1970)/60)
        }
        if library.revise({$0.save("medicine",med,delete:remove)}){dismiss()}
    }
    var body:some View{
        NavigationStack {
            Form{
                Section{
                    TextField("약 이름",text:Binding(get:{row.field("name")},set:{row["name"] = .text(String($0.prefix(80)))}))
                    DatePicker("시작일",selection:date("start"),displayedComponents:.date)
                    Toggle("종료일 지정",isOn:Binding(get:{!row.field("until").isEmpty},set:{on in row["until"] = .text(on ? max(row.field("start"),deskDate(.now)):"")}))
                    if !row.field("until").isEmpty{DatePicker("종료일",selection:date("until"),displayedComponents:.date)}
                }
                Section("매일"){
                    ForEach(times.indices,id:\.self){i in
                        HStack{
                            DatePicker("시각 \(i+1)",selection:slot(i),displayedComponents:.hourAndMinute)
                            if times.count>1 {
                                Button(role:.destructive){var t=times;if t.indices.contains(i){t.remove(at:i);row["times"] = .list(t)}}label:{Image(systemName:"minus.circle")}.buttonStyle(.borderless).accessibilityLabel("시각 삭제")
                            }
                        }
                    }
                    if times.count<8 {Button("시각 추가"){
                        let next=(9..<24).map{DeskValue.text(String(format:"%02d:00",$0))}.first{!times.contains($0)}
                        if let next{row["times"] = .list(times+[next])}
                    }}
                    Toggle("알림에 약 이름 표시",isOn:flag("showName")).disabled(library.data.preferences.lockOnBackground)
                    Toggle("일시 정지",isOn:flag("paused"))
                }
                if let problem { Text(problem).foregroundStyle(.orange) }
                if previous != nil{Button("일정 삭제",role:.destructive){deletion=true}}
            }.navigationTitle("복약 일정").navigationBarTitleDisplayMode(.inline)
            .toolbar{
                ToolbarItem(placement:.cancellationAction){Button("취소"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("저장"){save()}.disabled(row.field("name").trimmed.isEmpty || problem != nil)}
            }
            .confirmationDialog("앞으로의 복약 일정을 삭제할까요?",isPresented:$deletion,titleVisibility:.visible){
                Button("삭제",role:.destructive){save(true)}
            }
        }
    }
}
