import SwiftUI
import Foundation
import PDFKit
import CryptoKit
import ImageIO

// Only return a file when we can preserve its encoded image stream.
struct InlinePrint:Identifiable {
    let id:Data
    let bytes,thumbnail:Data
    let width,height:Int
    static func extract(_ page:PDFPage)->[InlinePrint]{
        guard page.document?.allowsCopying==true,let reference=page.pageRef,
              let root=reference.dictionary else{return []}
        var result=[InlinePrint](),seen=Set<Data>()
        var remaining=512,allowance=32*1024*1024
        func walk(_ node:CGPDFDictionaryRef,_ depth:Int){
            guard depth<6,remaining>0,allowance>0 else{return}
            var resources:CGPDFDictionaryRef?,parent:CGPDFDictionaryRef?
            if !CGPDFDictionaryGetDictionary(node,"Resources",&resources),CGPDFDictionaryGetDictionary(node,"Parent",&parent),let parent{
                walk(parent,depth+1);return
            }
            var images:CGPDFDictionaryRef?
            guard let resources,CGPDFDictionaryGetDictionary(resources,"XObject",&images),let images else{return}
            CGPDFDictionaryApplyBlock(images,{_,obj,_ in
                guard remaining>0,result.count<50,allowance>0 else{return false}
                remaining-=1
                var pointer:CGPDFStreamRef?
                var type:UnsafePointer<CChar>?,filter:UnsafePointer<CChar>?
                guard CGPDFObjectGetValue(obj,.stream,&pointer),let stream=pointer,
                      let d=CGPDFStreamGetDictionary(stream),
                      CGPDFDictionaryGetName(d,"Subtype",&type),let type else{return true}
                if strcmp(type,"Form")==0 {walk(d,depth+1);return true}
                var w:CGPDFInteger=0,h:CGPDFInteger=0,bytes:CGPDFInteger=0
                guard strcmp(type,"Image")==0,
                      CGPDFDictionaryGetName(d,"Filter",&filter),let filter,strcmp(filter,"DCTDecode")==0,
                      CGPDFDictionaryGetInteger(d,"Width",&w),CGPDFDictionaryGetInteger(d,"Height",&h),
                      CGPDFDictionaryGetInteger(d,"Length",&bytes),
                      w>0,h>0,w<=12000,h<=12000,w*h<=48_000_000,
                      bytes>0,bytes<=min(24*1024*1024,allowance) else{return true}
                var format=CGPDFDataFormat.raw
                guard let encoded=CGPDFStreamCopyData(stream,&format),format == .jpegEncoded else{return true}
                let buffer=encoded as Data
                guard buffer.count<=allowance,buffer.starts(with:[0xff,0xd8,0xff]) else{return true}
                allowance-=buffer.count
                let hash=Data(SHA256.hash(data:buffer))
                guard seen.insert(hash).inserted,let thumb=try? CalixDisk.jpeg(buffer,limit:162) else{return true}
                result.append(InlinePrint(id:hash,bytes:buffer,thumbnail:thumb,width:w,height:h))
                return true
            },nil)
        }
        walk(root,0)
        return result
    }
}

struct InlinePictures:View {
    let page:Int
    let input:StudioSource
    let take:(StudioOutput)->Void
    @State private var photos=[InlinePrint]()
    @State private var state=""
    @State private var busy=false
    @State private var job:Task<Void,Never>?
    private func search(){
        let source=input.bytes,secret=input.password,number=page
        state="";busy=true
        job=Task{
            defer{busy=false}
            do{
                let list=try await Task.detached(priority:.userInitiated){
                    let doc=try source.document(secret)
                    guard doc.allowsCopying,let selected=doc.page(at:number) else{throw StudioIssue.restricted}
                    return InlinePrint.extract(selected)
                }.value
                guard !Task.isCancelled else{return}
                photos=list
                if list.isEmpty{state="추출 가능한 JPEG가 없습니다."}
            }catch{state="원본 사진을 읽지 못했습니다."}
        }
    }
    var body:some View{
        Section{
            if busy{ProgressView("사진 찾는 중")}
            else if photos.isEmpty{
                Button("원본 JPEG 찾기",systemImage:"photo.stack",action:search)
                if !state.isEmpty{Text(state).font(.footnote).foregroundStyle(.secondary)}
            }else{
                ForEach(Array(photos.enumerated()),id:\.element.id){i,image in
                    Button{
                        take(StudioOutput(image.bytes,"Calix-\(page+1)-\(i+1).jpg",.jpeg))
                    }label:{
                        HStack(spacing:14){
                            if let small=UIImage(data:image.thumbnail){
                                Image(uiImage:small).resizable().scaledToFit().frame(width:64,height:52)
                            }
                            VStack(alignment:.leading,spacing:4){
                                Text("\(image.width) × \(image.height)").font(.headline).monospacedDigit()
                                Text(ByteCountFormatter.string(fromByteCount:Int64(image.bytes.count),countStyle:.file)).font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName:"square.and.arrow.down")
                        }
                    }.accessibilityLabel("사진 \(i+1) 저장")
                }
            }
        }header:{Text("\(page+1)쪽 원본 사진")}
        .onDisappear{job?.cancel()}
    }
}
