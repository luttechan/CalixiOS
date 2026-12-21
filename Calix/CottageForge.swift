import SwiftUI

private struct DropReveal:View {
    let store:CottageStore
    let prize:RoomPrize
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var shown=false
    private var headline:String {
        switch prize.result {
        case "upgrade":return "강화 성공"
        case "retry":return "별 유지"
        case "stay":return "등급 유지"
        case "break":return "도안 파손"
        case "downgrade":return "하위 등급 합성"
        case "success":return "합성 성공"
        default:return "상자 \(prize.count)개 개봉"
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Label(headline,systemImage:prize.result.isEmpty ? "gift.open.fill":"wand.and.stars")
                    .font(.headline).foregroundStyle(.yellow)
                Spacer()
                Button {store.lastPrize=nil} label:{Image(systemName:"xmark.circle.fill").font(.title2).frame(width:44,height:44)}.accessibilityLabel("결과 닫기")
            }
            if !prize.items.isEmpty {
                ScrollView(.horizontal) {
                    LazyHStack {
                        ForEach(prize.items,id:\.self){key in
                            if let item=store.catalog.item(key) {ItemTile(store:store,item:item).frame(width:108)}
                        }
                    }.scrollTargetLayout()
                }.frame(height:150).scrollTargetBehavior(.viewAligned)
            }
            if prize.points>0 {Label("\(prize.points) P",systemImage:"circle.hexagongrid.fill")}
            if prize.tickets>0 {Label("이름 변경권 \(prize.tickets)장",systemImage:"ticket")}
            ForEach(prize.finishes+prize.parts,id:\.self){key in Label(store.catalog.title(key),systemImage:"house.fill")}
            switch prize.result {
            case "stay":Text("첫 도안 1장 사용")
            case "break":Text("도안 3장 소실")
            case "retry":Text("주재료 1개 소모")
            default:EmptyView()
            }
        }.font(.subheadline).padding(16)
            .background(LinearGradient(colors:[.indigo.opacity(0.31),.orange.opacity(0.09)],startPoint:.topLeading,endPoint:.bottomTrailing),in:.rect(cornerRadius:20))
            .opacity(shown ? 1:0.01).scaleEffect(reduce || shown ? 1:0.91)
            .onAppear{withAnimation(reduce ? nil:.spring(duration:0.36,bounce:0.3)){shown=true}}
            .accessibilityElement(children:.contain)
    }
}
private struct WorkshopBody<Content:View>:View {
    let store:CottageStore
    @ViewBuilder var content:()->Content
    var body:some View {
        ScrollViewReader {reader in
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    if let result=store.lastPrize {
                        DropReveal(store:store,prize:result).id(result.id)
                    }
                    content()
                }.padding().frame(maxWidth:700)
            }
            .onChange(of:store.lastPrize?.id){_,id in
                if let id {DispatchQueue.main.async{reader.scrollTo(id,anchor:.top)}}
            }
        }
        .sensoryFeedback(.impact(weight:.light),trigger:store.haptic)
    }
}
struct ChestDesk:View {
    @Bindable var store:CottageStore
    @State private var confirm=false
    private var s:Cottage {store.state}
    private var c:CottageCatalogue {store.catalog}
    var body:some View {
        WorkshopBody(store:store){
            VStack(spacing:16) {
                ZStack {
                    Circle().fill(RadialGradient(colors:[.orange.opacity(0.22),.orange.opacity(0)],center:.center,startRadius:3,endRadius:81)).frame(height:138)
                    Image(systemName:store.lastPrize==nil ? "gift.fill":"shippingbox.fill").font(.system(size:63,weight:.medium))
                        .symbolRenderingMode(.palette).foregroundStyle(.yellow,.orange)
                        .contentTransition(.symbolEffect(.replace))
                }
                Text("달빛 상자  \(s.boxes)").font(.title2.bold()).monospacedDigit()
                VStack(spacing:6){
                    ProgressView(value:Double(max(0,1800-s.due)),total:1800).tint(.orange)
                    Text("다음 상자까지  \(max(0,s.due+59)/60)분").font(.footnote).foregroundStyle(.primary.opacity(0.76))
                }
                HStack {
                    Button("1개 열기"){_=store.send(RoomChange("open"))}.buttonStyle(OrchardPill(fill:.orange)).disabled(s.boxes<1)
                    Button("10개 열기"){_=store.send(RoomChange("open_ten"))}.buttonStyle(OrchardPill(fill:.yellow)).disabled(s.boxes<10)
                }
                Button("한 번에 열기"){confirm=true}.frame(minHeight:44).disabled(s.boxes<2 || s.boxes>10000)
            }.cottagePanel()
            odds
        }.confirmationDialog("남은 \(s.boxes)개를 모두 열까요?",isPresented:$confirm,titleVisibility:.visible){
            Button("모두 열기"){_=store.send(RoomChange("open_all"))}
            Button("취소",role:.cancel){}
        }
    }
    private var odds:some View {
        let weights=s.weights(c,s.groups(c))
        let colors:[Color]=[.mint,.pink,.orange,.purple]
        return VStack(alignment:.leading,spacing:12){
            Text("다음 상자 획득 확률").font(.headline)
            ForEach(0..<4,id:\.self){i in
                HStack{
                    Circle().fill(colors[i]).frame(width:9,height:9)
                    Text(CottageCatalogue.colors[i]);Spacer()
                    Text((Double(weights[i])/1000).formatted(.percent.precision(.fractionLength(0...1))))
                }
            }
            if weights.reduce(0,+)<1000 {
                LabeledContent("집중 포인트",value:(Double(1000-weights.reduce(0,+))/1000).formatted(.percent.precision(.fractionLength(0...1))))
            }
            Divider()
            LabeledContent("이름 변경권 추가 추첨",value:"\(c.rename)%")
            if !s.groups(c)[3].isEmpty {LabeledContent("별사탕 보장까지",value:"\(max(1,c.starCap-s.starWait))개")}
            Text("현재 지역의 미보유 아이템 기준").font(.caption).foregroundStyle(.secondary)
        }.monospacedDigit().font(.subheadline).cottagePanel()
    }
}

