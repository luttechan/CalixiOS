import SwiftUI

enum CottagePage:String,Identifiable,CaseIterable {
    case closet="칭호와 배지", vista="배경 보관함", wardrobe="방 꾸미기", plans="건축 설계", chest="달빛 상자", map="여행 지도", craft="합성 공방", stars="별빛 강화", memory="추억 서랍", bond="호감도", preset="배치 보관함", look="펫 외형", library="소품 도감", notices="제작과 저작권"
    var id:Self{self}
    var symbol:String {
        switch self {
        case .closet:"rosette"
        case .vista:"photo"
        case .wardrobe:"sofa"
        case .plans:"square.3.layers.3d"
        case .chest:"gift"
        case .map:"map"
        case .craft:"wand.and.stars"
        case .stars:"sparkles"
        case .memory:"heart.text.square"
        case .bond:"heart"
        case .preset:"square.stack"
        case .look:"leaf"
        case .library:"book"
        case .notices:"info.circle"
        }
    }
    var color:Color {
        switch self{
        case .chest,.stars:.orange
        case .plans,.memory,.bond:.pink
        case .map,.look,.wardrobe:.mint
        default:.indigo
        }
    }
}
struct OrchardPill:ButtonStyle {
    var fill:Color = .mint
    func makeBody(configuration:Configuration)->some View {
        Caption(body:configuration.label,fill:fill,down:configuration.isPressed)
    }
    private struct Caption<Content:View>:View {
        let content:Content,fill:Color,down:Bool
        @Environment(\.isEnabled) var enabled
        init(body:Content,fill:Color,down:Bool){content=body;self.fill=fill;self.down=down}
        var body:some View {
            content.font(.subheadline.weight(.semibold)).foregroundStyle(Color.black.opacity(0.86))
                .padding(.horizontal,12).frame(maxWidth:.infinity,minHeight:46)
                .background(fill,in:.rect(cornerRadius:14)).opacity(!enabled ? 0.62:down ? 0.76:1)
                .contentShape(Rectangle())
        }
    }
}
extension View {
    func cottagePanel(_ gap:CGFloat=16)->some View {
        padding(gap).frame(maxWidth:.infinity,alignment:.leading)
            .background(.primary.opacity(0.065),in:.rect(cornerRadius:18))
            .overlay{RoundedRectangle(cornerRadius:18).stroke(.primary.opacity(0.055))}
    }
}
struct CottageDesk:View {
    let library:CalixLibrary
    var garden=false
    @State private var store:CottageStore?
    @State private var failed=false
    var body:some View {
        Group {
            if let store {CottageHome(store:store,garden:garden)}
            else if failed {ContentUnavailableView("소꿉집 로드 실패",systemImage:"shippingbox",description:Text("앱에 포함된 소재 파일을 확인할 수 없습니다."))}
            else {ProgressView("과수원 여는 중").frame(maxWidth:.infinity,maxHeight:.infinity)}
        }
        .task {
            guard store==nil else{return}
            let data=await Task.detached(priority:.userInitiated){CottageCatalogue.shared}.value
            if let data{store=CottageStore(library,data)}else{failed=true}
        }
    }
}
struct CottageHome:View {
    @Bindable var store:CottageStore
    let garden:Bool
    @State private var page:CottagePage?
    @State private var editing=false
    @State private var nameDraft=""
    @State private var nameSheet=false
    @State private var pendingRename=false
    @State private var feedAll=false
    @State private var seen=false
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.scenePhase) private var phase
    var state:Cottage {store.state}
    private var tiles:[CottagePage] {garden ? [.bond,.look,.map,.library]:[.wardrobe,.plans,.chest,.map,.craft,.stars,.memory,.preset,.library]}
    private func route(_ next:CottagePage){editing=false;page=next}
    var body:some View {
        ScrollView {
            VStack(spacing:16) {
                if garden {OrchardFront(store:store,prompt:$feedAll,route:route)}
                else {picture;summary}
                LazyVGrid(columns:[GridItem(.adaptive(minimum:textSize.isAccessibilitySize ? 158:100),spacing:10)],spacing:10) {
                    ForEach(tiles){tile in shortcut(tile)}
                }
                if !garden {
                    Button {route(.bond)} label:{FriendGauge(store:store)}.buttonStyle(.plain)
                    Button {nameDraft=state.name;nameSheet=true} label:{
                        Label(LocalizedStringKey(state.name.isEmpty ? "집 이름 짓기":"집 이름 변경"),systemImage:"pencil")
                            .frame(maxWidth:.infinity,minHeight:42)
                    }.buttonStyle(.bordered)
                }
                syncLine
            }.padding(.horizontal,16).padding(.vertical,12).frame(maxWidth:720)
        }.frame(maxWidth:.infinity)
        .background(LinearGradient(colors:[(garden ? Color.teal:Color.pink).opacity(0.105),Color.clear],startPoint:.top,endPoint:.center).ignoresSafeArea())
        .navigationTitle(garden ? Text("별빛 과수원") : (state.name.isEmpty ? Text("소꿉집") : Text(verbatim: state.name))).navigationBarTitleDisplayMode(.inline)
        .toolbar{toolbarItems}
        .sheet(item:$page,onDismiss:{store.preview=nil;store.lastPrize=nil}){option in
            NavigationStack {
                destination(option)
                    .navigationBarTitleDisplayMode(.inline)
                    .navigationTitle(LocalizedStringKey(option.rawValue))
                    .toolbar{ToolbarItem(placement:.cancellationAction){Button("닫기"){page=nil}}}
                    .alert("소꿉집",isPresented:problem){Button("확인",role:.cancel){}}message:{Text(store.issue)}
            }.presentationDragIndicator(.visible)
            #if DEBUG
            .onAppear { CalixScreenshot.ready("room-panel") }
            #endif
        }
        .sheet(isPresented:$nameSheet) {nameEditor}
        .alert("소꿉집",isPresented:problem){Button("확인",role:.cancel){}}message:{Text(store.issue)}
        .confirmationDialog("\(state.points)P를 모두 사용할까요?",isPresented:$feedAll,titleVisibility:.visible){
            Button("한 번에 주기"){store.care("feed",count:state.points)}
            Button("취소",role:.cancel){}
        }
        .onChange(of:store.library.desk.companionID){_,_ in store.refresh()}
        .onChange(of:store.library.desk.deviceOrchardActive){_,_ in store.refresh()}
        .onChange(of:store.library.desk.iPhoneCompanion){_,_ in store.refresh()}
        .onChange(of:store.library.desk.revision){_,_ in store.refresh()}
        .onChange(of:phase){_,phase in if phase == .active {store.refresh()}}
        .onChange(of:store.library.data.focusHistory.count){_,_ in store.refresh()}
        .sensoryFeedback(.selection,trigger:store.haptic)
        .task{
            store.refresh();seen=true
            #if DEBUG
            if let name=CalixScreenshot.page {
                if name=="garden" || (name=="cocoa" && state.who=="gana" && store.local) {
                    CalixScreenshot.ready("orchard")
                }
                try? await Task.sleep(for:.milliseconds(400))
                page=["closet":.closet,"medals":.closet,"vista":.vista,"atelier":.wardrobe,"cottage-map":.map,"loot":.chest,"interior":.plans,"forge":.stars,"craft":.craft,"souvenir":.memory][name]
            }
            #endif
        }
    }
    private var problem:Binding<Bool>{Binding(get:{!store.issue.isEmpty},set:{if !$0 {store.issue=""}})}
    @ToolbarContentBuilder private var toolbarItems:some ToolbarContent {
        ToolbarItem(placement:.topBarTrailing) {
            Menu {
                NavigationLink {VesperCompanions(library:store.library)} label:{Label("어시스턴트",systemImage:"person.2")}
                if store.library.desk.connectedRoom != nil && store.library.desk.localRoom != nil {
                    Button {
                        let useDevice = !store.localOnly
                        if store.library.revise({ $0.deviceOrchardActive = useDevice }) { store.refresh() }
                        else { store.issue = RoomIssue.save.localizedDescription }
                    } label: { Label(LocalizedStringKey(store.localOnly ? "Aurora 과수원으로 전환":"iPhone 과수원으로 전환"),systemImage:"arrow.left.arrow.right") }
                }
                Divider()
                ForEach(CottagePage.allCases){option in
                    Button {route(option)}label:{ Label(LocalizedStringKey(option.rawValue),systemImage:option.symbol)}
                }
            } label:{ Image(systemName:"ellipsis.circle") }.accessibilityLabel("과수원 메뉴")
        }
    }
    @ViewBuilder private func destination(_ option:CottagePage)->some View {
        switch option{
        case .closet:ClosetDesk(store:store)
        case .vista:GardenAlbum(store:store)
        case .wardrobe,.library,.look:RoomCollection(store:store,option:option)
        case .plans:BlueprintDesk(store:store)
        case .chest:ChestDesk(store:store)
        case .map:JourneyMap(store:store)
        case .craft:PatternDesk(store:store)
        case .stars:StarDesk(store:store)
        case .bond:CompanionDesk(store:store)
        case .memory,.preset:KeepsakeDesk(store:store,presets:option == .preset)
        case .notices:
            ScrollView{if let url=CottageCatalogue.directory?.appendingPathComponent("Notices.txt"),let notice=try? String(contentsOf:url,encoding:.utf8){Text(notice).font(.footnote).padding().textSelection(.enabled)}}
        }
    }
    private var picture:some View {
        VStack(spacing:10){
            CottageScene(store:store,editable:editing){route(.bond)}
                .overlay(alignment:.topLeading){
                    if editing {
                        Button("위치 초기화"){store.send(RoomChange("layout_reset"))}
                            .font(.caption.bold()).padding(10).foregroundStyle(.white).background(.black.opacity(0.64),in:Capsule()).padding(9)
                    }
                }
            HStack {
                Button{route(.map)}label:{Label(store.catalog.title(state.regionID),systemImage:"location").lineLimit(2)}
                    .font(.subheadline.weight(.medium)).frame(minHeight:44)
                Spacer()
                Menu {
                    ForEach([["day","낮","sun.max"],["dusk","노을","sunset"],["night","밤","moon.stars"]],id:\.self){item in
                        Button {store.send(RoomChange("lighting",item[0]))} label:{Label(LocalizedStringKey(item[1]),systemImage:state.room.lighting==item[0] ? "checkmark":item[2])}
                    }
                } label:{Image(systemName:["night":"moon.stars","dusk":"sunset"][state.room.lighting] ?? "sun.max").frame(width:42,height:42)}.accessibilityLabel("조명")
                Button {
                    if !editing && state.room.pieces.isEmpty {route(.wardrobe)}
                    else {editing.toggle()}
                }label:{Label(LocalizedStringKey(editing ? "완료":"배치"),systemImage:editing ? "checkmark":"move.3d")}
                    .font(.subheadline.bold()).buttonStyle(.bordered)
            }
        }
    }
    private var summary:some View {
        HStack(spacing:0){
            stat("소장품","\(state.owned.count)",.library)
            Divider().frame(height:35)
            stat("육성 보너스","+\(state.bonus(store.catalog).formatted(.number.precision(.fractionLength(0...1))))%",.stars)
            Divider().frame(height:35)
            stat("달빛 상자","\(state.boxes)",.chest)
        }.cottagePanel(10)
    }
    private func stat(_ title:LocalizedStringKey,_ value:String,_ option:CottagePage)->some View {
        Button{route(option)} label:{
            VStack(spacing:6){Text(title).font(.footnote.weight(.medium)).foregroundStyle(.primary.opacity(0.78));Text(value).font(.headline.monospacedDigit())}
                .frame(maxWidth:.infinity,minHeight:60).contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private func shortcut(_ tile:CottagePage)->some View {
        Button{route(tile)}label:{
            VStack(spacing:10){
                Image(systemName:tile.symbol).foregroundStyle(tile.color).font(.title3.weight(.medium)).frame(height:26)
                Text(LocalizedStringKey(tile.rawValue)).font(.subheadline.weight(.semibold)).lineLimit(2).minimumScaleFactor(0.86)
            }
            .frame(maxWidth:.infinity,minHeight:78).padding(.vertical,5)
            .background(tile.color.opacity(0.085),in:.rect(cornerRadius:16))
            .overlay {RoundedRectangle(cornerRadius:16).stroke(tile.color.opacity(0.18))}
            .contentShape(Rectangle())
        }.buttonStyle(.plain)
    }
    private var syncLine:some View {
        NavigationLink {MobileCloudView(library:store.library)}label:{
            HStack{
                Label {
                    if store.local { Text("이 iPhone에 저장") }
                    else if store.pending == 0 { Text("Aurora 연결됨") }
                    else { Text("동기화 대기 \(store.pending)건") }
                } icon: { Image(systemName: store.local ? "iphone" : "icloud") }
                Spacer()
                Text("CalixCloud");Image(systemName:"chevron.right")
            }.font(.footnote).foregroundStyle(.secondary).frame(minHeight:44)
        }
    }
    private var nameEditor:some View {
        NavigationStack{
            Form {
                Section{
                    TextField("집 이름",text:$nameDraft)
                    LabeledContent("이름 변경권"){Text("\(state.tickets)장")}
                }footer:{Text(LocalizedStringKey(state.name.isEmpty ? "첫 이름은 무료입니다. 다음부터 변경권 1장이 필요합니다.":"달빛 상자에서 2% 확률로 획득"))}
                if !store.issue.isEmpty{Text(store.issue).foregroundStyle(.red)}
            }.navigationTitle("집 이름").navigationBarTitleDisplayMode(.inline).toolbar{
                ToolbarItem(placement:.cancellationAction){Button("취소"){nameSheet=false;store.issue=""}}
                ToolbarItem(placement:.confirmationAction){Button("저장"){
                    if state.name.isEmpty {rename()} else {pendingRename=true}
                }.disabled(nameDraft.trimmed.isEmpty || nameDraft.trimmed==state.name || nameDraft.trimmed.count>28 || (!state.name.isEmpty && state.tickets<1))}
            }.confirmationDialog("이름 변경권 1장을 사용할까요?",isPresented:$pendingRename,titleVisibility:.visible){Button("변경"){rename()}}
        }.presentationDetents([.medium,.large])
    }
    private func rename(){if store.send(RoomChange("name",nameDraft.trimmed)){nameSheet=false}}
}
