import SwiftUI
import PhotosUI
import CryptoKit
import ImageIO

struct PrintSettings:Codable,Hashable{
    var scale:Double=1
    var x:Double=0
    var y:Double=0
    var blur:Double=0
    var tint:Double=0.25
    var style=0
    static let effects=["원본","소프트","꽃잎","별빛","필름","흑백"]
}
struct DialSettings:Codable,Hashable {
    var dial="plain"
    var scene="ink"
    var print=PrintSettings()
    var picture:UUID?
    var hidden=false
}
extension CalixDisk {
    private func path(_ id:UUID)throws->URL{
        var dir=try file().deletingLastPathComponent().appendingPathComponent("StudyPrints",isDirectory:true)
        if !FileManager.default.fileExists(atPath:dir.path){
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            var flags=URLResourceValues();flags.isExcludedFromBackup=true
            try dir.setResourceValues(flags)
        }
        return dir.appendingPathComponent(id.uuidString+".vimg")
    }
    static func jpeg(_ data:Data,limit:Int=1920)throws->Data{
        guard data.count<=64*1024*1024,
              let source=CGImageSourceCreateWithData(data as CFData,nil),CGImageSourceGetCount(source)>0 else{throw CocoaError(.fileReadCorruptFile)}
        let options:[CFString:Any]=[kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:limit]
        guard let rendered=CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary) else {throw CocoaError(.fileReadCorruptFile)}
        let output=NSMutableData()
        guard let encoder=CGImageDestinationCreateWithData(output,"public.jpeg" as CFString,1,nil) else{throw CocoaError(.fileWriteUnknown)}
        CGImageDestinationAddImage(encoder,rendered,[kCGImageDestinationLossyCompressionQuality:0.88] as CFDictionary)
        guard CGImageDestinationFinalize(encoder) else{throw CocoaError(.fileWriteUnknown)}
        return output as Data
    }
    func addPrint(_ data:Data)throws->UUID{
        let id=UUID()
        let box=try AES.GCM.seal(data,using:key(create:true),authenticating:Data(id.uuidString.utf8))
        guard let bytes=box.combined else{throw CocoaError(.fileWriteUnknown)}
        try bytes.write(to:path(id),options:[.atomic,.completeFileProtection])
        return id
    }
    func photo(_ id:UUID)throws->Data{
        let bytes=try Data(contentsOf:path(id))
        return try AES.GCM.open(AES.GCM.SealedBox(combined:bytes),using:key(create:false),authenticating:Data(id.uuidString.utf8))
    }
    func discard(_ id:UUID){if let url=try? path(id){try? FileManager.default.removeItem(at:url)}}
    func erasePrints(){
        guard let dir=try? file().deletingLastPathComponent().appendingPathComponent("StudyPrints",isDirectory:true),
              let all=try? FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:nil) else{return}
        for file in all where file.pathExtension=="vimg" && UUID(uuidString:file.deletingPathExtension().lastPathComponent) != nil{try? FileManager.default.removeItem(at:file)}
    }
}

struct BackdropPrint:View {
    let picture:UIImage
    let config:PrintSettings
    var body:some View {
        GeometryReader{geo in
            let w=geo.size.width, h=geo.size.height
            let zoom=max(w/max(1,picture.size.width),h/max(1,picture.size.height))*max(1,min(4,config.scale))
            let sw=zoom*picture.size.width,sh=zoom*picture.size.height
            Image(uiImage:picture).resizable().frame(width:sw,height:sh)
                .position(x:w/2-config.x*(sw-w)/2,y:h/2-config.y*(sh-h)/2)
                .saturation(config.style==5 ? 0:config.style==4 ? 0.68:config.style==1 ? 0.84:1)
                .blur(radius:config.blur*w/360)
            if config.style==1{Color.white.opacity(0.22)}
            if config.style==4{Color.brown.opacity(0.15)}
            if config.style==2 || config.style==3{
                Canvas{ctx,size in
                    for i in 0..<37 {
                        let p=CGPoint(x:Double(i*43%101)/101*w,y:Double(i*59%89)/89*h)
                        var layer=ctx
                        layer.opacity=0.38+0.14*Double(i%4)
                        layer.translateBy(x:p.x,y:p.y)
                        layer.rotate(by:.degrees(Double(i*93%150)))
                        let a=w*Double(3+i%5)/360
                        if config.style==2 {
                            layer.fill(Path(ellipseIn:CGRect(x:-a/2,y:-a,width:a,height:1.8*a)),with:.color(.pink.opacity(0.62)))
                        }else {
                            var shape=Path()
                            shape.move(to:CGPoint(x:0,y:-a))
                            shape.addLines([CGPoint(x:a*0.2,y:-a*0.2),CGPoint(x:a,y:0),CGPoint(x:a*0.2,y:a*0.2),CGPoint(x:0,y:a),CGPoint(x:-a*0.2,y:a*0.2),CGPoint(x:-a,y:0),CGPoint(x:-a*0.2,y:-a*0.2)])
                            shape.closeSubpath()
                            layer.fill(shape,with:.color(.white))
                        }
                    }
                }
            }
            Color.black.opacity(config.tint)
        }.clipped().accessibilityHidden(true)
    }
}
struct PrintControls:View{
    @Binding var config:PrintSettings
    private func adjust(_ name:String,_ icon:String,_ value:Binding<Double>,_ range:ClosedRange<Double>)->some View {
        HStack{
            Image(systemName:icon).foregroundStyle(.secondary).frame(width:23)
            Slider(value:value,in:range).accessibilityLabel(name)
            Text(name).font(.caption).frame(minWidth:46,alignment:.trailing)
        }
    }
    var body:some View{
        Picker("필터",selection:$config.style){
            ForEach(PrintSettings.effects.indices,id:\.self){i in Text(PrintSettings.effects[i]).tag(i)}
        }
        adjust("확대","plus.magnifyingglass",$config.scale,1...4)
        adjust("가로","arrow.left.and.right",$config.x,-1...1)
        adjust("세로","arrow.up.and.down",$config.y,-1...1)
        adjust("흐림","drop",$config.blur,0...18)
        adjust("명암","sun.max",$config.tint,0...0.85)
        Button("사진 조정 초기화"){config=PrintSettings()}
    }
}
struct SheetPhotoButton:View{
    var title="사진 선택"
    let result:(Data)->Void
    @State private var item:PhotosPickerItem?
    @State private var error=false
    @State private var busy=false
    var body:some View{
        PhotosPicker(selection:$item,matching:.images){
            if busy{ProgressView()}else{Label(title,systemImage:"photo.on.rectangle")}
        }.disabled(busy)
        .task(id:item){
            guard let item else{return}
            busy=true
            defer{busy=false;self.item=nil}
            do{
                guard let data=try await item.loadTransferable(type:Data.self),!data.isEmpty else{throw CocoaError(.fileReadUnknown)}
                let bytes=try await Task.detached(priority:.userInitiated){try CalixDisk.jpeg(data)}.value
                try Task.checkCancellation()
                result(bytes)
            }catch{if !Task.isCancelled{self.error=true}}
        }.alert("사진을 열 수 없습니다.",isPresented:$error){Button("확인",role:.cancel){}}message:{Text("64MB 이하 이미지로 다시 시도하세요.")}
    }
}