struct PatternDesk:View {
    @Bindable var store:CottageStore
    @State private var tier=0
    @State private var theme=""
    @State private var selection=[String]()
    @State private var confirm=false
    private var s:Cottage {store.state}
    private var c:CottageCatalogue {store.catalog}
    private var keys:[CottageItem] {s.owned.compactMap{c.item($0)}.filter{$0.level==tier && (s.patterns[$0.id] ?? 0)>0}}
    private var family:String {c.themes[tier].contains(theme) ? theme:(c.themes[tier].first ?? "")}
    private var rule:[String:Int]{s.chances(tier,c)}
    private var full:Bool{tier==2 && !c.items.contains{$0.condition=="craft" && $0.target==family && !s.owned.contains($0.id)}}
    var body:some View {
        WorkshopBody(store:store) {
            Picker("재료 등급",selection:$tier) {
                ForEach(0..<3,id:\.self){i in Text(CottageCatalogue.colors[i]).tag(i)}
            }.pickerStyle(.segmented).onChange(of:tier){_,_ in selection=[];theme=""}
            VStack(alignment:.leading,spacing:12) {
                HStack {
                    Text(CottageCatalogue.colors[tier+1]+" 합성").font(.headline)
                    Spacer()
                    Menu {
                        ForEach(c.themes[tier],id:\.self){t in Button(c.title(t)){theme=t}}
                    } label:{Label(c.title(family),systemImage:"chevron.down").font(.subheadline)}
                }
                HStack {
                    ForEach(0..<3,id:\.self){i in
                        Button {
                            if selection.indices.contains(i){selection.remove(at:i)}
                        } label:{
                            Group {
                                if selection.indices.contains(i){CottageTile(key:selection[i],size:58)}
                                else {Image(systemName:"plus").foregroundStyle(.secondary)}
                            }.frame(maxWidth:.infinity,minHeight:72).background(.primary.opacity(0.065),in:.rect(cornerRadius:14))
                        }.buttonStyle(.plain).disabled(!selection.indices.contains(i))
                            .accessibilityLabel(selection.indices.contains(i) ? c.title(selection[i])+" 빼기":"빈 자리 \(i+1)")
                    }
                }
                HStack {
                    figure("승급","success",.mint);figure("유지","stay",.secondary)
                    figure("하락","downgrade",.orange);figure("파손","breakage",.red)
                }
                Button(full ? "이 계열 수집 완료":"도안 3장 합성"){confirm=true}.buttonStyle(OrchardPill(fill:.mint))
                    .disabled(selection.count != 3 || full || family.isEmpty)
                Text("첫 도안과 같은 부위 우선").foregroundStyle(.secondary).font(.caption)
            }.cottagePanel()
            HStack {Text("보유 도안").font(.headline);Spacer();Button("선택 취소"){selection=[]}.disabled(selection.isEmpty)}
            if keys.isEmpty {ContentUnavailableView("보유한 도안이 없습니다",systemImage:"doc.on.doc",description:Text("달빛 상자에서 획득"))}
            LazyVGrid(columns:[GridItem(.adaptive(minimum:102),spacing:8)],spacing:8) {
                ForEach(keys){item in
                    let left=(s.patterns[item.id] ?? 0)-selection.filter{$0==item.id}.count
                    Button {if selection.count<3 && left>0 {selection.append(item.id)}} label:{
                        ItemTile(store:store,item:item,selected:selection.contains(item.id),caption:"\(left)장 남음")
                    }.buttonStyle(.plain).disabled(left<=0 || selection.count==3)
                }
            }
        }
        .confirmationDialog("도안을 합성할까요?",isPresented:$confirm,titleVisibility:.visible) {
            Button("합성") {
                if store.send(RoomChange("fuse",.map(["theme":.text(family),"ids":.names(selection)]))) {selection=[]}
            }
            Button("취소",role:.cancel){}
        } message:{Text("유지 시 첫 도안 1장, 그 외 결과는 도안 3장을 소모합니다.")}
    }
    private func figure(_ label:String,_ id:String,_ color:Color)->some View {
        VStack(spacing:6){Text(label).font(.caption);Text("\(rule[id] ?? 0)%").font(.subheadline.bold()).foregroundStyle(color)}.frame(maxWidth:.infinity)
    }
}

