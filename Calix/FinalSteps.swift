import SwiftUI

struct FinalSteps:View {
    let store:CottageStore
    let zone:Int
    @State private var selection:Int?
    @State private var theatre=false
    private var span:Range<Int>{[0..<4,4..<6,6..<8][zone]}
    private var s:Cottage{store.state}
    private var stage:Int {selection ?? min(span.upperBound-1,max(span.lowerBound,s.route))}
    private var leg:DeskRow {
        let legs=s.routeState.subtree("legs").array
        return legs.indices.contains(stage) ? legs[stage].object:[:]
    }
    private var verified:Bool{stage<s.route}
    private var color:Color{[Color(red:1,green:0.59,blue:0.54),Color.white,Color.yellow][zone]}
    private var allowed:Bool{verified || s.eligible(stage)}
    var body:some View{
        VStack(alignment:.leading,spacing:16) {
            ZStack(alignment:.bottomLeading) {
                PlaceArt(key:"route-"+JourneyTitle.backdrop[zone],limit:1050).scaledToFit()
                LinearGradient(colors:[.clear,.black.opacity(0.87)],startPoint:.center,endPoint:.bottom)
                VStack(alignment:.leading,spacing:5) {
                    Text(["RISKY SECTOR","GENESIS","HOMEWARD BOUND"][zone]).font(.caption2.bold()).tracking(3).foregroundStyle(color)
                    Text(JourneyTitle.finale[zone]).font(.largeTitle.bold()).foregroundStyle(.white)
                }.padding()
            }.clipShape(.rect(cornerRadius:20))
            VStack(spacing:5){
                ForEach(span,id:\.self){i in
                    Button{selection=i}label:{
                        HStack(spacing:14) {
                            Image(systemName:i<s.route ? "checkmark.circle.fill":s.eligible(i) ? "play.circle":"lock")
                                .frame(width:24).foregroundStyle(color)
                            Text(JourneyTitle.title[i]).font(.headline)
                            Spacer()
                            Text("\(i+1) / 8").font(.caption.monospacedDigit())
                        }.padding(.horizontal,12).frame(minHeight:52).background(color.opacity(stage==i ? 0.15:0),in:.rect(cornerRadius:14))
                    }.buttonStyle(.plain).accessibilityAddTraits(stage==i ? .isSelected:[])
                }
            }
            if !verified {
                Text("진입 조건").font(.headline)
                ForEach(leg.subtree("goals").array.indices,id:\.self){i in
                    let goal=leg.subtree("goals").array[i].object
                    condition(JourneyTitle.criteria[goal.field("key")] ?? goal.field("key"),goal)
                }
                if stage==6{
                    ForEach(s.routeState.subtree("relics").array.indices,id:\.self){i in
                        let relic=s.routeState.subtree("relics").array[i].object
                        condition(relic.field("id")=="lock" ? "창세의 자물쇠":"창세의 열쇠",relic)
                    }
                }
                if stage>s.route {Text("앞선 단계를 먼저 완료하세요.").foregroundStyle(.secondary)}
            } else {
                Button(s.background==JourneyTitle.key[stage] ? "과수원 배경 적용 중":"과수원 배경으로 설정"){
                    _=store.send(RoomChange("background",JourneyTitle.key[stage]))
                }.disabled(s.background==JourneyTitle.key[stage]).frame(minHeight:44)
            }
            Button(verified ? "연출 다시 보기":"진입"){theatre=true}.buttonStyle(OrchardPill(fill:color)).disabled(!allowed)
        }.fullScreenCover(isPresented:$theatre){VoyageTheatre(store:store,stage:stage)}
    }
    private func condition(_ title:String,_ goal:DeskRow)->some View {
        let current=goal.number("value")
        let target=max(1,goal.number("target"))
        return VStack(alignment:.leading,spacing:6){
            LabeledContent(title,value:"\(current) / \(target)").font(.subheadline)
            ProgressView(value:Double(min(target,max(0,current))),total:Double(target)).tint(color)
        }
    }
}
extension Cottage {
    func eligible(_ step:Int)->Bool {
        let legs=routeState.subtree("legs").array
        guard step==route,step==routeState.number("recorded"),level>=30,legs.indices.contains(step),legs[step].object.yes("ready") else{return false}
        let leg=legs[step].object,goals=leg.subtree("goals").array
        guard !goals.isEmpty,goals.count==leg.number("required"),
              goals.allSatisfy({$0.object.number("target")>0 && $0.object.number("value") >= $0.object.number("target")}) else{return false}
        if step==6 {
            let relics=routeState.subtree("relics").array
            return Set(relics.map{$0["id"].string}) == Set(["lock","key"]) && relics.allSatisfy{$0.object.yes("owned")}
        }
        return true
    }
}
private struct Reel {
    let key:String
    let art:String
    let duration:Int
    let subtitle:String
    init(_ key:String,_ art:String,_ duration:Int,_ subtitle:String=""){self.key=key;self.art=art;self.duration=duration;self.subtitle=subtitle}
    static let chapters:[[Reel]]=[
        [
            Reel("record","route-redshift.webp",4600,""),
            Reel("redshift","route-redshift.webp",5400,"마지막 별빛이 멀어집니다.")
        ],
        [
            Reel("fading-horizon","route-fading-horizon.webp",5200,""),
            Reel("last-transmission","route-silence.png",3900,"마지막 교신이 끊겼습니다."),
            Reel("last-orchard","route-orchard-twilight.webp",4500,"평소처럼 노트를 꺼내자, 과일이 책상 위를 두 번 두드렸습니다."),
            Reel("memory-plea","route-orchard-notebook.webp",0,""),
            Reel("seed","route-orchard-notebook.webp",5800,"과일은 노트 안쪽에 씨앗 하나를 밀어 넣었습니다."),
            Reel("imprint","route-orchard-notebook.webp",4000,"함께한 날들의 기억이 씨앗 속에 잠겼습니다."),
            Reel("farewell","route-farewell.webp",7000,""),
            Reel("last-page","route-orchard-notebook.webp",2400,""),
            Reel("gate-collapse","route-broken-gate.webp",880,""),
            Reel("falling-weight","route-falling-weight.webp",760,""),
            Reel("observatory-collapse","route-falling-observatory.webp",1200,""),
            Reel("broken-measure","route-broken-measure.webp",2450,""),
            Reel("failing-lamp","route-failing-lamp.webp",830,""),
            Reel("orchard-collapse","route-orchard-shattered.webp",2400,""),
            Reel("falling-roots","route-falling-roots.webp",900,""),
            Reel("broken-orbits","route-broken-orbits.webp",1300,""),
            Reel("torn-atmosphere","route-torn-atmosphere.webp",1050,""),
            Reel("breaking-galaxy","route-breaking-galaxy.webp",1750,""),
            Reel("extinction","route-extinction.webp",7900,"마지막 별이 꺼졌습니다.")
        ],
        [
            Reel("void-trace","route-nothingness.webp",3200,""),
            Reel("nothing","",3500,"")
        ],
        [
            Reel("seal","route-seedlight.png",0,""),
            Reel("gather","route-seedlight.png",2200,""),
            Reel("collapse","route-zero.webp",2600,""),
            Reel("singularity","",1850,""),
            Reel("creation","route-creation-hands.webp",6200,""),
            Reel("expansion","route-bang.webp",5100,""),
            Reel("glow","route-bang.webp",3500,"")
        ],
        [
            Reel("defy","route-sovereign.png",0,""),
            Reel("cut","route-sovereign.png",2350,""),
            Reel("deep","route-deep.webp",6600,"제1일"),
            Reel("vault","route-waters.webp",6100,"제2일"),
            Reel("landfall","route-earth.webp",8200,"제3일"),
            Reel("lamps","route-lamps.webp",6900,"제4일"),
            Reel("first-stars","route-creation-stars.webp",6900,"어둠 속에서 첫 별이 빛납니다.")
        ],
        [
            Reel("shoals","route-shoals.webp",7600,"제5일"),
            Reel("likeness","route-likeness.webp",9800,"제6일"),
            Reel("rest","route-likeness.webp",6700,"제7일"),
            Reel("guard","route-fate-seed.png",0,""),
            Reel("release","route-fate-seed.png",2650,""),
            Reel("sowing","route-creation-garden.webp",3200,""),
            Reel("new-world","route-creation-garden.webp",5200,"새 정원의 흙에, 노트에 남은 씨앗을 심었습니다."),
            Reel("dawn","route-creation-garden.webp",6800,"처음 키웠던 토마토가 새 세계에서도 고개를 내밀었습니다.")
        ],
        [
            Reel("echo","route-orchard-twilight.webp",5300,"여기서 같이 보낸 날들 있잖아. 다음 세상에도 가져가 줄래?"),
            Reel("align","route-orchard-notebook.webp",0,""),
            Reel("unseal","route-orchard-notebook.webp",3050,""),
            Reel("notebook","route-notebook-open.png",0,""),
            Reel("signal","route-receiver.png",4900,"지구에서 답이 왔습니다."),
            Reel("stops","route-receiver.png",0,"")
        ],
        [
            Reel("waypoint0","",3350,""),
            Reel("waypoint1","",3350,""),
            Reel("waypoint2","",3350,""),
            Reel("returning","route-reentry.png",4700,""),
            Reel("hatch","route-clearing.png",4200,""),
            Reel("land","route-welcome.png",6300,""),
            Reel("archive","route-archive.webp",6200,""),
            Reel("reunion","route-archive.webp",0,""),
            Reel("greeting","route-archive.webp",0),
            Reel("achievement","route-archive.webp",0,"")
        ]
    ]
}