struct DayPhotos:View{
    let library:CalixLibrary
    let day:String
    @State private var photos=[UUID:UIImage]()
    @State private var removing:UUID?
    @State private var selected:UUID?
    private var ids:[UUID]{library.data.studyPrints?[day] ?? []}
    private func add(_ data:Data){
        guard ids.count<6,!library.locked else{return}
        do{
            let new=try CalixDisk().addPrint(data)
            if !library.update({value in
                var roll=value.studyPrints ?? [:]
                roll[day,default:[]].append(new)
                value.studyPrints=roll
            }){CalixDisk().discard(new)}
        }catch{library.issue="사진을 저장하지 못했습니다."}
    }
    private func remove(){
        guard let id=removing else{return}
        let ok=library.update{value in
            value.studyPrints?[day]?.removeAll{$0==id}
            if value.studyPrints?[day]?.isEmpty==true{value.studyPrints?[day]=nil}
        }
        if ok{CalixDisk().discard(id);photos[id]=nil}
    }
    var body:some View{
        Section{
            if !ids.isEmpty{
                ScrollView(.horizontal,showsIndicators:false){
                    HStack(spacing:10){
                        ForEach(ids,id:\.self){id in
                            Button{selected=id}label:{
                                Group{
                                    if let photo=photos[id]{Image(uiImage:photo).resizable().scaledToFill()}
                                    else{Image(systemName:"photo").font(.title)}
                                }.frame(width:90,height:100).clipped().clipShape(RoundedRectangle(cornerRadius:14))
                            }.buttonStyle(.plain).accessibilityLabel("사진 열기")
                            .contextMenu{
                                Button("기록 카드 배경으로",systemImage:"rectangle.stack"){
                                    library.update{$0.studyPrints?[day]=[id]+ids.filter{$0 != id}}
                                }
                                Button("사진 삭제",systemImage:"trash",role:.destructive){removing=id}
                            }
                        }
                    }
                }
            }
            if ids.count<6{SheetPhotoButton(title:"공부 사진 추가",result:add)}
        }header:{Text("이 기기의 사진 \(ids.count)/6")}
        .task(id:ids){
            let load=ids
            let list=await Task.detached(priority:.utility){load.compactMap{key->(UUID,Data)? in
                guard let data=try? CalixDisk().photo(key) else{return nil}
                return (key,data)
            }}.value
            if !Task.isCancelled{ photos=Dictionary(list.compactMap{(id,data) in UIImage(data:data).map{(id,$0)}},uniquingKeysWith:{a,_ in a}) }
        }
        .sheet(isPresented:Binding(get:{selected != nil},set:{if !$0{selected=nil}})){
            if let id=selected {
                NavigationStack{
                    Group{
                        if let photo=photos[id] { Image(uiImage:photo).resizable().scaledToFit() }
                        else {ContentUnavailableView("사진을 열 수 없습니다",systemImage:"photo")}
                    }.navigationTitle(day).navigationBarTitleDisplayMode(.inline)
                    .toolbar{
                        ToolbarItem(placement:.cancellationAction){Button("닫기"){selected=nil}}
                        ToolbarItem(placement:.destructiveAction){Button(role:.destructive){selected=nil;removing=id}label:{Label("삭제",systemImage:"trash")}}
                    }
                }
            }
        }
        .confirmationDialog("이 기록에서 사진을 삭제할까요?",isPresented:Binding(get:{removing != nil},set:{if !$0{removing=nil}}),titleVisibility:.visible){
            Button("삭제",role:.destructive){remove()}
        }
    }
}
