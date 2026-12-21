import SwiftUI

struct ClockStamp {
    let h:Int, m:Int, s:Int
    var label:String{String(format:"%02d:%02d",h,m)}
    var long:String{String(format:"%02d:%02d:%02d",h,m,s)}
    var half:String{String(format:"%d:%02d",h%12==0 ? 12:h%12,m)}
    var digits:[Int]{[h/10,h%10,m/10,m%10]}
    init(_ date:Date){
        let c=StudyZone.calendar.dateComponents([.hour,.minute,.second],from:date)
        h=c.hour ?? 0;m=c.minute ?? 0;s=c.second ?? 0
    }
}

private struct ClockDial:View{
    let stamp:ClockStamp
    let face:String
    let tone:Color
    private let marks=[3,6,9,12]
    private var fine:Bool{face=="fine"}
    private func wheel(_ i:Int)->Double{Double(i)*Double.pi/6}
    private func hand(_ rotation:Double,_ length:CGFloat,_ width:CGFloat,_ color:Color)->some View{
        Capsule().fill(color).frame(width:width,height:length)
            .offset(y:-length/2+2).rotationEffect(.degrees(rotation))
    }
    var body:some View{
        ZStack{
            Circle().fill(.black.opacity(0.07))
            Circle().stroke(tone.opacity(0.5),lineWidth:fine ? 0.6:1.5)
            if face=="rings"{
                ForEach(0..<3,id:\.self){i in
                    let parts=[Double(stamp.h)/24,Double(stamp.m)/60,Double(stamp.s)/60]
                    Circle().trim(from:0,to:parts[i])
                        .stroke([Color.pink,.mint,.cyan][i],style:StrokeStyle(lineWidth:6,lineCap:.round))
                        .padding(CGFloat(i*10)+3).rotationEffect(.degrees(-90))
                }
            }else{
                ForEach(0..<60,id:\.self){i in
                    let major=i%5==0
                    if major || face != "index"{
                        Capsule().fill(tone.opacity(major ? 0.88:0.35)).frame(width:major ? (fine ? 1:2.3):0.7,height:major ? 7:3)
                            .offset(y:major ? -57:-59).rotationEffect(.degrees(Double(i)*6))
                    }
                }
                if face=="numerals" || face=="classic" || face=="terminal"{
                    ForEach(1...12,id:\.self){i in
                        if face != "terminal" || marks.contains(i){
                            Text("\(i)").font(.system(size:face=="terminal" ? 15:12,weight:.semibold,design:face=="classic" ? .serif:.rounded))
                                .foregroundStyle(tone).offset(x:45*sin(wheel(i)),y:-45*cos(wheel(i)))
                        }
                    }
                }
                hand(Double(stamp.h%12)*30+Double(stamp.m)*0.5,34,fine ? 2:5,tone)
                hand(Double(stamp.m)*6+Double(stamp.s)*0.1,49,fine ? 1:3,tone)
                hand(Double(stamp.s)*6,55,1,.red)
                Circle().fill(Color.red).frame(width:7,height:7)
            }
        }.frame(width:128,height:128)
    }
}
private struct TubeNumber:View {
    let n:Int
    let face:String
    static let raster=["111101101101111","010110010010111","111001111100111","111001111001111","101101111001001","111100111001111","111100111101111","111001001001001","111101111101111","111101111001111"]
    static let segments=["abcdef","bc","abdeg","abcdg","bcfg","acdfg","acdefg","abc","abcdefg","abcdfg"]
    var body:some View {
        if face=="matrix" {
            Canvas{ctx,size in
                let mask=Array(Self.raster[n])
                for i in 0..<15{
                    let box=CGRect(x:Double(i%3)*14+1,y:Double(i/3)*14+1,width:10.5,height:10.5)
                    ctx.fill(Path(ellipseIn:box),with:.color(Color.orange.opacity(mask[i]=="1" ? 1:0.12)))
                }
            }.frame(width:40,height:68).shadow(color:.orange.opacity(0.38),radius:6)
        }else if ["lcd","led"].contains(face){
            Canvas{ctx,size in
                let color=face=="lcd" ? Color(red:0.09,green:0.18,blue:0.11):.mint
                let mask=Self.segments[n]
                let keys=Array("abcdefg")
                let ends:[(Int,Int,Int,Int)]=[(7,3,37,3),(41,8,41,32),(41,40,41,64),(7,69,37,69),(3,40,3,64),(3,8,3,32),(7,36,37,36)]
                for (i,part) in ends.enumerated(){
                    var stroke=Path()
                    stroke.move(to:CGPoint(x:part.0,y:part.1))
                    stroke.addLine(to:CGPoint(x:part.2,y:part.3))
                    ctx.stroke(stroke,with:.color(color.opacity(mask.contains(keys[i]) ? 1:0.085)),style:StrokeStyle(lineWidth:5,lineCap:.round))
                }
            }.frame(width:44,height:72)
        }else{
            let tube=face=="nixie"
            ZStack{
                RoundedRectangle(cornerRadius:tube ? 23:8)
                    .fill(LinearGradient(colors:[.white.opacity(0.2),.white.opacity(0.06),.white.opacity(0.19)],startPoint:.topLeading,endPoint:.bottomTrailing))
                if tube{
                    Text("8").foregroundStyle(.orange.opacity(0.21))
                    RoundedRectangle(cornerRadius:21).stroke(.orange.opacity(0.46),lineWidth:1.4)
                    Capsule().fill(Color.orange.opacity(0.7)).frame(width:23,height:2).offset(y:37)
                }
                Text("\(n)").foregroundStyle(tube ? Color.orange:Color.white)
                    .contentTransition(.numericText(countsDown:false))
                    .shadow(color:tube ? .orange:.clear,radius:6)
                if !tube{Rectangle().fill(.black.opacity(0.65)).frame(height:2)}
            }.frame(width:57,height:88)
            .font(.system(size:tube ? 58:62,weight:tube ? .thin:.semibold,design:tube ? .serif:.rounded))
        }
    }
}
struct DialFace:View{
    let date:Date
    let face:String
    let tier:Int
    private var stamp:ClockStamp{ClockStamp(date)}
    private var digits:some View{
        HStack(spacing:7){
            ForEach(0..<4,id:\.self){i in
                if i==2{
                    Text(":").font(.system(size:37,weight:.bold,design:.rounded))
                        .foregroundStyle(face=="lcd" ? Color.black:face=="matrix" || face=="nixie" ? Color.orange:.white)
                }
                TubeNumber(n:stamp.digits[i],face:face)
            }
        }.padding(.vertical,11).padding(.horizontal,17)
        .background(face=="lcd" ? Color(red:0.64,green:0.70,blue:0.57):Color.black.opacity(0.51),in:RoundedRectangle(cornerRadius:15))
    }
    private var standard:some View{
        let isSerif=face=="serif" || face=="orbit"
        let twelve=face=="twelve"
        let showSS=face=="plain" || face=="mono"
        let label=twelve ? stamp.half:showSS ? stamp.long:stamp.label
        return HStack(alignment:.lastTextBaseline,spacing:9) {
            Text(label).font(.system(size:showSS ? 60:79,weight:face=="minimal" ? .thin:.semibold,design:isSerif ? .serif:face=="mono" ? .monospaced:.rounded))
                .monospacedDigit().tracking(isSerif ? -0.5:-2.0)
            if twelve{Text(stamp.h<12 ? "AM":"PM").font(.title2.weight(.medium))}
        }.foregroundStyle(.white).shadow(color:.black.opacity(0.2),radius:7,y:4).lineLimit(1)
    }
    private func tape(_ rotate:Bool)->some View{
        ZStack{
            Circle().fill(.gray.opacity(0.48))
            ForEach(0..<6,id:\.self){i in Capsule().frame(width:4,height:9).offset(y:-14).rotationEffect(.degrees(60*Double(i)))}
            Circle().fill(.black).frame(width:11,height:11)
        }.frame(width:40,height:40).rotationEffect(.degrees(Double(stamp.s)*(rotate ? -6:6)))
    }
    @ViewBuilder private var content:some View {
        switch face{
        case "dial","numerals","fine","index","duo","terminal","rings","classic":
            HStack(spacing:20){
                ClockDial(stamp:stamp,face:face,tone:face=="classic" ? .brown:.white)
                if ["duo","terminal","rings","classic"].contains(face){
                    VStack(alignment:.leading,spacing:4){
                        if face=="terminal" {Text("PUS    KST").font(.system(size:18,design:.monospaced)).tracking(2)}
                        Text(stamp.label).font(.system(size:52,weight:.semibold,design:face=="classic" ? .serif:.rounded)).monospacedDigit()
                        if face=="rings"{Text("\(stamp.s) SECONDS").font(.caption.monospaced()).tracking(1.5)}
                    }.foregroundStyle(face=="classic" ? Color.brown:.white)
                }
            }.padding(.horizontal,face=="classic" ? 14:0)
                .background(face=="classic" ? Color(red:1,green:0.95,blue:0.82):.clear,in:RoundedRectangle(cornerRadius:16))
        case "studio":
            HStack(spacing:15){
                Text(String(format:"%02d",stamp.h)).fontWeight(.black)
                Text(String(format:"%02d",stamp.m)).fontWeight(.ultraLight)
                Text(String(format:"%02d",stamp.s)).font(.title).padding(10).background(.black.opacity(0.25),in:.circle)
            }.font(.system(size:78)).monospacedDigit().foregroundStyle(.white)
        case "nixie","matrix","led","lcd","flip":digits
        case "tape":
            VStack(spacing:8){
                Text("C A L I X        C 9 0").font(.caption.weight(.heavy).monospaced())
                HStack(spacing:17){tape(false);Text(stamp.label).monospacedDigit().font(.system(size:43,weight:.black));tape(true)}
                    .padding(10).background(.black.opacity(0.8),in:Capsule())
                Rectangle().fill(Color.orange).frame(width:234,height:4)
            }.foregroundStyle(.white).padding(11).background(.white.opacity(0.17),in:RoundedRectangle(cornerRadius:14))
        case "orchard":
            HStack(spacing:12){
                Image("Pet\(tier)").interpolation(.none).resizable().scaledToFit().frame(width:101,height:101)
                VStack(alignment:.leading,spacing:-2){
                    standard
                    Text("Lv. \(tier+1)   "+CottageCatalogue.names[tier]).font(.system(size:17,weight:.semibold)).foregroundStyle(.white)
                }
            }
        default:standard
        }
    }
    var body:some View{
        GeometryReader{geo in
            content.fixedSize().frame(width:342,height:138).scaleEffect(min(geo.size.width/342,geo.size.height/138))
                .position(x:geo.size.width/2,y:geo.size.height/2)
        }.accessibilityElement(children:.ignore).accessibilityLabel(stamp.long)
    }
}
