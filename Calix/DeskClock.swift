import SwiftUI

struct DeskClock:View{
    let style:DialSettings
    let tier:Int
    var image:UIImage?
    var frozen:Date?
    private var stillDate: Date? {
        #if DEBUG
        if let page = CalixScreenshot.page, ["clock", "home", "fruitwatch"].contains(page) {
            return StudyZone.calendar.date(bySettingHour: 9, minute: 41, second: 0, of: .now)
        }
        #endif
        return frozen
    }
    private var code:String{
        if style.scene != "ink"{return style.scene}
        switch style.dial{case "orbit":return "night";case "orchard":return "garden";case "tide":return "ocean";case "sunset":return "rose";default:return "ink"}
    }
    static let scenes=["ink","garden","rose","night","ocean","oasis","city","river","commute","library","overlook","orchard"]
    static let themes=["기본","이끼","노을","별의 항로","바다","오로라","별빛 도시","달빛 강","통학길","도서관","전망대","새싹 과수원"]
    private var colors:[Color]{
        switch code{
        case "garden":return [Color(red:0.06,green:0.22,blue:0.21),Color(red:0.20,green:0.42,blue:0.31)]
        case "rose":return [Color(red:0.27,green:0.13,blue:0.33),Color(red:0.75,green:0.35,blue:0.41)]
        case "oasis":return [.indigo,.teal]
        case "ocean":return [Color(red:0.06,green:0.13,blue:0.31),Color.blue.opacity(0.83)]
        case "night":return [.black,.indigo]
        default:return [Color(red:0.083,green:0.087,blue:0.133),Color(red:0.145,green:0.158,blue:0.23)]
        }
    }
    @ViewBuilder private var artwork:some View{
        if let image{BackdropPrint(picture:image,config:style.print)}
        else if CottageCatalogue.regionKeys.contains(code) {
            PlaceArt(key:code,limit:900).scaledToFill().overlay(Color.black.opacity(0.44))
        }else if code=="night"{
            Canvas{ctx,size in
                for i in 0..<43{
                    let x = (i * (47 * i + 41)) % 113
                    let y = (i * (7 * i + 29)) % 97
                    let spot = CGPoint(x: CGFloat(x) * size.width / 113,
                                       y: CGFloat(y) * size.height / 97)
                    let radius: CGFloat = i.isMultiple(of: 7) ? 2 : 1
                    ctx.fill(Path(ellipseIn:CGRect(origin:spot,size:CGSize(width:radius,height:radius))),with:.color(.white.opacity(0.45)))
                }
                var ring=ctx
                ring.translateBy(x:size.width*0.5,y:size.height*0.5)
                ring.rotate(by:.degrees(-16))
                ring.stroke(Path(ellipseIn:CGRect(x:-size.width*0.4,y:-28,width:size.width*0.8,height:56)),with:.color(.white.opacity(0.20)),lineWidth:1)
            }
        }else if code=="ocean" || code=="rose"{
            Canvas{ctx,size in
                for row in 0..<10{
                    var line=Path()
                    for i in 0...60{
                        let v = CGFloat(i) / 60
                        let base = size.height * 0.76 + CGFloat(row) * 5
                        let wave = sin(6.28 * v + CGFloat(row) * 0.19)
                        let p = CGPoint(x: size.width * v, y: base + wave * 11)
                        if i==0 {line.move(to:p)} else {line.addLine(to:p)}
                    }
                    ctx.stroke(line,with:.color(.white.opacity(0.16)),lineWidth:0.8)
                }
            }
        }
    }
    var body:some View{
        ZStack{
            LinearGradient(colors:colors,startPoint:.topLeading,endPoint:.bottomTrailing)
                .overlay{artwork}
            if let frozen = stillDate {DialFace(date:frozen,face:style.dial,tier:tier).padding(7)}
            else {
                TimelineView(.periodic(from:.now,by:1)){moment in DialFace(date:moment.date,face:style.dial,tier:tier).padding(7)}
            }
        }.clipShape(RoundedRectangle(cornerRadius:19,style:.continuous))
            .overlay{RoundedRectangle(cornerRadius:19,style:.continuous).stroke(.white.opacity(0.08))}
    }
}
struct HomeDial:View{
    let library:CalixLibrary
    @State private var image:UIImage?
    private var style:DialSettings{library.data.clockFace ?? DialSettings()}
    var body:some View{
        if !style.hidden{
            NavigationLink{DialStudio(library:library)}label:{
                DeskClock(style:style,tier:library.desk.petNumber,image:image)
                    .frame(height:style.dial=="minimal" ? 100:134)
                    .contentShape(Rectangle())
            }.buttonStyle(.plain).accessibilityHint("홈 시계 설정")
                .task(id:style.picture){
                    image=nil
                    if let id=style.picture,let bytes=try? await Task.detached(priority:.userInitiated,operation:{try CalixDisk().photo(id)}).value,!Task.isCancelled {
                        image=UIImage(data:bytes)
                    }
                }
        }
    }
}
struct DialStudio:View{
    let library:CalixLibrary
    @Environment(\.dismiss) private var dismiss
    @State private var draft:DialSettings
    @State private var group:Int
    @State private var picture:UIImage?
    @State private var bytes:Data?
    @State private var problem=false
    static let faces=["plain","minimal","twelve","mono","serif","dial","numerals","index","fine","duo","nixie","flip","led","lcd","matrix","tape","terminal","studio","classic","rings","orchard","orbit","sunset","tide"]
    static let titles=["기본 디지털","시와 분","12시간제","모노","세리프","바늘 시계","숫자 다이얼","인덱스","가는 바늘","아날로그와 디지털","닉시관","플립 보드","세븐 세그먼트","포켓 LCD","도트 전광판","카세트테이프","공항 시계","스튜디오","아이보리","타임 링","별빛 과수원","별의 항로","노을 정거장","푸른 해안"]
    static let groups=["기본","레트로","디자인","Calix"]
    static let ranges=[0..<10,10..<16,16..<20,20..<24]
    init(library:CalixLibrary){
        self.library=library
        let style=library.data.clockFace ?? DialSettings()
        _draft=State(initialValue:style)
        let index=Self.faces.firstIndex(of:style.dial) ?? 0
        _group=State(initialValue:Self.ranges.firstIndex{$0.contains(index)} ?? 0)
    }
    private func save(){
        let old=library.data.clockFace?.picture
        var next=draft
        do{
            if let bytes {next.picture=try CalixDisk().addPrint(bytes)}
            if library.update({$0.clockFace=next}){
                if let old,old != next.picture{CalixDisk().discard(old)}
                dismiss()
            }else if let id=next.picture,id != old{CalixDisk().discard(id)}
        }catch{problem=true}
    }
    private var options:some View{
        LazyVGrid(columns:[GridItem(.adaptive(minimum:126),spacing:12)],spacing:14){
            ForEach(Array(Self.ranges[group]),id:\.self){i in
                let face=Self.faces[i]
                let chosen=draft.dial==face
                let temp=DialSettings(dial:face)
                Button{draft.dial=face;draft.hidden=false}label:{
                    VStack(spacing:6){
                        DeskClock(style:temp,tier:library.desk.petNumber,frozen:Date(timeIntervalSince1970:42668)).frame(height:74)
                            .overlay{if chosen{RoundedRectangle(cornerRadius:19).stroke(.mint,lineWidth:2)}}
                        Text(Self.titles[i]).font(.caption.weight(chosen ? .semibold:.regular))
                    }
                }.buttonStyle(.plain).accessibilityAddTraits(chosen ? .isSelected:[])
            }
        }
    }
    var body:some View{
        List{
            DeskClock(style:draft,tier:library.desk.petNumber,image:picture)
                .frame(height:140).listRowInsets(.init()).listRowBackground(Color.clear)
            Section{
                Toggle("홈에 표시",isOn:Binding(get:{!draft.hidden},set:{draft.hidden = !$0}))
                Picker("종류",selection:$group){
                    ForEach(Self.groups.indices,id:\.self){i in Text(Self.groups[i]).tag(i)}
                }.pickerStyle(.segmented)
                options
            }
            Section("배경"){
                if picture==nil{
                    Picker("장면",selection:$draft.scene){
                        ForEach(DeskClock.scenes.indices,id:\.self){i in
                            Text(DeskClock.themes[i]).tag(DeskClock.scenes[i])
                        }
                    }
                }
                SheetPhotoButton(title:"배경 사진 선택"){value in
                    bytes=value;picture=UIImage(data:value);draft.print=PrintSettings()
                }
                if picture != nil{
                    PrintControls(config:$draft.print)
                }
                if draft.picture != nil || picture != nil{
                    Button("사진 해제"){bytes=nil;picture=nil;draft.picture=nil}
                }
            }
        }.navigationTitle("홈 시계").navigationBarTitleDisplayMode(.inline).studySurface()
        .toolbar{ToolbarItem(placement:.confirmationAction){Button("저장",action:save)}}
        .task{
            guard let id=draft.picture else{return}
            do{
                let original=try await Task.detached(priority:.userInitiated){try CalixDisk().photo(id)}.value
                if bytes==nil && draft.picture==id{picture=UIImage(data:original)}
            }catch{problem=true}
        }.alert("배경 사진을 처리하지 못했습니다.",isPresented:$problem){Button("확인",role:.cancel){}}
    }
}
#if DEBUG
enum DialChecks{
    @MainActor static func test() throws{
        guard Set(DialStudio.faces).count==24,DialStudio.titles.count==24,DeskClock.scenes.count==DeskClock.themes.count,
              ClockStamp(.init(timeIntervalSince1970:0)).long=="09:00:00" else{throw ExchangeIssue.key}
        for face in DialStudio.faces{
            let panel=DeskClock(style:DialSettings(dial:face),tier:29,frozen:.now).frame(width:296,height:134)
            let render=ImageRenderer(content:panel)
            guard render.uiImage?.cgImage?.width==296 else{throw ExchangeIssue.key}
        }
    }
}
#endif