private struct VoyageTheatre:View {
    let store:CottageStore
    let stage:Int
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @State private var page = -1
    @State private var paused=false
    @State private var stops=[String]()
    @State private var sent=false
    private var route:DeskRow {store.state.routeState}
    private var reel:[Reel]{Reel.chapters[stage]}
    private var shot:Reel{page<0 ? Reel("title","route-"+JourneyTitle.art[stage],3100):reel[page]}
    private var gana:Bool {store.state.who=="gana"}
    private var isEnd:Bool {page==reel.count-1}
    private var paths:[String]{stage<store.state.route ? route.subtree("stops").strings:stops}
    private var art:String {
        if shot.key=="nothing" || shot.key=="singularity"{return ""}
        if shot.key.hasPrefix("waypoint"),let i=Int(shot.key.suffix(1)),paths.indices.contains(i){return paths[i]}
        if ["reunion","greeting","achievement"].contains(shot.key) {return gana ? "route-clearing.png":"route-reunion-clone.webp"}
        if shot.key=="farewell" && gana {return "route-orchard-twilight.webp"}
        return shot.art
    }
    private var line:String {
        switch shot.key{
        case "record":return "\(route.number("totalMinutes")/60)시간 \(route.number("totalMinutes")%60)분"
        case "memory-plea":return "여기서 같이 보낸 날들 있잖아. 다음 세상에도 가져가 줄래?"
        case "farewell":return gana ? "그 씨앗은 가져가요. 우리가 돌아갈 곳을 하나는 남겨둬야죠.":"씨앗은 꼭 챙겨요. 다시 만나면, 다 키워 놓았는지 보러 갈 거예요."
        case "reunion":return gana ? "안녕하세요! 오늘부터 함께 공부하게 된 가나예요.":"안녕하세요! 오늘부터 함께 공부하게 된 클로네 로랑이에요."
        case "greeting":return "어라…… 우리 어디서 만난 적 있나요?"
        case "achievement":return "만물의 성배\n세계가 사라진 뒤에도 남은 것."
        case "seal":return "창세의 자물쇠"
        case "align":return "창세의 열쇠"
        default:return shot.key.hasPrefix("waypoint") ? store.catalog.title(art):shot.subtitle
        }
    }
    var body:some View {
        VStack(spacing:16) {
            HStack {
                Button("닫기"){dismiss()}.frame(minWidth:48,minHeight:44)
                Spacer();Text("\(page+2) / \(reel.count+1)").font(.caption.monospacedDigit())
                Spacer()
                Button{paused.toggle()}label:{Image(systemName:paused || reduce ? "play.fill":"pause.fill").frame(width:44,height:44)}
                    .disabled(reduce).accessibilityLabel(paused ? "계속":"일시정지")
            }
            Spacer(minLength:0)
            if !art.isEmpty {
                PlaceArt(key:art,limit:1400).scaledToFit()
                    .overlay(alignment:.bottomTrailing){
                        if gana && ["farewell","reunion","greeting"].contains(shot.key) {CottageFriend(who:"gana",beat:store.reaction,size:116)}
                        if ["memory-plea","last-orchard","echo"].contains(shot.key) {EquippedFruit(grape:store.visibleGrape,tier:store.activeTier,gear:store.state.gear,size:80)}
                    }.accessibilityHidden(true)
                    .id(art).transition(.opacity)
            }
            if shot.key=="title"{
                Text(JourneyTitle.subtitle[stage]).font(.caption.bold()).tracking(2.5).foregroundStyle(stage<4 ? .orange:.white)
                Text(JourneyTitle.title[stage]).font(.title.bold())
            }
            if shot.key=="achievement" {Text("CALIX OMNIUM").tracking(3).font(.title2.bold()).foregroundStyle(.yellow)}
            if shot.key=="stops" {waypoints}
            if shot.key=="notebook" {notebook}
            if !line.isEmpty {Text(line).font(.headline).lineSpacing(5).multilineTextAlignment(.center).frame(maxHeight:164).accessibilityAddTraits(.isHeader)}
            Spacer(minLength:0)
            HStack {
                Button("이전"){paused=true;page=max(-1,page-1)}.frame(width:66,height:48).disabled(page<0)
                Button(isEnd ? "완료":"다음"){advance()}.buttonStyle(OrchardPill(fill:.white))
                    .disabled(sent || (shot.key=="stops" && paths.count != 3))
            }
        }.padding(.horizontal,18).background(.black).preferredColorScheme(.dark)
        .onChange(of:phase){_,new in if new != .active {paused=true}}
        .task(id:"\(page)/\(paused)/\(reduce)/\(phase == .active)") {
            guard !paused,!reduce,phase == .active,shot.duration>0,!isEnd else{return}
            try? await Task.sleep(for:.milliseconds(shot.duration))
            if !Task.isCancelled {advance()}
        }
    }
    private func advance(){
        if isEnd {
            guard !sent else{return}
            sent=true
            if store.state.route==stage{_=store.send(RoomChange("world_end",.map(["stage":.whole(stage),"stops":.names(paths)])))}
            dismiss()
        } else {withAnimation(reduce ? nil:.easeInOut(duration:0.32)){page+=1}}
    }
    private var notebook:some View {
        let rows=route.subtree("notebook").array
        return ScrollView {
            LazyVStack{
                Text("공부한 시간").font(.headline)
                ForEach(rows.indices,id:\.self){i in
                    let entry=rows[i].object
                    LabeledContent(entry.field("day"),value:"\(entry.number("seconds")/60)분")
                }
            }
        }
    }
    private var waypoints:some View {
        VStack {
            Text("귀환 기항지 \(paths.count) / 3").font(.headline)
            ScrollView{
                LazyVGrid(columns:[GridItem(.adaptive(minimum:106))]){
                    ForEach(store.catalog.chapters.flatMap(\.destinations)){location in
                        Button {
                            if stops.contains(location.id){stops.removeAll{$0==location.id}}
                            else if stops.count<3{stops.append(location.id)}
                        }label:{
                            Text(location.name).font(.footnote).frame(maxWidth:.infinity,minHeight:46)
                                .background(Color.mint.opacity(paths.contains(location.id) ? 0.44:0.09),in:.rect(cornerRadius:12))
                        }.disabled(store.state.route>stage)
                    }
                }
            }
        }
    }
}
