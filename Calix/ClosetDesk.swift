import SwiftUI

extension StudyDeskData {
    func regalia(linked:Bool)->[String:String] {
        if !linked {return personalStyle ?? [:]}
        var slots=records.subtree("workshop")["styles"].object.mapValues(\.string)
        for edit in edits.values where edit.kind=="style" {slots[edit.id]=edit.value?.field("choice") ?? ""}
        return slots
    }
    mutating func choose(_ slot:String,_ choice:String,linked:Bool){
        if !linked {
            var slots=personalStyle ?? [:];slots[slot]=choice;personalStyle=slots;return
        }
        let key="style/"+slot
        if records.subtree("workshop")["styles"][slot].string==choice && sent[key]==nil{edits[key]=nil}
        else{save("style",["id":.text(slot),"choice":.text(choice)])}
        conflicts[key]=nil
    }
}

private extension Color {
    init(ink:String) {
        let n=Int(ink.drop(while:{$0=="#"}),radix:16) ?? 0x48dfbd
        self.init(red:Double((n>>16)&255)/255,green:Double((n>>8)&255)/255,blue:Double(n&255)/255)
    }
}
private extension OrchardMark {
    var glow:Color {Color(ink:colors?.first ?? "#ade8de")}
    var ink:Color {Color(ink:colors?.dropFirst().first ?? "#16292a")}
    var edge:Color {Color(ink:colors?.last ?? "#428d88")}
    var glyph:String{
        switch icon{
        case "Aperture":"camera.aperture"
        case "CalendarHeart":"calendar.badge.checkmark"
        case "InfinityIcon":"infinity"
        case "Compass","MapPin":"location.north.fill"
        case "BookOpen","LibraryBig":"book.fill"
        case "Gem","Eclipse":"diamond.fill"
        case "Trophy":"trophy.fill"
        case "Hourglass":"hourglass"
        case "Cherry","Apple","Banana":"carrot.fill"
        case "Flower2":"camera.macro"
        case "KeyRound","LockKeyhole":"key.fill"
        case "Feather","Bird":"bird.fill"
        case "Snowflake":"snowflake"
        case "MoonStar":"moon.stars.fill"
        case "Sunrise":"sunrise.fill"
        case "Sunset":"sunset.fill"
        case "Castle":"building.columns.fill"
        case "Orbit","Telescope":"globe"
        case "Flame":"flame.fill"
        case "CookingPot":"frying.pan.fill"
        case "Trees","TreeDeciduous","TreePine":"tree.fill"
        case "Radio":"radio.fill"
        case "Waves":"water.waves"
        case "Crown","Laurel":"crown.fill"
        case "Film":"film"
        case "Leaf","Sprout":"leaf.fill"
        case "Bookmark":"bookmark.fill"
        case "Heart","HeartHandshake","Handshake":"heart.fill"
        case "Archive":"archivebox.fill"
        case "Coffee":"cup.and.saucer.fill"
        case "ShoppingBasket":"basket.fill"
        case "Clock4":"clock.fill"
        case "Footprints":"figure.walk"
        case "Ticket":"ticket.fill"
        case "Bed":"bed.double.fill"
        case "Mail":"envelope.fill"
        case "Check":"checkmark.seal.fill"
        default:"sparkles"
        }
    }
    var tint:Color {
        guard slots==nil else{return glow}
        switch group{
        case "하드코어":return .orange
        case "돌봄":return .pink
        case "집중":return .mint
        case "시간":return .cyan
        case "복습":return .blue
        case "성장 단계":return .green
        default:return .purple
        }
    }
}
struct StyleHeader:View {
    let name:String
    let level:Int
    let book:HonorBook?
    let slots:[String:String]
    var detailed=false
    var scenery:String?
    private var title:OrchardMark?{book?.mark(.title,slots)}
    private var frame:OrchardMark?{book?.mark(.frame,slots)}
    private var plate:OrchardMark?{book?.mark(.nameplate,slots)}
    var body:some View {
        HStack(spacing:14){
            ZStack{
                Circle().fill(.black.opacity(0.26))
                Image("Pet\(min(29,max(0,level-1)))").interpolation(.none).resizable().scaledToFit().padding(8)
                Circle().strokeBorder(
                    AngularGradient(colors:[frame?.edge ?? .mint,frame?.glow ?? .white,frame?.edge ?? .mint],center:.center),
                    lineWidth:frame==nil ? 1:2)
                if let frame {
                    Image(systemName:frame.glyph).font(.caption).foregroundStyle(frame.glow)
                        .padding(5).background(frame.ink,in:.circle).offset(y:detailed ? 30:21)
                }
            }.frame(width:detailed ? 68:48,height:detailed ? 68:48).accessibilityHidden(true)
            VStack(alignment:.leading,spacing:6){
                HStack{
                    Text(name.isEmpty ? "Calix":name).font(.headline).lineLimit(1)
                    Text("Lv. \(level)").font(.caption.weight(.medium)).foregroundStyle(Color.white.opacity(0.65)).fixedSize()
                }
                if let title {Label(title.name,systemImage:title.glyph).font(.subheadline.bold()).foregroundStyle(title.glow)}
                else {Text("칭호 선택").font(.subheadline).foregroundStyle(Color.mint)}
            }
            Spacer(minLength:2)
            if !detailed{Image(systemName:"chevron.right").font(.caption)}
        }.padding(detailed ? 20:14).foregroundStyle(.white)
        .background(LinearGradient(colors:[frame?.ink ?? Color(ink:"#183440"),plate?.ink ?? Color(ink:"#191827")],startPoint:.topLeading,endPoint:.bottomTrailing).opacity(scenery==nil ? 1:0.65),in:.rect(cornerRadius:20))
        .background{if let scenery,let art=CottagePictures.fetch(scenery,maxWidth:760){Image(uiImage:art).resizable().scaledToFill()}}
        .clipShape(.rect(cornerRadius:20))
        .overlay{RoundedRectangle(cornerRadius:20).strokeBorder((frame?.edge ?? .white).opacity(frame==nil ? 0.1:0.56))}
    }
}

