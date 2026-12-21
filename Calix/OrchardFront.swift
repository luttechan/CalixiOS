import SwiftUI

struct OrchardFront:View {
    @Bindable var store:CottageStore
    @Binding var prompt:Bool
    let route:(CottagePage)->Void
    private var s:Cottage{store.state}
    @State private var explanation=false
    private var place:String {s.background.isEmpty ? s.regionID:s.background}
    var body:some View {
        Color.clear.aspectRatio(1.43,contentMode:.fit).overlay {
            GeometryReader {g in
                let w=g.size.width,h=g.size.height
                Group {
                    if s.background.isEmpty,let filename=VistaEntry.pick("orchard",store),let pic=CottagePictures.fetch(filename,maxWidth:1024){
                        Image(uiImage:pic).resizable()
                    }else{PlaceArt(key:place)}
                }.scaledToFill().frame(width:w,height:h).clipped()
                LinearGradient(colors:[.black.opacity(0.36),.clear,.clear],startPoint:.top,endPoint:.bottom)
                VStack {
                    HStack {
                        Button{route(.look)}label:{
                            Label(LocalizedStringKey(store.visibleGrape ? "포도":CottageCatalogue.names[store.activeTier]),systemImage:"leaf").lineLimit(1)
                        }
                        Spacer()
                        Menu { Button("배경 보관함"){route(.vista)};Button("여행 지도"){route(.map)} }label:{Label("배경",systemImage:"photo")}
                    }.padding(12).font(.footnote.bold()).foregroundStyle(.white).shadow(radius:3)
                    Spacer()
                }
                CottageFriend(who:s.who,beat:store.reaction,size:w*0.31)
                    .playWithFriend(store){route(.bond)}
                    .position(x:w*0.38,y:h*0.60)
                EquippedFruit(grape:store.visibleGrape,tier:store.activeTier,gear:s.gear,size:w*0.21)
                    .position(x:w*0.645,y:h*0.732)
                    .onTapGesture{route(.look)}
            }
        }.clipShape(.rect(cornerRadius:20))
        Button{route(.closet)}label:{
            StyleHeader(name:store.library.data.preferences.nickname,level:s.level,book:store.honors,slots:store.library.desk.regalia(linked:s.hasPC),scenery:VistaEntry.pick("profile",store))
        }.buttonStyle(.plain).accessibilityHint("칭호, 배지, 테두리와 이름표 선택")
        Button{explanation.toggle()}label:{
            VStack(alignment:.leading,spacing:9){
                HStack{
                    HStack(spacing: 5){Text("Lv. \(s.level)");Text(LocalizedStringKey(CottageCatalogue.names[s.level-1]))}.font(.headline)
                    Spacer()
                    Label("\(s.points) P",systemImage:"circle.hexagongrid.fill").monospacedDigit().foregroundStyle(.orange)
                }
                if s.level<30 {
                    let current=CottageCatalogue.growth[s.level-1],next=CottageCatalogue.growth[s.level]
                    let value=s.displayScore/100
                    ProgressView(value:min(Double(next-current),max(0,Double(s.displayScore)/100-Double(current))),total:Double(next-current)).tint(.mint)
                    (value >= next ? Text("먹이를 주면 성장합니다.") : Text("\(Text(LocalizedStringKey(CottageCatalogue.names[s.level])))까지 \(next-value) 남음")).foregroundStyle(.secondary).font(.footnote)
                    if explanation{LabeledContent("이번 단계",value:"\(max(0,value-current)) / \(next-current)").font(.footnote)}
                }
                if explanation {
                    LabeledContent("누적 성장",value:"\(s.growth)").font(.footnote)
                    if !s.hasPC {
                        LabeledContent("오늘의 집중 보너스",value:"+\(s.personalStats.number("practiceToday"))").font(.footnote)
                        LabeledContent("이번 주 30분 이상"){Text("\(s.personalStats.number("practiceDays"))일")}.font(.footnote)
                    }
                    LabeledContent("소꿉집 보너스",value:"\(s.bonus(store.catalog).formatted())%").font(.footnote)
                }
            }.cottagePanel()
        }.buttonStyle(.plain)
        VStack(spacing:12) {
            HStack(spacing:8){
                ForEach(0..<4,id:\.self){i in
                    let title=["딸기","초콜릿","당근","사과"][i]
                    Button{store.selectedFood=i}label:{
                        VStack(spacing:3){
                            Text(["🍓","🍫","🥕","🍎"][i]).font(.title3)
                            Text(LocalizedStringKey(title)).font(.caption).lineLimit(1).minimumScaleFactor(0.75)
                        }.frame(maxWidth:.infinity,minHeight:60)
                            .background(store.selectedFood==i ? Color.mint.opacity(0.15):Color.primary.opacity(0.05),in:.rect(cornerRadius:12))
                            .overlay{if store.selectedFood==i {RoundedRectangle(cornerRadius:12).stroke(.mint)}}
                    }.buttonStyle(.plain).accessibilityAddTraits(store.selectedFood==i ? .isSelected:[])
                }
            }
            HStack{
                Button {store.care("feed")}label:{Label("먹이 주기",systemImage:"carrot")}
                    .buttonStyle(OrchardPill()).disabled(s.points<1)
                Button {prompt=true}label:{Label("한 번에 주기",systemImage:"square.stack")}
                    .buttonStyle(OrchardPill(fill:.orange)).disabled(s.points<2)
            }
            HStack{
                let remaining=s.personalStats.number("pets_left")
                Button {store.care("pet")}label:{Label("쓰다듬기 \(remaining)/3",systemImage:"heart").frame(maxWidth:.infinity,minHeight:30)}
                    .disabled(remaining<=0)
                let watered=s.personalStats.yes("watered_today")
                Button {store.care("water")}label:{Label(LocalizedStringKey(watered ? "물 주기 완료":"물 주기"),systemImage:watered ? "checkmark":"drop").frame(maxWidth:.infinity,minHeight:30)}
                    .disabled(watered)
            }.font(.subheadline).buttonStyle(.bordered)
        }.cottagePanel(12)
        Button {route(.bond)}label:{FriendGauge(store:store)}.buttonStyle(.plain)
        NavigationLink{RecordStudio(library:store.library,orchard:true)}label:{
            Label("과수원 기록 카드",systemImage:"square.and.arrow.up").font(.subheadline).frame(maxWidth:.infinity,minHeight:42)
        }.buttonStyle(.bordered)
        Button {route(.chest)}label:{
            HStack { Label("달빛 상자",systemImage:"gift");Spacer();Text("\(s.boxes)개");Image(systemName:"chevron.right") }.font(.subheadline.bold()).cottagePanel()
        }.buttonStyle(.plain)
    }
}

