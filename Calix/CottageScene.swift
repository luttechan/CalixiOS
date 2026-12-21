import SwiftUI
import WebKit
import ImageIO

enum CottagePictures {
    static let cache:NSCache<NSString,UIImage> = {
        let c=NSCache<NSString,UIImage>()
        c.totalCostLimit=27*1024*1024;c.countLimit=70
        return c
    }()
    static func fetch(_ filename:String,maxWidth:Int=0)->UIImage? {
        guard !filename.isEmpty,filename.unicodeScalars.allSatisfy({$0.isASCII && ("0123456789abcdefghijklmnopqrstuvwxyz_-.".unicodeScalars.contains($0))}),
              !filename.contains(".."),let root=CottageCatalogue.directory else {return nil}
        let key="\(filename)@\(maxWidth)" as NSString
        if let old=cache.object(forKey:key){return old}
        let url=root.appendingPathComponent(filename)
        let image:UIImage?
        if maxWidth>0,let src=CGImageSourceCreateWithURL(url as CFURL,nil),
           let cg=CGImageSourceCreateThumbnailAtIndex(src,0,[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:maxWidth,kCGImageSourceCreateThumbnailWithTransform:true] as CFDictionary) {image=UIImage(cgImage:cg)}
        else{image=UIImage(contentsOfFile:url.path)}
        if let image {
            let cost=(image.cgImage?.bytesPerRow ?? 0)*(image.cgImage?.height ?? 0)
            cache.setObject(image,forKey:key,cost:cost)
        }
        return image
    }
    static func tile(_ name:String,col:Int,row:Int,index:Int)->CGImage? {
        guard index>=0,index<col*row,let img=fetch(name)?.cgImage else{return nil}
        let x=(index%col)*img.width/col,y=(index/col)*img.height/row
        return img.cropping(to:CGRect(x:x,y:y,width:img.width/col,height:img.height/row))
    }
}
struct CottageTile:View {
    let key:String
    var size:CGFloat=50
    var body:some View {
        Group {
            if let data=CottageCatalogue.shared,let i=data.index[key] ?? data.palettes.firstIndex(where:{"desk-"+$0==key}).map({$0+data.items.count}),
               let art=CottagePictures.tile("tiles-\(i/100).png",col:10,row:10,index:i%100) {
                Image(decorative:art,scale:1).resizable().interpolation(.high).scaledToFit()
            } else {
                Image(systemName:"shippingbox").font(.title3).foregroundStyle(.secondary)
            }
        }.frame(width:size,height:size).accessibilityHidden(true)
    }
}
struct PlaceArt:View {
    let key:String
    var limit:Int=1000
    var body:some View {
        Group {
            if let n=JourneyTitle.key.firstIndex(of:key),let art=CottagePictures.fetch("route-"+JourneyTitle.art[n],maxWidth:limit) {
                Image(uiImage:art).resizable()
            } else if let n=CottageCatalogue.regionKeys.firstIndex(of:key),
               let tile=CottagePictures.tile("orchard-home-regions.webp",col:n==0 ? 6:3,row:n==0 ? 4:2,index:n) {
                Image(decorative:tile,scale:1).resizable()
            } else if let art=CottagePictures.fetch(key.hasPrefix("route-") ? key:key+(key.hasPrefix("map-") ? ".png":".webp"),maxWidth:limit) {
                Image(uiImage:art).resizable()
            } else {LinearGradient(colors:[.indigo,.black],startPoint:.top,endPoint:.bottom)}
        }.accessibilityHidden(true)
    }
}
private struct FrameModel:Encodable,Equatable {
    let room,wallpaper,lighting,region,sky:String
    let finish:[String:String]
    let plan:DeskRow?
}

/// Only the bundled room paint layers are rendered in WebKit. No script can call an app command.
private struct PaperRoom:UIViewRepresentable {
    let drawing:FrameModel
    @Binding var visible:Bool
    func makeCoordinator()->Coordinator {Coordinator(self)}
    func makeUIView(context:Context)->WKWebView {
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        let view=WKWebView(frame:.zero,configuration:config)
        view.navigationDelegate=context.coordinator
        view.isOpaque=false;view.backgroundColor = .clear
        view.isUserInteractionEnabled=false;view.scrollView.isScrollEnabled=false
        view.scrollView.contentInsetAdjustmentBehavior = .never
        context.coordinator.load(view)
        return view
    }
    func updateUIView(_ view:WKWebView,context:Context) {
        context.coordinator.host=self
        context.coordinator.render(view)
    }
    static func dismantleUIView(_ view:WKWebView,coordinator:Coordinator) {
        view.stopLoading();view.navigationDelegate=nil
    }
    @MainActor final class Coordinator:NSObject,WKNavigationDelegate {
        var host:PaperRoom
        var rendered:FrameModel?
        var loaded=false
        var retried=false
        init(_ host:PaperRoom){self.host=host}
        func load(_ v:WKWebView) {
            loaded=false;rendered=nil
            if let root=CottageCatalogue.directory {
                v.loadFileURL(root.appendingPathComponent("Scene/index.html"),allowingReadAccessTo:root)
            }
        }
        func render(_ view:WKWebView) {
            guard loaded,rendered != host.drawing,let bytes=try? JSONEncoder().encode(host.drawing),
                  let model=try? JSONSerialization.jsonObject(with:bytes) else{return}
            rendered=host.drawing
            view.callAsyncJavaScript("window.displayRoom(model); await new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(resolve))); return true",
                arguments:["model":model],in:nil,in:.page){[weak self] result in
                if case .success=result {self?.host.visible=true}
                else {self?.rendered=nil}
            }
        }
        func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!) {loaded=true;render(webView)}
        func webViewWebContentProcessDidTerminate(_ webView:WKWebView){
            host.visible=false
            if !retried {retried=true;load(webView)}
        }
        func webView(_ webView:WKWebView,decidePolicyFor navigationAction:WKNavigationAction,decisionHandler:@escaping (WKNavigationActionPolicy)->Void) {
            guard navigationAction.request.url?.isFileURL==true,navigationAction.request.url?.lastPathComponent=="index.html" else {decisionHandler(.cancel);return}
            decisionHandler(.allow)
        }
    }
}

