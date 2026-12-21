import SwiftUI

struct RoomCollection:View {
    @Bindable var store:CottageStore
    let option:CottagePage
    @State private var filter="전체"
    @State private var find=""
    @State private var rank = -1
    @State private var pick:CottageItem?
    @State private var sort=0
    private var available:[CottageItem] {
        let rows=store.state.owned.reversed().compactMap{store.catalog.item($0)}.filter{item in
            (filter=="전체" || item.slot==filter) && (rank<0 || item.level==rank) &&
            (find.isEmpty || item.name.localizedCaseInsensitiveContains(find))
        }
        if sort==1 {return rows.sorted{$0.level>$1.level}}
        if sort==2 {return rows.sorted{(store.state.levels[$0.id] ?? 0)>(store.state.levels[$1.id] ?? 0)}}
        return rows
    }
    private var filteredHead:some View {
        ScrollView(.horizontal,showsIndicators:false){
            HStack {
                ForEach(["전체"]+CottageCatalogue.slots,id:\.self){part in
                    Button{filter=part}label:{
                        Text(CottageCatalogue.slotName[part] ?? part).font(.subheadline.weight(.medium))
                            .foregroundStyle(part==filter ? .black:.primary)
                            .padding(.horizontal,14).frame(minHeight:39)
                            .background(part==filter ? Color.mint:Color.primary.opacity(0.08),in:Capsule())
                    }.buttonStyle(.plain).accessibilityAddTraits(filter==part ? .isSelected:[])
                }
            }
        }
        .frame(height:46)
    }
    var body:some View {
        if option == .look {wardrobe}
        else {
            ScrollView {
                VStack(alignment:.leading,spacing:12){
                    if option == .wardrobe {
                        CottageScene(store:store,editable:pick==nil)
                        if let chosen=pick {
                            HStack{
                                VStack(alignment:.leading) {
                                    Text(chosen.name).font(.headline)
                                    Text(CottageCatalogue.colors[chosen.level]).font(.footnote).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("취소"){clear()}.buttonStyle(.borderless)
                                let active=store.state.equipped(chosen.slot)==chosen.id
                                Button(active ? "해제":"배치"){
                                    if store.send(RoomChange(active ? "clear":"equip",chosen.id)){clear()}
                                }.buttonStyle(OrchardPill()).frame(maxWidth:80)
                            }.cottagePanel(12)
                        } else {
                            HStack{
                                Text("배치한 가구를 끌어 이동").font(.footnote).foregroundStyle(.secondary)
                                Spacer()
                                Button("자동 배치"){suggest()}.font(.subheadline.bold()).disabled(store.state.owned.isEmpty)
                            }.frame(minHeight:38)
                        }
                    } else {
                        LabeledContent("보유 소품",value:"\(store.state.owned.count) / \(store.catalog.items.count)").font(.headline)
                        ProgressView(value:Double(store.state.owned.count),total:Double(store.catalog.items.count)).tint(.mint)
                    }
                    filteredHead
                    let rows=available
                    if rows.isEmpty {
                        ContentUnavailableView(store.state.owned.isEmpty ? "아직 모은 소품이 없습니다":"해당 소품이 없습니다",systemImage:"shippingbox",description:Text(store.state.owned.isEmpty ? "누적 집중 30분마다 달빛 상자 1개":"필터를 바꿔 보세요."))
                    }else{
                        LazyVGrid(columns:[GridItem(.adaptive(minimum:94),spacing:10)],spacing:10){
                            ForEach(rows){item in
                                Button{choose(item)}label:{
                                    ItemTile(store:store,item:item,selected:pick==item)
                                }.buttonStyle(.plain)
                            }
                        }
                    }
                }.padding(16)
            }
            .safeAreaInset(edge:.bottom){
                if let chosen=pick,option == .library {
                    HStack {
                        CottageTile(key:chosen.id,size:48)
                        VStack(alignment:.leading){
                            Text(chosen.name).font(.headline)
                            Text("\(CottageCatalogue.colors[chosen.level])   \(source(chosen))").font(.caption)
                            Text("보유 도안 \(store.state.patterns[chosen.id] ?? 0)장").font(.footnote)
                        }
                        Spacer()
                        Button {clear()}label:{Image(systemName:"xmark.circle.fill").frame(width:44,height:44)}.accessibilityLabel("소품 정보 닫기")
                    }.padding(12).background(.regularMaterial)
                }
            }
            .searchable(text:$find,prompt:"소품 이름")
            .toolbar {ToolbarItem(placement:.topBarTrailing){
                Menu{
                    Picker("정렬",selection:$sort){Text("최근 획득순").tag(0);Text("희귀도순").tag(1);Text("강화순").tag(2)}
                    Picker("등급",selection:$rank){
                        Text("모든 등급").tag(-1)
                        ForEach(0..<4,id:\.self){n in Text(CottageCatalogue.colors[n]).tag(n)}
                    }
                }label:{Image(systemName:"line.3.horizontal.decrease.circle")}.accessibilityLabel("소품 정렬과 필터")
            }}
            .onDisappear{store.preview=nil}
        }
    }
    private var wardrobe:some View {
        List {
            Button {setLook(nil)}label:{HStack{Label("최신 단계 자동 적용",systemImage:"arrow.up.circle");Spacer()
                if store.selectedPet.isEmpty {Image(systemName:"checkmark")}}}
            if store.state.grape,let pic=CottagePictures.fetch("vista-grape.png"){
                Button{setLook(-1)}label:{
                    HStack{
                        Image(uiImage:pic).interpolation(.none).resizable().scaledToFit().frame(width:50,height:45)
                        Text("포도");Spacer()
                        if store.selectedPet=="grape"{Image(systemName:"checkmark").foregroundStyle(.mint)}
                    }
                }.buttonStyle(.plain)
            }
            ForEach(0..<min(30,store.state.level),id:\.self){level in
                Button{setLook(level)}label:{
                    HStack{
                        Image("Pet\(level)").interpolation(.none).resizable().scaledToFit().frame(width:50,height:45)
                        Text("Lv. \(level+1)  \(CottageCatalogue.names[level])")
                        Spacer()
                        if Int(store.selectedPet)==level {Image(systemName:"checkmark").foregroundStyle(.mint)}
                    }
                }.buttonStyle(.plain)
            }
        }
    }
    private func setLook(_ level:Int?){
        let pick=level.map{$0<0 ? "grape":String($0)} ?? ""
        if !store.library.revise({$0.choose("pet",pick,linked:store.state.hasPC)}){store.issue=RoomIssue.save.rawValue}
    }
    private func source(_ item:CottageItem)->String {
        switch item.condition {
        case "space","region","craft":return store.catalog.title(item.target)
        case "fruit":return "과일 Lv. \(item.target)"
        case "bond":return "호감도 \(item.target)단계"
        case "days":return "학습 \(item.target)일"
        default:return "달빛 상자"
        }
    }
    private func clear(){pick=nil;store.preview=nil}
    private func choose(_ item:CottageItem){
        if item==pick {clear();return}
        pick=item
        guard option == .wardrobe else{return}
        var room=store.state.room
        if !item.gear{room.pieces[item.slot]=item.id}
        store.preview=room
    }
    private func suggest(){
        let s=store.state
        var draft=s
        let pieces=s.owned.compactMap{store.catalog.item($0)}.filter{!$0.gear}
        for slot in CottageCatalogue.slots.prefix(4){
            if let best=pieces.filter({$0.slot==slot}).max(by:{lhs,rhs in
                let a=lhs.level*2+(s.levels[lhs.id] ?? 0),b=rhs.level*2+(s.levels[rhs.id] ?? 0)
                return a<b
            }){draft.room.pieces[slot]=best.id}
        }
        if draft.bonus(store.catalog)<s.bonus(store.catalog){draft.room=s.room}
        store.send(RoomChange("arrange",.map(draft.room.pieces.mapValues(DeskValue.text))))
    }
}

struct ItemTile:View {
    let store:CottageStore
    let item:CottageItem
    var selected=false
    var caption:String?
    var body:some View {
        let color:[Color]=[.mint,.pink,.orange,.purple]
        let star=store.state.levels[item.id] ?? 0
        VStack(spacing:6){
            CottageTile(key:item.id,size:62)
            Text(item.name).lineLimit(2).multilineTextAlignment(.center).font(.caption.weight(.medium)).frame(minHeight:32)
            Text(caption ?? (star>0 ? "★ \(star)  "+CottageCatalogue.colors[item.level]:CottageCatalogue.colors[item.level]))
                .lineLimit(1).font(.caption2.bold()).foregroundStyle(color[item.level])
        }.padding(.horizontal,5).padding(.vertical,10).frame(maxWidth:.infinity)
            .background(color[item.level].opacity(0.085),in:.rect(cornerRadius:15))
            .overlay{RoundedRectangle(cornerRadius:15).stroke(color[item.level].opacity(selected ? 1:0.17),lineWidth:selected ? 2:1)}
            .overlay(alignment:.topTrailing){
                if store.state.equipped(item.slot)==item.id {Image(systemName:"checkmark.circle.fill").foregroundStyle(.mint).padding(5)}
            }.accessibilityElement(children:.combine)
    }
}
struct BlueprintDesk:View {
    @Bindable var store:CottageStore
    @State private var page=0
    @State private var slot="plan"
    @State private var material="paper"
    @State private var draft:DeskRow?
    @State private var history=[DeskRow?]()
    @State private var control="width"
    @Environment(\.dynamicTypeSize) private var dynamic
    private var c:CottageCatalogue{store.catalog}
    private var s:Cottage{store.state}
    private var names:[String:String] {["plan":"평면","ceiling":"천장","left":"왼쪽 벽감","right":"오른쪽 벽감","column":"기둥","lamp":"조명","panel":"벽판","window":"창문","curtain":"커튼","platform":"단상","screen":"가림막"]}
    private var tweak:[String:String] {["width":"폭","depth":"깊이","shift":"좌우 이동","wx":"창문 좌우","wy":"창문 높이","zoom":"창문 크기","lx":"조명 좌우","ly":"조명 높이","sx":"가림막 좌우","sy":"가림막 높이"]}
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:14){
                CottageScene(store:store)
                Picker("꾸미기",selection:$page) {
                    Text("마감재").tag(0);Text("집 구조").tag(1);Text("세부 조정").tag(2)
                }.pickerStyle(.segmented)
                if page==0 {finishOptions}
                else {
                    kits
                    if draft != nil {
                        if page==1 {parts}
                        else {controls}
                    }
                }
            }.padding(16)
        }
        .onAppear {draft=s.room.plan;show(draft)}
        .onChange(of:page){_,tab in if tab==0 {store.preview=nil}else{show(draft)}}
        .onDisappear{store.preview=nil}
        .safeAreaInset(edge:.bottom){
            if page != 0 {
                HStack {
                    Button("되돌리기",systemImage:"arrow.uturn.backward"){if let prior=history.popLast() {show(prior)}}
                        .labelStyle(.iconOnly).frame(width:48,height:46).disabled(history.isEmpty)
                    Button("원래대로"){history=[];show(s.room.plan)}.padding(.horizontal,6)
                    Button("설계 적용"){
                        if store.send(RoomChange("remodel",.map(["before":s.room.plan.map(DeskValue.map) ?? .null,"after":draft.map(DeskValue.map) ?? .null]))){history=[]}
                    }.buttonStyle(OrchardPill()).disabled(draft==s.room.plan)
                }.padding(12).background(.regularMaterial)
            }
        }
    }
    private func show(_ plan:DeskRow?) {
        draft=plan
        var room=s.room
        room.plan=plan
        store.preview=room
    }
    private func stage(_ plan:DeskRow?) {
        if history.count>=30 {history.removeFirst()}
        history.append(draft);show(plan)
    }
    private var kits:some View {
        VStack(alignment:.leading,spacing:12){
            HStack {
                Text("설계도").font(.headline)
                Spacer()
                Text("\(c.starters.count+s.components.count) / \(c.titles.count)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
            }
            LazyVGrid(columns:[GridItem(.adaptive(minimum:112))],spacing:8){
                chip("기본 방",selected:draft==nil){stage(nil)}
                ForEach(c.kits.indices,id:\.self){n in
                    let kit=c.kits[n]
                    chip(c.title(kit.field("plan")),selected:draft==kit){stage(kit)}
                }
            }
        }.cottagePanel()
    }
    private var parts:some View {
        VStack(alignment:.leading,spacing:12){
            Picker("구조 선택",selection:$slot) {ForEach(["plan","ceiling","window","curtain","left","right","column","lamp","panel","platform","screen"],id:\.self){part in Text(names[part] ?? part).tag(part)}}.pickerStyle(.menu)
            let owned=Set(c.starters+s.components)
            let kind=c.slotsBuild[slot] ?? slot
            let keys=(c.components[kind] ?? []).map{kind+"-"+$0}.filter{owned.contains($0)}
            LazyVGrid(columns:[GridItem(.adaptive(minimum:104))],spacing:8){
                if slot != "plan" {chip("없음",selected:draft?[slot]==nil){var p=draft;p?[slot]=nil;stage(p)}}
                ForEach(keys,id:\.self){key in
                    chip(c.title(key),selected:draft?[slot]==(.text(key))){var p=draft;p?[slot] = .text(key);stage(p)}
                }
            }
        }.cottagePanel()
    }
    private var controls:some View {
        VStack(alignment:.leading,spacing:16){
            Text("색상").font(.headline)
            HStack {
                ForEach(c.palettes.indices,id:\.self) {i in
                    Button{
                        var p=draft;p?["palette"] = .text(c.palettes[i]);stage(p)
                    }label:{
                        Circle().fill([Color.pink,.brown,.mint,.blue,.orange,.purple][i%6]).frame(width:32,height:32)
                            .overlay{if draft?.field("palette")==c.palettes[i]{Image(systemName:"checkmark").foregroundStyle(.black)}}
                            .frame(maxWidth:.infinity,minHeight:44)
                    }.accessibilityLabel(["장미","호두","민트","바다","꿀","라일락"][i%6])
                }
            }
            Toggle("좌우 반전",isOn:Binding(get:{draft?.yes("reverse") ?? false},set:{value in var p=draft;p?["reverse"] = .flag(value);stage(p)}))
            Divider()
            Picker("위치와 크기",selection:$control){ForEach(c.limits.keys.sorted(),id:\.self){key in Text(tweak[key] ?? key).tag(key)}}
            if let bounds=c.limits[control],bounds.count==2 {
                HStack{
                    Slider(value:Binding(get:{Double(draft?.number(control) ?? 0)},set:{number in
                        var p=draft;p?[control] = .whole(Int(number));show(p)
                    }),in:Double(bounds[0])...Double(bounds[1]),step:1,onEditingChanged:{began in if began{history.append(draft)}}).tint(.mint)
                    Text("\(draft?.number(control) ?? 0)").font(.subheadline.monospacedDigit()).frame(width:44)
                }
            }
        }.cottagePanel()
    }
    private var finishOptions:some View {
        VStack(alignment:.leading,spacing:14){
            Picker("마감재",selection:$material){
                Text("벽지").tag("paper");Text("바닥재").tag("surface");Text("창틀").tag("structure")
            }.pickerStyle(.segmented)
            let active=material=="structure" && s.room.plan != nil ? s.room.plan?["frame"]?.string:s.room.finish[material]
            LazyVGrid(columns:[GridItem(.adaptive(minimum:108))],spacing:10) {
                if material=="paper"{
                    ForEach(CottageCatalogue.wallpapers.indices,id:\.self){i in
                        let key=CottageCatalogue.wallpapers[i]
                        let labels=s.who=="gana" ? ["기본 벽지","코코아 린넨","시나몬 격자","월계수 잎","밤빛 금박"]:["기본 벽지","딸기 크림","장미 리본","배꽃 자수","블루베리 벨벳"]
                        chip(labels[i],selected:s.room.wallpaper==key && active==nil){finish(RoomChange("wallpaper",key))}
                    }
                }else {chip("기본",selected:active==nil){finish(RoomChange("interior",material))}}
                ForEach((c.parts[material] ?? []).filter{s.finishes.contains($0)},id:\.self){key in
                    chip(c.title(key),selected:active==key){finish(RoomChange("interior",key))}
                }
            }
            LabeledContent("수집한 마감재",value:"\(s.finishes.count) / \(c.finish.count)").font(.footnote).foregroundStyle(.secondary)
        }.cottagePanel()
    }
    private func finish(_ command:RoomChange) {
        if store.send(command){draft=store.state.room.plan;history=[]}
    }
    private func chip(_ title:String,selected:Bool,action:@escaping ()->Void)->some View {
        Button(action:action){
            Text(title).font(.subheadline.weight(.medium)).lineLimit(2).minimumScaleFactor(0.85)
                .frame(maxWidth:.infinity,minHeight:44)
                .foregroundStyle(selected ? .black:.primary).background(selected ? Color.mint:Color.primary.opacity(0.1),in:.rect(cornerRadius:10))
        }.buttonStyle(.plain).accessibilityAddTraits(selected ? .isSelected:[])
    }
}
