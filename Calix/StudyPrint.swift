import SwiftUI

struct CardPalette{
    let name:String
    let paper,ink,dim,pop,light,sky,flare:Color
    static func color(_ hex:Int)->Color{
        Color(red:Double((hex>>16)&255)/255,green:Double((hex>>8)&255)/255,blue:Double(hex&255)/255)
    }
    init(_ name:String,_ paper:Int,_ ink:Int,_ dim:Int,_ pop:Int,_ light:Int,_ sky:Int,_ flare:Int){
        self.name=name
        self.paper=Self.color(paper);self.ink=Self.color(ink)
        self.dim=Self.color(dim);self.pop=Self.color(pop)
        self.light=Self.color(light);self.sky=Self.color(sky);self.flare=Self.color(flare)
    }
    static let list=[
        CardPalette("로즈 밀크",0xfff6f3,0x50132d,0x814156,0xce225c,0xf8bfd2,0xff83aa,0xffceb5),
        CardPalette("진줏빛 오후",0xfffcf9,0x2b2123,0x625151,0xac344c,0xeeafb9,0xffdfe5,0xd3ceba),
        CardPalette("체리 레드",0x89132b,0xfff8f1,0xffdadc,0xffacbb,0xc94559,0xe72e36,0x540529),
        CardPalette("라일락",0xf2f0ff,0x322154,0x594b7c,0x733bb2,0xd7bef2,0xb1a3fa,0xff9dc9),
        CardPalette("블루 아워",0x152349,0xfbfdff,0xd4e4ff,0xbccaff,0x505e9a,0x020e2f,0x6b96eb),
        CardPalette("허니 버터",0xfff6cf,0x713311,0x8c501a,0xbe4928,0xffca75,0xfbb544,0xf6936c),
        CardPalette("말차 라테",0xf4f6ec,0x263d26,0x515d3a,0x4c682f,0xcde298,0xc4df73,0x89b396),
        CardPalette("흑백 필름",0x171512,0xfffcfa,0xe1dcd8,0xfff9cf,0x777265,0x34312d,0x050403),
        CardPalette("소다 플로트",0xf4fbff,0x1e3560,0x415b81,0x2665d3,0xa2d7fe,0x6fbeff,0x9ddece)
    ]
}
struct StudyRange {
    let from:Date
    let to:Date
    var days=[Date]()
    var amounts=[Int]()
    var total:Int{amounts.reduce(0,+)}
    var active:Int{amounts.filter{$0>0}.count}
    var peak:Int{max(1,amounts.max() ?? 1)}
    init(from:Date,to:Date,history:[CalixFocusRecord]){
        let cal=StudyZone.calendar
        self.from=cal.startOfDay(for:from)
        self.to=cal.startOfDay(for:to)
        let buckets=Dictionary(grouping:history){deskDate($0.started)}.mapValues{items in items.reduce(0){$0+max(0,$1.seconds)}}
        var cursor=self.from
        while cursor<=self.to && days.count<=3660 {
            days.append(cursor);amounts.append(buckets[deskDate(cursor)] ?? 0)
            guard let next=cal.date(byAdding:.day,value:1,to:cursor) else{break}
            cursor=next
        }
    }
    var bars:[Int]{
        let count=min(31,amounts.count)
        return (0..<count).map{i in
            let lower=i*amounts.count/count,upper=(i+1)*amounts.count/count
            return amounts[lower..<upper].reduce(0,+)
        }
    }
    var label:String{
        let a=deskDate(from).replacingOccurrences(of:"-",with:".")
        let b=deskDate(to).replacingOccurrences(of:"-",with:".")
        if a==b{return a}
        return a+" – "+(a.prefix(4)==b.prefix(4) ? String(b.suffix(5)):b)
    }
    static func duration(_ s:Int)->String{
        if s<60 && s>0{return "\(s)s"}
        return s>=3600 ? "\(s/3600)h \(s%3600/60)m" : "\(s/60)m"
    }
}
extension StudyDeskData {
    var petNumber:Int{
        let value=(connectedRoom ?? localRoom)?.level ?? ((records["rewards"]?.object.number("earnedTier") ?? 0)+1)
        return max(0,min(29,value-1))
    }
}
struct PrintedSheet:View {
    let range:StudyRange
    let title:String
    let name:String
    let palette:CardPalette
    let height:CGFloat
    let pet:Int?
    let place:String?
    let picture:UIImage?
    let config:PrintSettings
    private var backdrop:Bool{picture != nil || place != nil}
    private var compact:Bool{height<=450}
    private var ink:Color{backdrop ? .white:palette.ink}
    private var summary:some View{
        VStack(alignment:.leading,spacing:compact ? 5:9) {
            Text(range.label).font(.system(size:12,weight:.medium,design:.monospaced)).tracking(0.5)
            Text(StudyRange.duration(range.total)).font(.system(size:compact ? 42:54,weight:.bold,design:.rounded)).tracking(-1.8).lineLimit(1).minimumScaleFactor(0.65)
            if let pet {
                Text("Lv. \(pet+1)   "+CottageCatalogue.names[pet]).font(.system(size:14,weight:.semibold))
            }else{
                Text(range.days.count==1 ? "오늘의 집중 시간":"\(range.days.count)일 중 \(range.active)일 공부").font(.system(size:14,weight:.semibold))
            }
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
    private var plot:some View{
        let bars=range.bars
        let peak=max(1,bars.max() ?? 1)
        return VStack(alignment:.leading,spacing:9){
            HStack{
                Text(bars.count==range.days.count ? "일별 집중 시간":"구간별 집중 시간")
                Spacer()
                Text("MAX   "+StudyRange.duration(bars.max() ?? 0)).monospacedDigit()
            }.font(.system(size:11,weight:.semibold))
            GeometryReader{geo in
                ZStack(alignment:.bottom) {
                    VStack(spacing:0){
                        ForEach(0..<4,id:\.self){i in
                            if i != 0{Spacer()}
                            Rectangle().fill(palette.dim.opacity(0.18)).frame(height:0.7)
                        }
                    }
                    let unit=geo.size.width/CGFloat(max(bars.count,1))
                    HStack(alignment:.bottom,spacing:0){
                        ForEach(bars.indices,id:\.self){i in
                            let value=bars[i]
                            let amount=CGFloat(value)/CGFloat(peak)
                            VStack(spacing:0){
                                if bars.count<=7 && value>0{
                                    Text(String(format:"%d:%02d",value/3600,value%3600/60))
                                        .font(.system(size:9,weight:.bold,design:.rounded)).foregroundStyle(palette.ink).padding(.bottom,3)
                                }
                                RoundedRectangle(cornerRadius:min(5,unit*0.3)).fill(value==peak ? palette.pop:value==0 ? palette.dim.opacity(0.18):palette.pop.opacity(0.46))
                                    .frame(width:min(26,unit*0.66),height:max(2,amount*(geo.size.height-18)))
                            }.frame(width:unit)
                        }
                    }
                }.frame(maxHeight:.infinity,alignment:.bottom)
            }.frame(height:compact ? 54:95)
            HStack {
                Text(deskDate(range.from).suffix(5))
                Spacer()
                if range.days.count>1{Text(deskDate(range.to).suffix(5))}
            }.font(.system(size:10,weight:.medium,design:.monospaced)).foregroundStyle(palette.dim)
        }.foregroundStyle(palette.ink).padding(16)
            .background(palette.paper.opacity(0.94),in:RoundedRectangle(cornerRadius:20,style:.continuous))
            .overlay(RoundedRectangle(cornerRadius:20).stroke(palette.light.opacity(0.48),lineWidth:1))
    }
    @ViewBuilder private var surface:some View{
        ZStack{
            LinearGradient(colors:[palette.paper,palette.light.opacity(0.9),palette.paper],startPoint:.topLeading,endPoint:.bottomTrailing)
            RadialGradient(colors:[palette.sky.opacity(0.6),.clear],center:.trailing,startRadius:4,endRadius:210)
            RadialGradient(colors:[palette.flare.opacity(0.62),.clear],center:.bottomLeading,startRadius:0,endRadius:230)
            if let picture {
                BackdropPrint(picture:picture,config:config)
            }else if let place{
                PlaceArt(key:place,limit:1920).aspectRatio(1.78,contentMode:.fill)
                    .saturation(config.style==5 ? 0:1).blur(radius:config.blur)
                    .overlay(Color.black.opacity(config.tint))
            }
            if backdrop{
                LinearGradient(colors:[.black.opacity(0.52),.black.opacity(0.33),.clear,.black.opacity(0.40)],startPoint:.top,endPoint:.bottom)
            }
        }.frame(width:360,height:height).clipped()
    }
    var body:some View{
        ZStack{
            surface
            VStack(alignment:.leading,spacing:0){
                HStack{
                    Text(title).font(.system(size:compact ? 26:33,weight:.semibold,design:.serif)).italic()
                    Spacer()
                    if !name.isEmpty{Text(name).lineLimit(1).minimumScaleFactor(0.64).font(.system(size:14,weight:.semibold))}
                }
                .padding(.bottom,compact ? 12:22)
                Rectangle().fill(ink.opacity(0.36)).frame(height:0.7)
                Spacer(minLength:8)
                summary
                Spacer(minLength:9)
                plot
                HStack(alignment:.center,spacing:4){
                    VesperMark().stroke(ink,style:StrokeStyle(lineWidth:3,lineCap:.square,lineJoin:.bevel)).frame(width:20,height:20)
                    Text("Calix").font(.system(size:16,weight:.bold,design:.rounded)).tracking(-0.65)
                    Spacer()
                    Text("VESPER").font(.system(size:9,weight:.semibold)).tracking(2)
                }.padding(.top,compact ? 10:21)
            }.foregroundStyle(ink).padding(.horizontal,23).padding(.vertical,compact ? 18:38)
            if let pet {
                let size:CGFloat=compact ? 88:142
                Image("Pet\(pet)").interpolation(.none).resizable().scaledToFit()
                    .frame(width:size,height:size).rotationEffect(.degrees(7))
                    .shadow(color:.black.opacity(0.12),radius:4,y:6)
                    .position(x:compact ? 285:270,y:height*(compact ? 0.306:0.37))
            }
        }
        .frame(width:360,height:height)
        .environment(\.dynamicTypeSize,.large)
        .environment(\.locale,Locale(identifier:"ko_KR"))
    }
}

struct RecordStudio:View{
    let library:CalixLibrary
    @State private var preset="seven"
    @State private var begin=Date.now
    @State private var end=Date.now
    @State private var orchard=false
    @State private var color=0
    @State private var height=640
    @State private var name=""
    @State private var picture:UIImage?
    @State private var config=PrintSettings()
    @State private var place:String?
    @State private var result:UIImage?
    @State private var failure=false
    @State private var prints=[UUID:UIImage]()
    init(library:CalixLibrary,orchard:Bool=false,date:Date?=nil){
        self.library=library
        _orchard=State(initialValue:orchard)
        _name=State(initialValue:library.data.preferences.nickname)
        if let date{
            _begin=State(initialValue:date);_end=State(initialValue:date);_preset=State(initialValue:"custom")
        }
    }
    private var dates:(Date,Date){
        let cal=StudyZone.calendar
        let now=cal.startOfDay(for:.now)
        switch preset{
        case "custom":return (begin,end)
        case "month":return (cal.dateInterval(of:.month,for:now)?.start ?? now,now)
        case "week":
            let day=(cal.component(.weekday,from:now)+5)%7
            return (cal.date(byAdding:.day,value:-day,to:now) ?? now,now)
        case "today":return (now,now)
        default:return (cal.date(byAdding:.day,value:preset=="seven" ? -6:-29,to:now) ?? now,now)
        }
    }
    private var ids:[UUID]{
        let low=deskDate(dates.0),high=deskDate(dates.1)
        let all=library.data.studyPrints ?? [:]
        return Array(all.keys.filter{$0>=low && $0<=high}.sorted(by:>).flatMap{all[$0] ?? []}.prefix(36))
    }
    private var valid:Bool{
        let span=StudyZone.calendar.dateComponents([.day],from:dates.0,to:dates.1).day ?? 0
        return deskDate(dates.0)<=deskDate(dates.1) && span<=3660
    }
    private var sheet:PrintedSheet {
        let range=StudyRange(from:dates.0,to:dates.1,history:library.data.focusHistory)
        return PrintedSheet(range:range,title:"Study log",name:name,palette:CardPalette.list[color],height:CGFloat(height),pet:orchard ? library.desk.petNumber:nil,place:place,picture:picture,config:config)
    }
    private var preview:some View{
        let h=CGFloat(height)
        let width:CGFloat=h>450 ? 222:274
        return sheet.scaleEffect(width/360).frame(width:width,height:h*width/360)
            .clipShape(RoundedRectangle(cornerRadius:16,style:.continuous)).shadow(color:.black.opacity(0.2),radius:10,y:7)
            .frame(maxWidth:.infinity).padding(.vertical,5)
            .accessibilityElement(children:.combine)
    }
    private var palette:some View{
        ScrollView(.horizontal,showsIndicators:false){
            HStack(spacing:15){
                ForEach(CardPalette.list.indices,id:\.self){i in
                    let p=CardPalette.list[i]
                    Button{color=i}label:{
                        VStack(spacing:8){
                            Circle().fill(LinearGradient(colors:[p.paper,p.sky,p.light],startPoint:.topLeading,endPoint:.bottomTrailing))
                                .frame(width:47,height:47)
                                .overlay{if color==i {Image(systemName:"checkmark").bold().foregroundStyle(p.ink)}}
                            Text(p.name).font(.caption)
                        }
                    }.buttonStyle(.plain).accessibilityAddTraits(color==i ? .isSelected:[])
                }
            }.padding(.horizontal,6)
        }
    }
    @ViewBuilder private var backgrounds:some View{
        if !ids.isEmpty{
            ScrollView(.horizontal,showsIndicators:false){
                HStack{
                    ForEach(ids,id:\.self){id in
                        if let thumb=prints[id]{
                            Button{
                                Task{
                                    guard let data=try? await Task.detached(priority:.userInitiated,operation:{try CalixDisk().photo(id)}).value,
                                          ids.contains(id),!library.locked else{return}
                                    picture=UIImage(data:data);place=nil
                                }
                            }label:{
                                Image(uiImage:thumb).resizable().scaledToFill().frame(width:58,height:70).clipped().clipShape(RoundedRectangle(cornerRadius:11))
                            }.accessibilityLabel("배경으로 사용")
                        }
                    }
                }
            }.task(id:ids){
                let load=ids
                let images=await Task.detached(priority:.utility){load.compactMap{key->(UUID,Data)? in
                    guard let data=try? CalixDisk().photo(key),let thumb=try? CalixDisk.jpeg(data,limit:180) else{return nil}
                    return (key,thumb)
                }}.value
                if !Task.isCancelled {prints=Dictionary(images.compactMap{(id,data) in UIImage(data:data).map{(id,$0)}},uniquingKeysWith:{a,_ in a})}
            }
        }
        SheetPhotoButton(title:"배경 사진 선택"){data in picture=UIImage(data:data);place=nil}
        if orchard{
            let state=library.desk.connectedRoom ?? library.desk.localRoom
            Menu("과수원 배경"){
                Button("새싹 과수원"){place="orchard";picture=nil}
                if let room=state,let c=CottageCatalogue.shared{
                    if room.regionID != "orchard" {Button("현재 지역"){place=room.regionID;picture=nil}}
                    let places=Array(CottageCatalogue.regionKeys.dropFirst())+c.chapters.flatMap{$0.destinations.map(\.id)}+(1...8).map{"end-"+String($0)}
                    ForEach(places.filter{room.canVisit($0,in:c)},id:\.self){id in
                        Button(c.bySky[id]?.name ?? c.title(id)){place=id;picture=nil}
                    }
                }
            }
        }
        if picture != nil || place != nil{
            if picture != nil{PrintControls(config:$config)}
            else{Slider(value:$config.blur,in:0...18){Text("흐림")};Slider(value:$config.tint,in:0...0.85){Text("명암")}}
            Button("기본 배경"){place=nil;picture=nil;config=PrintSettings()}
        }
    }
    private func generate(){
        let renderer=ImageRenderer(content:sheet)
        renderer.scale=3;renderer.isOpaque=true
        renderer.proposedSize=ProposedViewSize(width:360,height:CGFloat(height))
        if let image=renderer.uiImage,image.size.width==360{result=image}
        else {failure=true}
    }
    var body:some View{
        Form{
            if valid{
                preview.listRowInsets(.init()).listRowBackground(Color.clear)
                palette.listRowInsets(.init()).listRowBackground(Color.clear)
            }else{Text("시작일과 종료일을 확인하세요. 최대 10년까지 선택할 수 있습니다.")}
            Section{
                Picker("카드",selection:$orchard){Text("학습 기록").tag(false);Text("별빛 과수원").tag(true)}.pickerStyle(.segmented)
                Picker("사이즈",selection:$height){
                    Text("스토리").tag(640);Text("세로").tag(450);Text("정사각형").tag(360)
                }.pickerStyle(.segmented)
                Picker("기간",selection:$preset){
                    Text("오늘").tag("today");Text("이번 주").tag("week");Text("최근 7일").tag("seven")
                    Text("이번 달").tag("month");Text("최근 30일").tag("thirty");Text("직접 지정").tag("custom")
                }
                if preset=="custom" {
                    DatePicker("시작일",selection:$begin,in:...Date.now,displayedComponents:.date)
                    DatePicker("종료일",selection:$end,in:...Date.now,displayedComponents:.date)
                }
                TextField("표시할 이름 (선택)",text:Binding(get:{name},set:{name=String($0.prefix(30))}))
            }
            Section("배경"){backgrounds}
        }.studySurface().environment(\.timeZone,StudyZone.calendar.timeZone).navigationTitle("기록 카드").navigationBarTitleDisplayMode(.inline)
        .toolbar{
            ToolbarItem(placement:.primaryAction){
                Button(action:generate){Label("내보내기",systemImage:"square.and.arrow.up")}.disabled(!valid)
            }
        }
        .sheet(isPresented:Binding(get:{result != nil},set:{if !$0{result=nil}})){
            if let result{
                NavigationStack{
                    VStack(spacing:18){
                        Image(uiImage:result).resizable().scaledToFit()
                        let image=Image(uiImage:result)
                        ShareLink(item:image,preview:SharePreview("Calix",image:image)){
                            Label("공유",systemImage:"square.and.arrow.up").frame(maxWidth:.infinity)
                        }.buttonStyle(.borderedProminent)
                    }.padding().navigationTitle("1080 × \(height*3)").navigationBarTitleDisplayMode(.inline)
                    .toolbar{ToolbarItem(placement:.confirmationAction){Button("닫기"){self.result=nil}}}
                }
            }
        }.alert("기록 카드를 만들 수 없습니다.",isPresented:$failure){Button("닫기",role:.cancel){}}
    }
}

#if DEBUG
@MainActor enum PrintChecks{
    static func test()throws{
        let now=Date.now
        let prior=StudyZone.calendar.date(byAdding:.day,value:-29,to:now) ?? now
        let sample=StudyRange(from:prior,to:now,history:[CalixFocusRecord(id:UUID(),started:now,seconds:600)])
        guard sample.days.count==30,sample.total==600,sample.bars.reduce(0,+)==600,CardPalette.list.count==9 else{throw ExchangeIssue.key}
        for (index,pixels) in [1080,1350,1920].enumerated(){
            let sheet=PrintedSheet(range:sample,title:"Study log",name:"테스트",palette:CardPalette.list[index],height:CGFloat(pixels)/3,pet:0,place:nil,picture:nil,config:PrintSettings())
            let engine=ImageRenderer(content:sheet)
            engine.scale=3
            guard let image=engine.uiImage?.cgImage,image.height==pixels,image.width==1080 else{throw ExchangeIssue.key}
            if index==0 {
                guard let jpeg=UIImage(cgImage:image).jpegData(compressionQuality:0.9) else{throw ExchangeIssue.key}
                let thumb=try CalixDisk.jpeg(jpeg,limit:120)
                let disk=CalixDisk()
                let id=try disk.addPrint(thumb)
                defer{disk.discard(id)}
                guard try disk.photo(id)==thumb,UIImage(data:thumb)?.cgImage?.width==120 else{throw ExchangeIssue.key}
            }
        }
    }
}
#endif