struct ClosetDesk:View {
    @Bindable var store:CottageStore
    @State private var tab=HonorTab.title
    @State private var group=""
    @State private var search=""
    @State private var earnedOnly=false
    @State private var inspecting:OrchardMark?
    private var game:Cottage{store.state}
    private var selected:[String:String]{store.library.desk.regalia(linked:game.hasPC)}
    private var rows:[OrchardMark]{
        guard let book=store.honors else{return []}
        return tab == .medals ? book.medals:book.out.filter{$0.fits(tab)}
    }
    private var groups:[String]{rows.reduce(into:[String]()){array,item in if !array.contains(item.group){array.append(item.group)}}}
    private var visible:[OrchardMark]{
        rows.filter{r in (group=="" || r.group==group) && (!earnedOnly || r.ok) &&
            (search.isEmpty || r.name.localizedCaseInsensitiveContains(search) || (r.source ?? "").localizedCaseInsensitiveContains(search))}
    }
    var body:some View{
        ScrollView{
            LazyVStack(alignment:.leading,spacing:15,pinnedViews:[.sectionHeaders]){
                if let book=store.honors{
                    StyleHeader(name:store.library.data.preferences.nickname,level:game.level,book:book,slots:selected,detailed:true,scenery:VistaEntry.pick("profile",store))
                    Section {
                        if tab == .medals{trials}
                        HStack {
                            Menu{
                                Picker("분류",selection:$group){
                                    Text("전체").tag("")
                                    ForEach(groups,id:\.self){Text($0).tag($0)}
                                }
                            }label:{Label(group.isEmpty ? "전체":group,systemImage:"line.3.horizontal.decrease.circle").frame(minHeight:42)}
                            Spacer()
                            Toggle("획득",isOn:$earnedOnly).fixedSize()
                        }.font(.subheadline.bold()).tint(.mint)
                        if tab != .medals,let id=selected[tab.slot],!id.isEmpty{
                            Button{select(nil)}label:{Label(tab == .title ? "자동 선택으로 변경":"기본으로 변경",systemImage:"arrow.counterclockwise")}
                                .font(.subheadline)
                        }
                        if visible.isEmpty {ContentUnavailableView.search(text:search)}
                        ForEach(visible){mark in card(mark)}
                    } header:{
                        Picker("종류",selection:$tab){ForEach(HonorTab.allCases){Text(LocalizedStringKey($0.rawValue)).tag($0)}}
                            .pickerStyle(.segmented).padding(.vertical,8).background(.regularMaterial,in:.rect(cornerRadius:14))
                    }
                } else {
                    ContentUnavailableView("꾸미기 목록을 열 수 없습니다",systemImage:"tshirt")
                    Button("다시 시도"){store.readHonors()}
                }
            }.padding(.horizontal).padding(.vertical,12)
        }
        .searchable(text:$search,placement:.navigationBarDrawer(displayMode:.automatic),prompt:"이름, 획득처")
        .onChange(of:tab){_,_ in search="";group="";earnedOnly=false}
        .onAppear{
            store.readHonors()
            #if DEBUG
            if CalixScreenshot.page=="medals"{tab = .medals}
            #endif
        }
        .sheet(item:$inspecting){mark in
            VStack(spacing:16){
                Image(systemName:mark.glyph).font(.largeTitle).foregroundStyle(mark.tint)
                Text(mark.name).font(.title3.bold())
                if let source=mark.source,!source.isEmpty{Text(source)}
                if !mark.goal.isEmpty{Text(mark.goal).multilineTextAlignment(.center).foregroundStyle(.secondary)}
                if !mark.ok{ProgressView(value:mark.fill).tint(.mint)}
                if tab != .medals && mark.ok{
                    Button("적용"){select(mark);inspecting=nil}.buttonStyle(OrchardPill())
                }
                Button("닫기"){inspecting=nil}
            }.padding(24).presentationDetents([.medium,.large])
        }
    }
    @ViewBuilder private var trials:some View{
        let ledger=store.ledger
        VStack(alignment:.leading,spacing:12){
            HStack{Text("Hyper").font(.headline);Spacer();Text("서약 \(ledger.number("oath")) / 3").font(.caption)}
            ForEach(Array(ledger.subtree("trials").array.enumerated()),id:\.offset){i,t in
                let x=t.object,d=x.number("longDays"),target=x.number("days"),w=x.number("qualifiedWeeks"),weeks=x.number("weeks")
                VStack(alignment:.leading,spacing:5){
                    HStack{
                        Text(["I","II","III"][min(2,i)]).font(.headline)
                        Text("4시간 집중 \(d)/\(target)일 또는 주 \(x.number("hours"))시간 \(w)/\(weeks)주").font(.caption)
                        Spacer()
                        if x.yes("unlocked"){Image(systemName:"checkmark.seal.fill").foregroundStyle(.mint)}
                    }
                    ProgressView(value:min(1,max(Double(d)/Double(max(target,1)),Double(w)/Double(max(weeks,1))))).tint(.mint)
                }
            }
            Text("주간 기록은 30분 이상 집중한 날이 3일 이상일 때 집계합니다.").font(.caption).foregroundStyle(.secondary)
        }.cottagePanel()
    }
    private func card(_ row:OrchardMark)->some View{
        let chosen=tab != .medals && store.honors?.mark(tab,selected)?.id==row.id
        return Button{inspecting=row}label:{
            HStack(spacing:12){
                Image(systemName:row.glyph).font(.title3).foregroundStyle(row.ok ? row.tint:Color.gray)
                    .frame(width:46,height:46).background(row.slots==nil ? row.tint.opacity(0.12):row.ink,in:.circle)
                VStack(alignment:.leading,spacing:5){
                    Text(row.name).font(.subheadline.bold())
                    let hint=(row.source ?? "").isEmpty ? row.goal:(row.source ?? "")
                    if !hint.isEmpty{Text(hint).foregroundStyle(.secondary).font(.caption)}
                    if !row.ok{ProgressView(value:row.fill).tint(.mint)}
                }
                Spacer()
                if chosen || (tab == .medals && row.ok){Image(systemName:"checkmark.circle.fill").foregroundStyle(.mint)}
                else{Image(systemName:row.ok ? "chevron.right":"lock.fill").font(.caption).foregroundStyle(.secondary)}
            }.cottagePanel(13)
        }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected:[])
    }
    private func select(_ item:OrchardMark?){
        if let item, !item.ok || !item.fits(tab){return}
        if store.library.revise({$0.choose(tab.slot,item?.id ?? "",linked:game.hasPC)}) {store.haptic+=1}
        else {store.issue=RoomIssue.save.rawValue}
    }
}