struct StarDesk:View {
    @Bindable var store:CottageStore
    @State private var itemKey=""
    @State private var replacement=""
    @State private var inventory=false
    @State private var search=""
    @State private var confirm=false
    private var c:CottageCatalogue {store.catalog}
    private var s:Cottage {store.state}
    private var key:String{itemKey.isEmpty ? (s.owned.first ?? ""):itemKey}
    private var star:Int{s.levels[key] ?? 0}
    private var choices:[CottageItem] {
        s.owned.compactMap{c.item($0)}.filter{search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)}
    }
    private var places:[MineSite]{c.sites.filter{s.canVisit($0.id,in:c)}}
    var body:some View {
        WorkshopBody(store:store){
            Picker("작업",selection:$inventory) {
                Text("아이템 강화").tag(false);Text("재료 보관함").tag(true)
            }.pickerStyle(.segmented)
            if inventory {
                Text("집중 30분마다 선택 지역에서 재료 추첨").font(.footnote).foregroundStyle(.secondary)
                LazyVStack(spacing:12) {
                    ForEach(places){place in mine(place)}
                }
            } else if let target=c.item(key) {
                upgrade(target)
                TextField("아이템 검색",text:$search).textFieldStyle(.roundedBorder)
                LazyVGrid(columns:[GridItem(.adaptive(minimum:100),spacing:10)],spacing:10){
                    ForEach(choices){item in
                        Button {itemKey=item.id;replacement="";store.lastPrize=nil} label:{
                            ItemTile(store:store,item:item,selected:key==item.id)
                        }.buttonStyle(.plain)
                    }
                }
            } else {ContentUnavailableView("강화할 아이템이 없습니다",systemImage:"sparkles")}
        }
        .confirmationDialog("\(c.title(key))  \(star+1)성 도전",isPresented:$confirm,titleVisibility:.visible) {
            Button("강화") {
                let data:DeskRow=["id":.text(key),"substitute":replacement.isEmpty ? .null:.text(replacement)]
                if store.send(RoomChange("star_up",.map(data))){replacement=""}
            }
            Button("취소",role:.cancel){}
        } message:{Text("실패 시 현재 등급 유지, 주재료 1개 소모")}
    }
    private func mine(_ place:MineSite)->some View {
        VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(place.name).font(.headline);Spacer()
                Button(s.mine==place.id ? "채집 중":"여기서 채집"){
                    _=store.send(RoomChange("star_site",.map(["id":.text(place.id)])))
                }.buttonStyle(.bordered).tint(.mint).disabled(s.mine==place.id)
            }
            ForEach(place.materials){mineral in
                HStack {
                    Image(systemName:"hexagon.fill").foregroundStyle(.cyan)
                    Text(mineral.name)
                    Spacer()
                    Text("\(s.minerals[mineral.id] ?? 0)개").monospacedDigit()
                }.font(.subheadline)
            }
        }.cottagePanel()
    }
    private func upgrade(_ item:CottageItem)->some View {
        let invoice=s.quote(key,sub:replacement,c:c)
        let affordable = !invoice.cost.isEmpty && invoice.cost.allSatisfy{(s.minerals[$0.key] ?? 0)>=$0.value}
        let alternate=places.filter{$0.band<star}
        return VStack(alignment:.leading,spacing:14){
            HStack {
                CottageTile(key:item.id,size:76)
                VStack(alignment:.leading,spacing:8){
                    Text(item.name).font(.headline)
                    HStack(spacing:2) {
                        ForEach(0..<10,id:\.self){n in
                            Image(systemName:n<star ? "star.fill":"star").foregroundStyle(n<star ? Color.yellow:Color.secondary)
                        }
                    }.font(.caption).minimumScaleFactor(0.6).accessibilityLabel("\(star)성")
                }
            }
            if star>=10 {Label("최고 등급",systemImage:"star.fill").foregroundStyle(.yellow)}
            else {
                if !alternate.isEmpty {
                    Picker("재료 조합",selection:$replacement) {
                        Text("기본").tag("")
                        ForEach(alternate){place in Text(place.name).tag(place.id)}
                    }.frame(minHeight:40).tint(.mint)
                }
                ForEach(invoice.cost.keys.sorted(),id:\.self){part in
                    let count=s.minerals[part] ?? 0
                    let need=invoice.cost[part] ?? 0
                    let region=String(part.prefix(while:{$0 != "/"}))
                    HStack {
                        VStack(alignment:.leading,spacing:3){
                            Text(c.material(part))
                            Text(c.title(region)).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(count) / \(need)").monospacedDigit().foregroundStyle(count>=need ? Color.mint:Color.orange)
                    }.font(.subheadline)
                }
                if invoice.left>0 {Text("최대 \(invoice.left)회 이내 성공").font(.caption).foregroundStyle(.secondary)}
                Button("\(star+1)성 강화   \(invoice.chance)%"){confirm=true}.buttonStyle(OrchardPill(fill:.yellow)).disabled(!affordable)
            }
        }.cottagePanel()
    }
}