struct FriendGauge:View {
    let store:CottageStore
    var body:some View {
        let p=store.state.affinity
        let ranks=store.catalog.ranks
        let n=max(0,ranks.filter{p>=$0}.count-1)
        VStack(alignment:.leading,spacing:10){
            HStack {
                Label(LocalizedStringKey(store.state.companion),systemImage:"heart.fill").font(.headline)
                Text(LocalizedStringKey(["첫 만남","아는 사이","친구","절친","오랜 단짝"][min(4,n)])).font(.caption).foregroundStyle(.secondary)
                Spacer()
                HStack(spacing:3){ForEach(0..<5,id:\.self){i in Image(systemName:i<=n ? "heart.fill":"heart")}}.font(.caption).foregroundStyle(.pink)
            }
            let ceiling=ranks[min(n+1,ranks.count-1)]
            ProgressView(value:ceiling==ranks[n] ? 1:Double(p-ranks[n])/Double(ceiling-ranks[n])).tint(.pink)
            (n == 4 ? Text("최고 단계") : Text("다음 단계까지 호감도 \(ceiling-p) 남음")).font(.footnote).foregroundStyle(.secondary)
        }.cottagePanel()
    }
}
struct CompanionDesk:View {
    @Bindable var store:CottageStore
    @State private var snack=0
    var body:some View {
        let s=store.state
        let done=s.bondDay==store.day ? s.used:[]
        ScrollView{
            VStack(spacing:16){
                ZStack {
                    Circle().fill(RadialGradient(colors:[.pink.opacity(0.29),.clear],center:.center,startRadius:0,endRadius:121)).frame(height:240)
                    CottageFriend(who:s.who,beat:store.reaction,size:151)
                }.playWithFriend(store){store.reaction=FriendBeat(action:"greet")}
                FriendGauge(store:store)
                VStack(alignment:.leading,spacing:14) {
                    ForEach(["greet","walk","study","gift"],id:\.self){action in
                        let taken=done.contains(action) || (action=="study" && s.studied && s.bondDay==store.day)
                        let blocked=action=="study" && s.personalStats.number("todaySeconds")<600
                        if action=="gift"{
                            Picker("선물",selection:$snack) {
                                Text("리본").tag(0);Text("초콜릿").tag(1);Text("책갈피").tag(2)
                            }.pickerStyle(.segmented)
                        }
                        Button {
                            store.send(RoomChange("bond",.map(["action":.text(action),"gift":.text(["ribbon","chocolate","bookmark"][snack])])))
                        } label:{
                            HStack{
                                Label(LocalizedStringKey(["greet":"인사하기","walk":"산책","study":"함께 공부 10분","gift":"선물하기"][action]!),systemImage:["greet":"hand.wave","walk":"figure.walk","study":"book","gift":"gift"][action]!)
                                Spacer()
                                if taken {Image(systemName:"checkmark.circle.fill").foregroundStyle(.mint)}
                                else if blocked {Text("\(s.personalStats.number("todaySeconds")/60)/10분").font(.caption)}
                                else {Image(systemName:"chevron.right").font(.footnote)}
                            }.frame(minHeight:42).contentShape(Rectangle())
                        }.buttonStyle(.plain).disabled(taken || blocked || s.affinity>=185)
                        if action != "gift" {Divider()}
                    }
                }.cottagePanel()
                Button {store.reaction=FriendBeat(action:"cheek",variant:Int.random(in:0...1))}label:{Label("볼 당기기",systemImage:"hand.pinch").frame(minHeight:36)}.buttonStyle(.bordered)
            }.padding(16)
        }
    }
}