struct FriendBeat:Equatable {
    var action:String=""
    var variant:Int=0
    var id=UUID()
}
struct CottageFriend:View {
    let who:String
    var beat:FriendBeat
    var size:CGFloat=96
    @State private var frame=0
    @Environment(\.accessibilityReduceMotion) private var reduced
    @Environment(\.scenePhase) private var phase
    private var current:CGImage? {
        if who=="gana" {
            let cell:Int
            switch frame {
            case 0:cell=0
            case 1...3:cell=1
            case 4...7,60...63:cell=2
            case 8...11:cell=9
            case 12...15:cell=frame<14 ? 3:4
            case 16...19:cell=7
            case 20...47:cell=frame%4<2 ? 5:6
            default:cell=8
            }
            return CottagePictures.tile("companion.png",col:5,row:2,index:cell)
        }
        let set=frame>=60 ? 0:frame/16
        let sheet=["motion","care","snacks","cheeks"][min(set,3)]
        return CottagePictures.tile("orchard-clone-"+sheet+".png",col:4,row:set==0 ? 5:4,index:frame>=60 ? 16+frame-60:frame%16)
    }
    private func animate()async {
        frame=0
        guard phase == .active,!reduced else{return}
        var sequence=[(Int,Int)]()
        switch beat.action {
        case "greet":sequence=[(8,120),(9,205),(10,355),(11,220)]
        case "water":sequence=[(12,155),(13,185),(14,335),(15,225)]
        case "pet":sequence=[(16,140),(17,150),(18,170),(17,120),(18,185),(19,160)]
        case "gift","feed":
            let first=(beat.action=="gift" ? 20:32)+4*max(0,min(beat.action=="gift" ? 2:3,beat.variant))
            sequence=[(first,210),(first+1,235),(first+2,370),(first+3,325)]
        case "cheek":
            let n=beat.variant==0 ? 48:52
            sequence=[(n,140),(n+1,220),(n+2,315),(n+3,460),(63,210)]
        case "walk":sequence=(0..<16).map{($0<8 ? 4+$0%4:60+$0%4,115)}
        default:break
        }
        if ["water","feed","pet"].contains(beat.action) {
            sequence.insert(contentsOf:[(4,80),(5,80),(6,80),(7,80)],at:0)
            if who=="clone"{sequence.append(contentsOf:[(60,80),(61,80),(62,80),(63,80)])}
        }
        do {
            for (i,t) in sequence {try Task.checkCancellation();frame=i;try await Task.sleep(for:.milliseconds(t))}
            while !Task.isCancelled {
                for (i,t) in [(0,3600),(1,55),(2,95),(1,65),(0,2900),(3,who=="gana" ? 145:450)] {
                    try Task.checkCancellation();frame=i;try await Task.sleep(for:.milliseconds(t))
                }
            }
        } catch {}
    }
    var body:some View {
        ZStack(alignment:.bottom){
            Ellipse().fill(.black.opacity(0.26)).frame(width:size*0.56,height:size*0.09).blur(radius:1)
            if let current {
                Image(decorative:current,scale:1).resizable().interpolation(who=="gana" ? .none:.high).scaledToFit()
                    .frame(width:size,height:size*1.26,alignment:.bottom)
            }
        }
        .task(id:beat.id.uuidString+String(reduced)+String(phase == .active)){await animate()}
        .accessibilityLabel(who=="gana" ? "가나":"클로네")
    }
}

