import SwiftUI

enum JourneyTitle {
    static let key=["final-redshift","final-horizon","final-nothingness","final-zero","final-stars","final-garden","final-signal","returned-orchard","first-sky"]
    static let title=["최후의 적색편이","무의 지평선","Nothingness","시공의 영점","첫 별의 점화","태초의 정원","지구의 반송파","첫 나무 아래","태초의 하늘"]
    static let subtitle=["RED LIMIT","THE FADING HORIZON","NOTHINGNESS","THE BIG BANG","FIRST LIGHT","THE FIRST GARDEN","CARRIER ACQUIRED","TOUCHDOWN"]
    static let art=["redshift.webp","fading-horizon.webp","nothingness.webp","zero.webp","creation-stars.webp","creation-garden.webp","receiver.png","clearing.png","deep.webp"]
    static let criteria=["balanced":"집중 10분과 휴식 1분을 채운 날","terms":"시간표를 작성한 학기","rest":"1분 이상 휴식한 날","study":"10분 이상 집중한 날","care":"먹이 또는 쓰다듬기 일수","tasks":"학사 일정 및 체크리스트 완료","review":"10분 이상 복습한 날","bond":"어시스턴트 호감도 등급","finds":"수집품을 발견한 항로 지역","collection":"보유 아이템 종류","subjects":"집중한 학습 항목 종류","steady":"2시간 이상 집중한 날","checklist":"완료한 체크리스트","decor":"한 방에 배치한 가구 종류"]
    static let finale=["적색종말","창세","귀환"]
    static let backdrop=["red-chart.webp","genesis-chart.webp","clearing.png"]
    static let pins:[[[CGFloat]]]=[
        [[14,76],[36,58],[61,76],[84,49],[62,26],[32,19]],

  [[16, 69], [35, 47], [24, 23], [51, 30], [62, 69], [82, 47]],
  [[15, 60], [32, 72], [36, 39], [55, 53], [67, 22], [83, 41]],
  [[15, 59], [30, 31], [44, 58], [63, 74], [81, 49], [65, 22]],
  [[17, 30], [37, 22], [62, 34], [42, 58], [67, 70], [84, 48]],
  [[17, 65], [34, 44], [52, 65], [75, 55], [82, 24], [56, 23]],

    ]
}
struct JourneyMap:View {
    @Bindable var store:CottageStore
    @State private var chapter=0
    @State private var selected=""
    @State private var firstBoarding=false
    @State private var launching=false
    @State private var initialized=false
    private var s:Cottage{store.state}
    private var c:CottageCatalogue{store.catalog}
    private var endReady:Bool{(!s.routeState.isEmpty || s.route>0) && s.level>=30 && s.canVisit("atrium-omnium",in:c)}
    private var universe:[Int]{
        [0]+c.chapters.indices.compactMap{i in c.chapters[i].destinations.contains{s.canVisit($0.id,in:c)} ? i+1:nil}
    }
    private var places:[String]{chapter==0 ? CottageCatalogue.regionKeys:(1...5).contains(chapter) ? c.chapters[chapter-1].destinations.filter{s.canVisit($0.id,in:c)}.map(\.id):[]}
    private var key:String{places.contains(selected) ? selected:places.first ?? "orchard"}
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        ForEach(universe,id:\.self){i in
                            chapterButton(i,i==0 ? "과수원":c.chapters[i-1].name,.mint)
                        }
                        if endReady {
                            ForEach(0..<3,id:\.self){i in
                                if s.route>=[0,4,6][i] {chapterButton(i+6,JourneyTitle.finale[i],[Color.red,Color.white,Color.yellow][i])}
                            }
                        }
                    }
                }
                if chapter<6 {chart;placeCard;linkedBackground}
                else if endReady {FinalSteps(store:store,zone:chapter-6).id(chapter)}
            }.padding().frame(maxWidth:762)
        }
        .onAppear{
            if !initialized {
                chapter=universe.contains((c.bySky[s.sky]?.chapter ?? -1)+1) ? (c.bySky[s.sky]?.chapter ?? -1)+1:0
                selected=s.regionID;initialized=true
            }
        }
        .fullScreenCover(isPresented:$launching){
            BoardingCast(store:store,destination:key) {
                if firstBoarding {
                    guard store.send(RoomChange("space_departure")) else{launching=false;return}
                    _=store.send(RoomChange("space",key))
                }
                launching=false
            }
        }
    }
    private func chapterButton(_ i:Int,_ title:String,_ tint:Color)->some View {
        Button {
            chapter=i;selected=""
        } label:{
            Text(title).font(.subheadline.weight(.semibold)).padding(.horizontal,15).frame(minHeight:44)
                .foregroundStyle(i==chapter ? Color.black:tint)
                .background(i==chapter ? tint:tint.opacity(0.1),in:Capsule())
        }.buttonStyle(.plain).accessibilityAddTraits(chapter==i ? .isSelected:[])
    }
    private func at(_ i:Int,_ size:CGSize)->CGPoint {
        let pins=JourneyTitle.pins[chapter]
        let p=pins.indices.contains(i) ? pins[i]:[50,50]
        return CGPoint(x:size.width*p[0]/100,y:size.height*p[1]/100)
    }
    private var chart:some View {
        let nodes=Array(places.prefix(6))
        return Color.clear.aspectRatio(1.53,contentMode:.fit)
            .background {PlaceArt(key:"map-"+CottageCatalogue.pictures[chapter],limit:1080).scaledToFill()}
            .overlay {
                GeometryReader {box in
                    Color.black.opacity(0.27)
                    Path{path in
                        for i in nodes.indices {
                            let p=at(i,box.size)
                            if i==0{path.move(to:p)}else{path.addLine(to:p)}
                        }
                    }.stroke(.white,style:StrokeStyle(lineWidth:1.6,lineCap:.round,dash:chapter==0 ? [4,5]:[]))
                    ForEach(nodes.indices,id:\.self){i in
                        let id=nodes[i]
                        let allowed=s.canVisit(id,in:c)
                        Button{selected=id}label:{
                            Group {
                                if !allowed {Image(systemName:"lock.fill")}
                                else if id==s.regionID {Image(systemName:"house.fill")}
                                else{Text("\(i+1)").monospacedDigit()}
                            }.font(.footnote.bold()).foregroundStyle(id==key ? Color.black:Color.white)
                                .frame(width:29,height:29).background(id==key ? Color.mint:Color.black.opacity(0.78),in:Circle())
                                .overlay{Circle().stroke(.white.opacity(0.83))}
                                .frame(width:46,height:46).contentShape(Circle())
                        }.accessibilityLabel(allowed ? c.title(id):"잠긴 지역 \(i+1)").accessibilityAddTraits(id==key ? .isSelected:[])
                            .position(at(i,box.size))
                    }
                }
            }.clipShape(.rect(cornerRadius:18))
    }
    @ViewBuilder private var placeCard:some View {
        if s.canVisit(key,in:c){
            VStack(alignment:.leading,spacing:12) {
                PlaceArt(key:key).scaledToFit().clipShape(.rect(cornerRadius:14))
                HStack {
                    Text(c.title(key)).font(.title3.bold());Spacer()
                    if let place=c.bySky[key]{Text(place.epithet).font(.caption).foregroundStyle(.mint)}
                }
                let count=s.owned.filter{c.item($0)?.target==key}.count
                Text("지역 수집품 \(count)개").font(.subheadline).foregroundStyle(.secondary)
                Button(s.regionID==key ? "현재 거주지":chapter>0 && !s.seenDeparture ? "첫 출항":"이곳으로 이사") {
                    if chapter>0 && !s.seenDeparture{firstBoarding=true;launching=true}
                    else {_=store.send(RoomChange(chapter==0 ? "region":"space",key))}
                }.buttonStyle(OrchardPill()).disabled(s.regionID==key)
                if chapter>0 {
                    Button(s.background==key ? "과수원 배경 적용 중":"과수원 배경으로 설정"){_=store.send(RoomChange("background",key))}.disabled(s.background==key).frame(maxWidth:.infinity,minHeight:44)
                    if s.seenDeparture {Button("첫 출항 다시 보기"){firstBoarding=false;launching=true}.frame(maxWidth:.infinity,minHeight:44)}
                }
            }.cottagePanel(12)
        } else {Label("과일 Lv. \(c.regions[key] ?? 1)에 해금",systemImage:"lock.fill").cottagePanel()}
    }
    @ViewBuilder private var linkedBackground:some View {
        if !s.background.isEmpty {Button("과수원 배경을 거주지에 맞추기"){_=store.send(RoomChange("background"))}.frame(maxWidth:.infinity,minHeight:44)}
        if s.route>=4 {Button(s.background=="first-sky" ? "태초의 하늘 적용 중":"태초의 하늘 적용"){_=store.send(RoomChange("background","first-sky"))}.disabled(s.background=="first-sky").frame(maxWidth:.infinity,minHeight:44)}
    }
}
private struct BoardingCast:View {
    let store:CottageStore
    let destination:String
    let finish:()->Void
    @Environment(\.dismiss) private var dismiss
    @State private var page=0
    var body:some View {
        VStack(spacing:16) {
            HStack {
                Button("닫기"){dismiss()}.frame(minHeight:44);Spacer()
                Text("첫 출항  \(page+1) / 4").font(.caption.monospacedDigit())
            }
            Spacer()
            if store.state.who=="clone",let art=CottagePictures.tile("departure.webp",col:2,row:2,index:page){
                Image(decorative:art,scale:1).resizable().scaledToFit()
            } else {
                PlaceArt(key:[store.state.region,"route-reentry.png","route-creation-stars.webp",destination][page]).scaledToFit()
                    .overlay(alignment:.bottomLeading){CottageFriend(who:store.state.who,beat:store.reaction,size:98)}
            }
            Text(["탑승","이륙","대기권 상승","궤도 진입"][page]).font(.title.bold())
            Spacer()
            HStack {
                Button("이전"){page=max(0,page-1)}.disabled(page==0).frame(width:78,height:48)
                Button(page==3 ? "완료":"다음"){if page<3 {page+=1}else{finish()}}.buttonStyle(OrchardPill())
            }
        }.padding().background(.black).preferredColorScheme(.dark)
    }
}
