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
    static func cocoa(_ pose:Int)->CGImage? {
        guard (0..<32).contains(pose),let art=fetch(pose<16 ? "cocoa-faces.png":"cocoa-reactions.png")?.cgImage else{return nil}
        // Align the feet even when the pose has a prop on one side.
        let x=[187,475,789,1102,188,488,795,1105,188,484,796,1110,189,482,796,1109,
               171,483,795,1109,171,483,795,1109,174,484,790,1090,178,484,787,1090][pose]
        let y=[0,313,627,940,0,313,627,940][pose/4]
        return art.cropping(to:CGRect(x:x-138,y:y,width:276,height:313))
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
        var requestID=0
        var loaded=false
        var retried=false
        init(_ host:PaperRoom){self.host=host}
        func load(_ v:WKWebView) {
            requestID+=1;loaded=false;rendered=nil
            if let root=CottageCatalogue.directory {
                v.loadFileURL(root.appendingPathComponent("Scene/index.html"),allowingReadAccessTo:root)
            }
        }
        func render(_ view:WKWebView) {
            guard loaded,rendered != host.drawing,let bytes=try? JSONEncoder().encode(host.drawing),
                  let model=try? JSONSerialization.jsonObject(with:bytes) else{return}
            rendered=host.drawing
            requestID+=1
            let ticket=requestID
            view.callAsyncJavaScript("return await window.displayRoom(model)",
                arguments:["model":model],in:nil,in:.page){[weak self] result in
                guard let self,self.requestID==ticket else{return}
                guard case .success(let ready)=result,ready as? Bool==true else{
                    self.rendered=nil
                    self.host.visible=false
                    return
                }
                self.host.visible=true
                #if DEBUG
                if CalixScreenshot.page=="cottage" {
                    let flag=URL.documentsDirectory.appendingPathComponent("calix-room.txt")
                    try? Data("READY".utf8).write(to:flag,options:.atomic)
                }
                #endif
            }
        }
        func webView(_ webView:WKWebView,didFinish navigation:WKNavigation!) {loaded=true;render(webView)}
        func webViewWebContentProcessDidTerminate(_ webView:WKWebView){
            requestID+=1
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
        if who=="gana" {return CottagePictures.cocoa(frame)}
        let set=frame>=60 ? 0:frame/16
        let sheet=["motion","care","snacks","cheeks"][min(set,3)]
        return CottagePictures.tile("orchard-clone-"+sheet+".png",col:4,row:set==0 ? 5:4,index:frame>=60 ? 16+frame-60:frame%16)
    }
    private func animate()async {
        frame=0
        guard phase == .active,!reduced else{return}
        var sequence=[(Int,Int)]()
        if who=="gana" {
            switch beat.action {
            case "walk":
                sequence=(0..<16).map{(16+$0%8,108)}
            case "cheek":
                let n=beat.variant==0 ? 24:26
                sequence=[(n,135),(n+1,500),(n,90),(14,700),(12+beat.variant,370)]
            case "press":sequence=[(28,135),(29,220),(28,110),(29,240),(14,575)]
            case "feed":sequence=[(1,75),(8+min(3,max(0,beat.variant)),1150),(15,480),(2,85)]
            case "pet":sequence=[(2,100),(15,850),(3,440)]
            case "water":sequence=[(1,115),(5,1260),(3,420)]
            case "gift":sequence=[(6,720),([30,9,7][min(2,max(0,beat.variant))],1230),(15,420)]
            case "study":sequence=[(7,1320),(31,820),(1,120),(0,120)]
            case "greet":sequence=[(3,160),(4,675),(3,490)]
            default:break
            }
        } else {
            switch beat.action {
            case "greet":sequence=[(8,120),(9,205),(10,355),(11,220)]
            case "water":sequence=[(12,155),(13,185),(14,335),(15,225)]
            case "pet":sequence=[(16,140),(17,150),(18,170),(17,120),(18,185),(19,160)]
            case "gift","feed":
                let first=(beat.action=="gift" ? 20:32)+4*max(0,min(beat.action=="gift" ? 2:3,beat.variant))
                sequence=[(first,210),(first+1,235),(first+2,370),(first+3,325)]
            case "study":sequence=[(28,240),(29,330),(30,620),(31,380)]
            case "press":sequence=[(56,140),(57,190),(58,210),(59,400)]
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
        }
        do {
            for (i,t) in sequence {try Task.checkCancellation();frame=i;try await Task.sleep(for:.milliseconds(t))}
            while !Task.isCancelled {
                for (i,t) in [(0,3600),(1,55),(2,95),(1,65),(0,2900),(who=="gana" ? 0:3,450)] {
                    try Task.checkCancellation();frame=i;try await Task.sleep(for:.milliseconds(t))
                }
            }
        } catch {}
    }
    var body:some View {
        ZStack(alignment:.bottom){
            Ellipse().fill(.black.opacity(0.26)).frame(width:size*0.56,height:size*0.09).blur(radius:1)
            if let current {
                Image(decorative:current,scale:1).resizable().interpolation(.high).scaledToFit()
                    .frame(width:who=="gana" ? size*0.94:size,height:who=="gana" ? size*1.06:size*1.26,alignment:.bottom)
                    .frame(width:size,height:size*1.26,alignment:.bottom)

            }
        }
        .task(id:who+beat.id.uuidString+String(reduced)+String(phase == .active)){await animate()}
        .accessibilityLabel(who=="gana" ? "가나":"클로네")
    }
}


private struct FriendTouch:ViewModifier {
    let store:CottageStore
    let tap:()->Void
    func body(content:Content)->some View {
        content
            .contentShape(Rectangle())
            .onTapGesture(perform:tap)
            .onLongPressGesture(minimumDuration:0.45,maximumDistance:12){store.reaction=FriendBeat(action:"press")}
            .simultaneousGesture(DragGesture(minimumDistance:15).onEnded{v in
                guard abs(v.translation.width)>max(14,abs(v.translation.height)) else{return}
                store.reaction=FriendBeat(action:"cheek",variant:v.translation.width<0 ? 0:1)
            })
            .accessibilityAddTraits(.isButton)
            .accessibilityAction{tap()}
            .accessibilityAction(named:"머리 꾹 누르기"){store.reaction=FriendBeat(action:"press")}
            .accessibilityAction(named:"볼 당기기"){store.reaction=FriendBeat(action:"cheek")}
    }
}
extension View {
    func playWithFriend(_ store:CottageStore,tap:@escaping ()->Void)->some View{modifier(FriendTouch(store:store,tap:tap))}
}

struct EquippedFruit:View {
    var grape=false
    let tier:Int
    let gear:[String:String]
    let size:CGFloat
    private var petImage:Image{
        if grape,let art=CottagePictures.fetch("vista-grape.png"){return Image(uiImage:art)}
        return Image("Pet\(max(0,min(29,tier)))")
    }
    @State private var bounce=false
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body:some View {
        ZStack {
            Ellipse().fill(Color.black.opacity(0.26)).frame(width:size*0.68,height:size*0.13).blur(radius:1).offset(y:size*0.42)
            ZStack {
                petImage.interpolation(.none).resizable().scaledToFit().frame(width:size,height:size)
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
                    CottageFriend(who:state.who,beat:store.reaction,size:w*0.262)
                        .playWithFriend(store,tap:tap).position(x:w*0.497,y:h*0.662).allowsHitTesting(!editable)
                    EquippedFruit(grape:store.visibleGrape,tier:store.activeTier,gear:state.gear,size:w*0.142).position(x:w*0.625,y:h*0.795)
                        .allowsHitTesting(false)
                    if room.lighting=="night" {RadialGradient(colors:[.indigo.opacity(0.06),.black.opacity(0.56)],center:.center,startRadius:8,endRadius:w*0.64).allowsHitTesting(false)}
                    if room.lighting=="dusk" {LinearGradient(colors:[.orange.opacity(0.18),.purple.opacity(0.21)],startPoint:.topLeading,endPoint:.bottomTrailing).allowsHitTesting(false)}
                }.frame(width:w,height:h)
            }
        }.clipShape(.rect(cornerRadius:20)).overlay{RoundedRectangle(cornerRadius:20).stroke(.white.opacity(0.12))}
    }
}