struct EquippedFruit:View {
    let tier:Int
    let gear:[String:String]
    let size:CGFloat
    @State private var bounce=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        ZStack {
            Ellipse().fill(Color.black.opacity(0.26)).frame(width:size*0.68,height:size*0.13).blur(radius:1).offset(y:size*0.42)
            ZStack {
                Image("Pet\(max(0,min(29,tier)))").interpolation(.none).resizable().scaledToFit().frame(width:size,height:size)
                if let charm=gear["trinket"] {CottageTile(key:charm,size:size*0.37).offset(x:-size*0.28,y:-size*0.29)}
                if let weapon=gear["weapon"] {CottageTile(key:weapon,size:size*0.57).rotationEffect(.degrees(13)).offset(x:size*0.41,y:size*0.07)}
            }
            .offset(y:bounce && !reduced ? -size*0.042:0)
        }.onAppear{if !reduced {withAnimation(.easeInOut(duration:1.12).repeatForever(autoreverses:true)){bounce=true}}}
            .accessibilityLabel(CottageCatalogue.names[max(0,min(29,tier))])
    }
}
private struct FurnitureAnchor:View {
    let store:CottageStore
    let key:String
    let slot:String
    let editable:Bool
    let w:CGFloat
    let h:CGFloat
    @GestureState private var offset=CGSize.zero
    private var location:(CGFloat,CGFloat,CGFloat){
        switch slot {
        case "wall":return (0.735,0.368,0.144)
        case "floor":return (0.748,0.719,0.20)
        case "desk":return (0.315,0.651,0.16)
        default:return (0.50,0.775,0.36)
        }
    }
    private var origin:[Int]{store.current.offsets[slot] ?? [0,0]}
    private func move(_ dx:Int,_ dy:Int) {
        store.send(.place(slot,(origin.first ?? 0)+dx,(origin.last ?? 0)+dy))
    }
    var body:some View {
        let (x,y,width)=location
        let point=origin
        ZStack {
            if slot=="desk" {
                CottageTile(key:"desk-"+(store.current.plan?["palette"]?.string ?? (store.state.who=="gana" ? "walnut":"rose")),size:w*0.202)
                    .offset(y:h*0.128)
            }
            CottageTile(key:key,size:w*width).shadow(color:.black.opacity(0.28),radius:2,y:2)
                .scaleEffect(x:1,y:slot=="rug" ? 0.58:1)
        }.contentShape(Rectangle())
        .overlay {if editable{RoundedRectangle(cornerRadius:8).stroke(.white,style:StrokeStyle(lineWidth:1.3,dash:[3,2])).shadow(radius:2)}}
        .gesture(DragGesture(minimumDistance:3,coordinateSpace:.global).updating($offset){v,s,_ in s=v.translation}.onEnded{v in
            guard editable && w>0 && h>0 else{return}
            move(Int((100*v.translation.width/w).rounded()),Int((100*v.translation.height/h).rounded()))
        },including:editable ? .all:.none)
        .position(x:w*(x+CGFloat(point.first ?? 0)/100)+offset.width,y:h*(y+CGFloat(point.last ?? 0)/100)+offset.height)
        .allowsHitTesting(editable)
        .accessibilityElement(children:.ignore).accessibilityLabel(store.catalog.title(key))
        .accessibilityAction(named:"왼쪽"){move(-2,0)}.accessibilityAction(named:"오른쪽"){move(2,0)}
        .accessibilityAction(named:"위로"){move(0,-2)}.accessibilityAction(named:"아래로"){move(0,2)}
    }
}
struct CottageScene:View {
    let store:CottageStore
    var editable=false
    var tap:()->Void={}
    @State private var visible=false
    var body:some View {
        let state=store.state
        let room=store.current
        let frame=FrameModel(room:state.who,wallpaper:room.wallpaper,lighting:"day",region:state.region,sky:state.sky,finish:room.finish,plan:room.plan)
        Color.clear.aspectRatio(4/3,contentMode:.fit).overlay{
            GeometryReader{geo in
                let w=geo.size.width,h=geo.size.height
                ZStack {
                    if let art=CottagePictures.fetch("orchard-room-"+(state.who=="gana" ? "cocoa":"berrybow")+".webp",maxWidth:1024) {
                        Image(uiImage:art).resizable().scaledToFill().accessibilityHidden(true)
                    }
                    PaperRoom(drawing:frame,visible:$visible).opacity(visible ? 1:0).allowsHitTesting(false).accessibilityHidden(true)
                    ForEach(["rug","wall","floor","desk"],id:\.self){part in
                        if let piece=room.pieces[part] {
                            FurnitureAnchor(store:store,key:piece,slot:part,editable:editable,w:w,h:h)
                        }
                    }
                    Button(action:tap){
                        CottageFriend(who:state.who,beat:store.reaction,size:w*0.262)
                    }.buttonStyle(.plain).position(x:w*0.497,y:h*0.662).allowsHitTesting(!editable)
                    EquippedFruit(tier:store.activeTier,gear:state.gear,size:w*0.142).position(x:w*0.625,y:h*0.795)
                        .allowsHitTesting(false)
                    if room.lighting=="night" {RadialGradient(colors:[.indigo.opacity(0.06),.black.opacity(0.56)],center:.center,startRadius:8,endRadius:w*0.64).allowsHitTesting(false)}
                    if room.lighting=="dusk" {LinearGradient(colors:[.orange.opacity(0.18),.purple.opacity(0.21)],startPoint:.topLeading,endPoint:.bottomTrailing).allowsHitTesting(false)}
                }.frame(width:w,height:h)
            }
        }.clipShape(.rect(cornerRadius:20)).overlay{RoundedRectangle(cornerRadius:20).stroke(.white.opacity(0.12))}
    }
}
