import SwiftUI

enum FoodValues {
    static let keys=["servings","kcal","carbs","protein","fat","sugars","fiber","saturated","sodium"]
    static let names=["섭취량","열량","탄수화물","단백질","지방","당류","식이섬유","포화지방","나트륨"]
    static let units=["인분","kcal","g","g","g","g","g","g","mg"]
    static let meals=["아침","점심","저녁"]
    static let symbols=["sunrise.fill","sun.max.fill","sunset.fill"]
    static let caps=[100.0,100000,10000,10000,10000,10000,10000,10000,1000000]
    static func amount(_ raw:String,grouped:Bool=false)->Double? {
        var s=raw.trimmed
        if grouped && s.range(of:#"^[1-9]\d{0,2}(?:,\d{3})+(?:\.\d{0,3})?$"#,options:.regularExpression) != nil {
            s=s.replacingOccurrences(of:",",with:"")
        } else {s=s.replacingOccurrences(of:",",with:".")}
        guard s.range(of:#"^(?:\d+\.?\d{0,3}|\.\d{1,3})$"#,options:.regularExpression) != nil,let v=Double(s),v.isFinite else{return nil}
        return v
    }
    static func total(_ n:DeskRow,for key:String)->Double? {
        let portion=Double(n.field("servings")) ?? 1
        if let x=Double(n.field(key)){return x*portion}
        guard key=="kcal",let c=Double(n.field("carbs")),let p=Double(n.field("protein")),let f=Double(n.field("fat")) else{return nil}
        return (4*(c+p)+9*f)*portion
    }
    static func format(_ n:Double?)->String { n?.formatted(.number.precision(.fractionLength(0...2))) ?? "—" }
    static func rate(_ type:Int,_ band:Int,_ weight:String)->Int? {
        let params=[[(14.818,486.6),(8.126,845.6),(9.082,658.5)],[(15.057,692.2),(11.472,873.1),(11.711,587.7)]]
        guard (0...1).contains(type),(0...2).contains(band),let mass=amount(weight),mass>0,mass<=1000 else{return nil}
        let pair=params[type][band]
        return Int((mass*pair.0+pair.1).rounded())
    }
}
struct DailyIntake {
    var meals:[Int]
    var foods:[DeskRow]
    var snacks:[DeskRow]
    var totals=[String:Double]()
    var coverage=[String:Int]()
    var count=0,estimated=0
    init(_ row:DeskRow) {
        let states=row["meals"]?.array ?? []
        meals=states.count==3 ? states.map{Int($0.string) ?? 0} : [0,0,0]
        let food=row["foods"]?.array ?? []
        foods=food.count==3 ? food.map(\.object) : Array(repeating:[:],count:3)
        snacks=row["snacks"]?.array.map(\.object) ?? []
        for item in zip(meals,foods).filter({$0.0==1}).map({$0.1}) + snacks {
            count+=1
            let n=item["nutrition"]?.object ?? [:]
            for key in FoodValues.keys.dropFirst(){
                if let amount=FoodValues.total(n,for:key){
                    totals[key,default:0]+=amount
                    coverage[key,default:0]+=1
                    if key=="kcal" && n[key]==nil{estimated+=1}
                }
            }
        }
    }
    func replacing(_ row:DeskRow,at index:Int,with value:DeskRow,state:Int)->DeskRow{
        var snapshot=self, changed=row
        if (0...2).contains(index) {
            snapshot.meals[index]=state
            snapshot.foods[index]=state==1 ? value:[:]
        }else if snapshot.snacks.indices.contains(index-3) {
            if state != 1 {snapshot.snacks.remove(at:index-3)}
            else{snapshot.snacks[index-3]=value}
        }else if index==3+snacks.count && snacks.count<12 && state==1{snapshot.snacks.append(value)}
        changed["foods"] = .list(snapshot.foods.map(DeskValue.map))
        changed["meals"] = .list(snapshot.meals.map(DeskValue.whole))
        changed["snacks"] = .list(snapshot.snacks.map(DeskValue.map))
        return changed
    }
}
private struct MealEdit: Identifiable {
    let id:Int,meal:DeskRow,state:Int,adding:Bool
    var label:String{id<3 ? FoodValues.meals[id]:"간식"}
}
struct MealBook:View {
    @Binding var row:DeskRow
    @State private var target:MealEdit?
    @State private var calculator=false
    @State private var expanded=false
    private var summary:DailyIntake{DailyIntake(row)}
    private var hero:some View{
        let s=summary
        return VStack(alignment:.leading,spacing:15){
            HStack(alignment:.firstTextBaseline) {
                Text(FoodValues.format(s.totals["kcal"])).font(.system(.largeTitle,design:.rounded,weight:.bold)).minimumScaleFactor(0.6).lineLimit(1)
                Text("kcal").foregroundStyle(.secondary)
                Spacer()
                Text("열량 기록 \(s.coverage["kcal"] ?? 0)/\(s.count)").font(.caption).foregroundStyle(.secondary)
            }
            let colors=[Color.mint,.cyan,.orange]
            let energy=[(s.totals["carbs"] ?? 0)*4,(s.totals["protein"] ?? 0)*4,(s.totals["fat"] ?? 0)*9]
            let total=energy.reduce(0,+)
            if total>0 {
                GeometryReader { geo in
                    HStack(spacing:0) {
                        ForEach(0..<3,id:\.self){i in
                            colors[i].frame(width:geo.size.width*energy[i]/total)
                        }
                    }.clipShape(Capsule())
                }.frame(height:8).accessibilityHidden(true)
            }
            HStack(spacing:6){
                ForEach(0..<3,id:\.self){i in
                    VStack(alignment:.leading,spacing:5){
                        Text(FoodValues.names[i+2]).foregroundStyle(colors[i]).font(.caption.weight(.semibold))
                        Text(FoodValues.format(s.totals[FoodValues.keys[i+2]])+" g").font(.body.weight(.medium)).minimumScaleFactor(0.72)
                    }.frame(maxWidth:.infinity,alignment:.leading)
                }
            }
            if s.estimated>0 {Text("영양성분으로 추정한 식사 \(s.estimated)건").font(.caption).foregroundStyle(.secondary)}
        }.monospacedDigit().padding(.vertical,6)
    }
    @ViewBuilder private func line(_ i:Int,_ item:DeskRow,_ state:Int)->some View {
        let snack=i>=3
        let entry=MealEdit(id:i,meal:item,state:state,adding:false)
        Button{target=entry}label:{
            HStack(spacing:12){
                Image(systemName:snack ? "carrot.fill":FoodValues.symbols[i]).foregroundStyle(.orange).frame(width:25)
                VStack(alignment:.leading,spacing:4){
                    Text(entry.label+"  "+item.field("at")).font(.subheadline.weight(.semibold))
                    let text=state==2 ? "거름" : state==0 ? "미기록":item.field("menu").isEmpty ? "식사함":item.field("menu")
                    Text(text).font(.footnote).foregroundStyle(.secondary).lineLimit(2)
                }
                Spacer()
                if let n=FoodValues.total(item["nutrition"]?.object ?? [:],for:"kcal"){
                    Text(FoodValues.format(n)+" kcal").font(.callout.monospacedDigit())
                }
                Image(systemName:"chevron.right").font(.caption).foregroundStyle(.tertiary)
            }.contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    var body:some View{
        Section("식단") {
            hero
            DisclosureGroup("영양성분 합계",isExpanded:$expanded) {
                ForEach(1..<FoodValues.keys.count,id:\.self){i in
                    let key=FoodValues.keys[i]
                    let coverage=summary.coverage[key,default:0]
                    LabeledContent {
                        Text(FoodValues.format(summary.totals[key])+" "+FoodValues.units[i])
                    }label:{
                        Text(FoodValues.names[i])
                        Text("\(coverage)/\(summary.count)건").font(.caption)
                    }
                }
            }
            .sheet(item:$target){entry in
                MealEditor(entry:entry){meal,state in row=summary.replacing(row,at:entry.id,with:meal,state:state)}
            }
            ForEach(0..<3,id:\.self){i in line(i,summary.foods[i],summary.meals[i])}
            let snacks=summary.snacks
            ForEach(snacks.indices,id:\.self){i in line(3+i,snacks[i],1)}
            if snacks.count<12 {
                Button {target=MealEdit(id:3+summary.snacks.count,meal:["id":.text(deskID())],state:1,adding:true)}
                label:{Label("간식 추가",systemImage:"plus")}
            }
            Button {calculator=true}label:{Label("기초대사량 계산",systemImage:"flame")}
                .sheet(isPresented:$calculator){BasalPanel()}
        }
    }
}
private struct MealEditor:View {
    let entry:MealEdit
    let done:(DeskRow,Int)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var state:Int
    @State private var menu:String
    @State private var time:String
    @State private var amounts:[String:String]
    @State private var confirm=false
    init(entry:MealEdit,done:@escaping (DeskRow,Int)->Void) {
        self.entry=entry;self.done=done
        _state=State(initialValue:entry.state==0 ? 1:entry.state)
        _menu=State(initialValue:entry.meal.field("menu"))
        _time=State(initialValue:entry.meal.field("at"))
        _amounts=State(initialValue:entry.meal["nutrition"]?.object.mapValues(\.string) ?? [:])
    }
    private func valid(_ i:Int)->Double?{
        guard let value=FoodValues.amount(amounts[FoodValues.keys[i]] ?? "",grouped:i>0),value<=FoodValues.caps[i],i>0 || value>0 else{return nil}
        return value
    }
    private var nutrients:DeskRow{
        var n=DeskRow()
        for i in FoodValues.keys.indices {if let v=valid(i){n[FoodValues.keys[i]] = .real(v)}}
        return n
    }
    private var message:String?{
        if state != 1{return nil}
        if !time.isEmpty && !LifeLog.clock(time){return "시각을 확인하세요. 예시 12:30"}
        if entry.id>=3 && menu.trimmed.isEmpty && time.isEmpty{return "간식 이름 또는 시각을 입력하세요."}
        if let i=FoodValues.keys.indices.first(where:{!(amounts[FoodValues.keys[$0]] ?? "").trimmed.isEmpty && valid($0)==nil}){return FoodValues.names[i]+" 입력값을 확인하세요."}
        return nil
    }
    private func accept(){
        var item=entry.meal
        item["menu"] = .text(menu.trimmed);item["at"] = .text(time)
        item["nutrition"] = nutrients.isEmpty ? nil:.map(nutrients)
        done(item,state)
        dismiss()
    }
    var body:some View {
        NavigationStack{
            Form{
                Section{
                    if entry.id<3{
                        Picker("식사 여부",selection:$state){
                            Text("미기록").tag(0);Text("식사함").tag(1);Text("거름").tag(2)
                        }.pickerStyle(.segmented)
                    }
                    if state==1{
                        TextField("메뉴",text:Binding(get:{menu},set:{menu=String($0.prefix(160))}))
                        HStack{Text("시각");TextField("12:30",text:$time).multilineTextAlignment(.trailing)}
                        if let kcal=FoodValues.total(nutrients,for:"kcal"){
                            LabeledContent(nutrients["kcal"]==nil ? "추정 열량":"섭취 열량",value:FoodValues.format(kcal)+" kcal").foregroundStyle(.mint)
                        }
                    }
                }
                if let message{Text(message).font(.footnote).foregroundStyle(.orange)}
                if state==1 {
                    Section("1인분 영양성분"){
                        ForEach(0..<FoodValues.keys.count,id:\.self){i in
                            let key=FoodValues.keys[i]
                            HStack{
                                Text(FoodValues.names[i])
                                TextField(i==0 ? "1":"미기록",text:Binding(get:{amounts[key] ?? ""},set:{amounts[key]=String($0.prefix(14))}))
                                .multilineTextAlignment(.trailing).keyboardType(.decimalPad).accessibilityLabel(FoodValues.names[i])
                                Text(FoodValues.units[i]).foregroundStyle(.secondary).font(.caption)
                            }
                        }
                    }
                }
                if entry.id>=3 && !entry.adding {Button("간식 삭제",role:.destructive){state=0;confirm=true}}
            }
            .navigationTitle(entry.label).navigationBarTitleDisplayMode(.inline)
            .toolbar{
                ToolbarItem(placement:.cancellationAction){Button("취소"){dismiss()}}
                ToolbarItem(placement:.confirmationAction){Button("적용"){
                    if state != 1 && entry.state==1 {confirm=true} else{accept()}
                }.disabled(message != nil)}
            }.confirmationDialog("기록한 메뉴와 영양성분을 지울까요?",isPresented:$confirm,titleVisibility:.visible){
                Button("지우기",role:.destructive){accept()}
                Button("취소",role:.cancel){state=1}
            }
        }
    }
}
struct BasalPanel:View {
    @Environment(\.dismiss) private var dismiss
    @State private var type = -1
    @State private var band = -1
    @State private var weight=""
    var body:some View {
        NavigationStack{
            Form{
                if let rate=FoodValues.rate(type,band,weight){
                    DeskBanner(symbol:"flame",title:"\(rate.formatted()) kcal",detail:"하루 기초대사량 추정치").listRowInsets(.init())
                }
                Section("성인 기준"){
                    Picker("성별",selection:$type){Text("선택").tag(-1);Text("여성").tag(0);Text("남성").tag(1)}
                    Picker("연령",selection:$band){Text("선택").tag(-1);Text("18~29세").tag(0);Text("30~59세").tag(1);Text("60세 이상").tag(2)}
                    HStack{Text("체중");TextField("kg",text:$weight).multilineTextAlignment(.trailing).keyboardType(.decimalPad)}
                }
                Section{
                    Link("FAO 기초대사량 산식",destination:URL(string:"https://www.fao.org/4/y5686e/y5686e07.htm")!)
                }footer:{Text("Schofield 추정식 기준. 활동량을 포함한 섭취 권장량과는 다릅니다.")}
            }.navigationTitle("기초대사량")
             .toolbar{ToolbarItem(placement:.confirmationAction){Button("닫기"){dismiss()}}}
        }
    }
}

struct DailyMealDesk:View {
    let library:CalixLibrary
    let date:Date
    @State private var draft:DeskRow
    @State private var problem=false
    @State private var loaded:DeskRow
    @Environment(\.dismiss) private var dismiss
    init(library:CalixLibrary,date:Date){
        self.library=library;self.date=date
        let source=library.desk.items("day").first{$0.field("id")==deskDate(date)} ?? ["id":.text(deskDate(date))]
        _draft=State(initialValue:source)
        _loaded=State(initialValue:source)
    }
    var body:some View{
        Form{
            MealBook(row:$draft)
            if !library.desk.health{Text("건강 기록 동기화 꺼짐").font(.caption)}
        }
        .navigationTitle("식단과 영양")
        .toolbar{
            ToolbarItem(placement:.principal){Text(deskDate(date)).font(.headline.monospacedDigit())}
        }
        .onChange(of:draft){_,next in
            if next==loaded{return}
            let latest=library.desk.items("day").first{$0.field("id")==deskDate(date)} ?? ["id":.text(deskDate(date))]
            // Never overwrite a new entry arriving from a different screen.
            guard latest==loaded,library.revise({$0.save("day",next)}) else{
                draft=loaded;problem=true;return
            }
            loaded=next
        }
        .alert("식단을 저장하지 못했습니다.",isPresented:$problem){
            Button("다시 열기"){dismiss()}
            Button("닫기",role:.cancel){}
        }
    }
}