struct VistaEntry:Identifiable {
    let id:String
    let title:String
    let days:Int
    let oath:Int
    init(_ id:String,_ name:String,_ days:Int=0,oath:Int=0){self.id=id;title=name;self.days=days;self.oath=oath}
    static let all:[Self]=[
        .init("orchard","과수원",1),.init("city","별빛 도시",7),.init("commute","비 오는 통학길",14),
        .init("river","달빛 강",30),.init("exam","기말 전날의 강의실",60),.init("overlook","소요산에서 내려다본 마을",90),
        .init("library","해진 도서관",150),.init("lastclass","마지막 수업 뒤",200),.init("temple","성배의 신전",365),
        .init("sealedArchive","봉인된 서고",oath:1),.init("starHall","별의 회랑",oath:2),.init("eternalTemple","영원의 신전",oath:3)
    ]
    func open(_ ledger:DeskRow)->Bool{days<=ledger.number("study_days") && oath<=ledger.number("oath")}
    var filename:String{"vista-"+id.lowercased()+(id=="sealedArchive" || id=="eternalTemple" ? ".png":".webp")}
    @MainActor static func pick(_ slot:String,_ store:CottageStore)->String? {
        let id=store.library.desk.regalia(linked:store.state.hasPC)[slot]
        guard let e=all.first(where:{$0.id==id}),e.open(store.ledger) else{return nil}
        return e.filename
    }
}
struct GardenAlbum:View {
    @Bindable var store:CottageStore
    @State private var slot="orchard"
    private var chosen:String {store.library.desk.regalia(linked:store.state.hasPC)[slot] ?? ""}
    var body:some View {
        ScrollView{
            VStack(alignment:.leading,spacing:14){
                Picker("위치",selection:$slot){Text("과수원").tag("orchard");Text("프로필").tag("profile")}.pickerStyle(.segmented)
                Button{select("")}label:{
                    HStack{
                        Label(slot=="orchard" ? "거주지와 같은 배경":"기본 색상",systemImage:slot=="orchard" ? "house":"paintpalette")
                        Spacer()
                        if chosen.isEmpty && (slot=="profile" || store.state.background.isEmpty) {Image(systemName:"checkmark.circle.fill")}
                    }.cottagePanel()
                }
                HStack{Text("집중 \(store.ledger.number("study_days"))일").bold();Spacer();Text("하루 10분 이상").foregroundStyle(.secondary)}.font(.subheadline)
                LazyVGrid(columns:[GridItem(.adaptive(minimum:147),spacing:12)],spacing:14){
                    ForEach(VistaEntry.all){entry in
                        let ok=entry.open(store.ledger)
                        let active=ok && chosen==entry.id && (slot=="profile" || store.state.background.isEmpty)
                        Button{select(entry.id)}label:{
                            VStack(alignment:.leading,spacing:7){
                                Color.clear.aspectRatio(1.66,contentMode:.fit)
                                    .overlay{
                                        if let art=CottagePictures.fetch(entry.filename,maxWidth:440){
                                            Image(uiImage:art).resizable().scaledToFill()
                                        }
                                    }.clipped().overlay{ if !ok {Color.black.opacity(0.54);Image(systemName:"lock.fill").foregroundStyle(.white)} }
                                    .clipShape(.rect(cornerRadius:14))
                                Text(entry.title).font(.subheadline.bold()).lineLimit(2)
                                if active {Label("적용 중",systemImage:"checkmark.circle.fill").font(.caption.bold()).foregroundStyle(.mint)}
                                else{Text(entry.oath>0 ? "서약 \(entry.oath)단계":"집중 \(entry.days)일").font(.caption).foregroundStyle(.secondary)}
                            }.frame(maxHeight:.infinity,alignment:.top)
                        }.buttonStyle(.plain).disabled(!ok)
                    }
                }
            }.padding()
        }.onAppear{store.readHonors()}
    }
    private func select(_ choice:String){
        if slot=="orchard",!store.state.background.isEmpty,!store.send(RoomChange("background")){return}
        guard store.library.revise({$0.choose(slot,choice,linked:store.state.hasPC)}) else{store.issue=RoomIssue.save.rawValue;return}
        store.haptic+=1
    }
}
