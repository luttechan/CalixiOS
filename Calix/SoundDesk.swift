import SwiftUI
import UniformTypeIdentifiers

struct SoundShortcut:View{
    let library:CalixLibrary
    private let audio=StudyAudio.shared
    var body:some View{
        HStack(spacing:12){
            NavigationLink{
                SoundDesk(library:library)
            }label:{
                HStack(spacing:12){
                    Image(systemName:audio.track?.icon ?? "waveform")
                        .font(.title3.weight(.medium)).foregroundStyle(.mint)
                        .frame(width:42,height:42).background(.mint.opacity(0.12),in:Circle())
                    VStack(alignment:.leading,spacing:3){
                        Text(audio.track?.title ?? "집중 음악").lineLimit(1).font(.headline)
                        Text(audio.track==nil ? "환경음과 파동" : audio.busy ? "준비 중" : audio.playing ? "재생 중":"일시정지")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if audio.track==nil{Image(systemName:"chevron.right").foregroundStyle(.secondary)}
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
            if let track=audio.track{
                Button{audio.play(track)}label:{
                    Image(systemName:audio.playing ? "pause.fill":"play.fill").frame(width:44,height:44)
                }.disabled(audio.busy).accessibilityLabel(audio.playing ? "일시정지":"재생")
                Button{audio.stop()}label:{Image(systemName:"stop.fill").frame(width:44,height:44)}.accessibilityLabel("정지")
            }
        }.padding(14).vesperSurface()
    }
}

struct SoundDesk:View{
    let library:CalixLibrary
    @Environment(\.vesperTheme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduce
    @State private var audio=StudyAudio.shared
    @State private var drag:Double?
    @State private var upload=false
    @State private var importing=false
    @State private var message=""
    @State private var remove:StudyTrack?
    @State private var group=0
    private var saved:[StudyTrack]{library.desk.soundFiles ?? []}
    private var list:[StudyTrack]{group==0 ? StudyTrack.ambience:group==1 ? StudyTrack.beats:saved}
    private var selected:StudyTrack{audio.track ?? list.first ?? StudyTrack.ambience[0]}
    private var pulse:some View{
        TimelineView(.animation(minimumInterval:1.0/18.0,paused:reduce || !audio.playing)){ctx in
            let t=reduce || !audio.playing ? 0:ctx.date.timeIntervalSinceReferenceDate
            HStack(alignment:.center,spacing:3){
                ForEach(0..<36,id:\.self){i in
                    let x=Double(i)
                    let envelope=sin(0.15+2.84*x/35)
                    let scale=0.62+0.20*cos(x*1.35+t*3.1)+0.19*sin(t*4.5+x*0.5)
                    Capsule().fill(Color.mint.opacity(0.35+0.65*envelope))
                        .frame(maxWidth:5).frame(height:CGFloat(4+60*envelope*scale))
                }
            }.frame(height:70)
        }.accessibilityHidden(true)
    }
    @ViewBuilder private var display:some View{
        VStack(spacing:14){
            HStack{
                Label(audio.busy ? "준비 중":audio.playing ? "재생 중":audio.track==nil ? "집중 음악":"일시정지",systemImage:selected.icon)
                    .font(.caption.bold()).foregroundStyle(.mint)
                Spacer()
                Button{audio.repeatTrack.toggle()}label:{
                    Image(systemName:audio.repeatTrack ? "repeat.circle.fill":"repeat.circle")
                        .font(.title2).frame(width:44,height:44)
                        .foregroundStyle(audio.repeatTrack ? Color.mint:Color.secondary)
                }.accessibilityLabel("한 곡 반복").accessibilityValue(audio.repeatTrack ? "켬":"끔")
            }
            pulse
            Text(selected.title).font(.title2.bold()).multilineTextAlignment(.center).lineLimit(2)
            if audio.duration>0{
                TimelineView(.periodic(from:.now,by:0.5)){_ in
                    let duration=max(0.01,audio.duration)
                    let time=min(duration,drag ?? audio.position)
                    VStack(spacing:1){
                        Slider(value:Binding(get:{time},set:{drag=$0}),in:0...duration){active in
                            if !active,let value=drag{audio.go(value);drag=nil}
                        }.accessibilityLabel("재생 위치")
                        HStack{
                            Text(CalixFocus.label(Int(time)));Spacer();Text(CalixFocus.label(Int(duration)))
                        }.font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }
            HStack(spacing:30){
                Button{audio.go(0)}label:{Image(systemName:"backward.end.fill").font(.title3).frame(width:44,height:44)}
                    .disabled(audio.track==nil || audio.busy).accessibilityLabel("처음부터")
                Button{audio.play(selected)}label:{
                    Group{
                        if audio.busy{ProgressView().tint(.black)}
                        else{Image(systemName:audio.playing ? "pause.fill":"play.fill").font(.title2)}
                    }.frame(width:60,height:60).foregroundStyle(.black).background(.mint,in:Circle())
                }.accessibilityLabel(audio.playing ? "일시정지":"재생").disabled(audio.busy)
                Button{audio.stop()}label:{Image(systemName:"stop.fill").font(.title3).frame(width:44,height:44)}
                    .disabled(audio.track==nil).accessibilityLabel("정지")
            }.foregroundStyle(.white)
            HStack{
                Image(systemName:"speaker.fill")
                Slider(value:$audio.level,in:0...1).accessibilityLabel("집중 음악 음량")
                Image(systemName:"speaker.wave.3.fill")
            }.font(.caption).foregroundStyle(.white.opacity(0.75))
        }.padding(.horizontal,20).padding(.bottom,16).padding(.top,8)
            .tint(.mint).foregroundStyle(.white)
            .background(LinearGradient(colors:[Color(red:0.05,green:0.22,blue:0.22),Color(red:0.08,green:0.10,blue:0.17)],startPoint:.topLeading,endPoint:.bottomTrailing),in:RoundedRectangle(cornerRadius:26))
            .overlay(RoundedRectangle(cornerRadius:26).stroke(.white.opacity(0.12)))
    }
    private func load(_ url:URL){
        guard !importing else{return}
        importing=true
        Task{
            defer{importing=false}
            do{
                let track=try await Task.detached(priority:.userInitiated){try StudyTrack.load(url)}.value
                if !library.revise({desk in
                    var items=desk.soundFiles ?? []
                    items.append(track);desk.soundFiles=items
                }){
                    track.removeCopy()
                    message="음원을 보관하지 못했습니다."
                }
            }catch{message="재생 가능한 오디오 파일을 선택하세요. 최대 160MB입니다."}
        }
    }
    private func row(_ item:StudyTrack)->some View{
        let active=audio.track==item
        return HStack(spacing:4){
            Button{audio.play(item)}label:{
                HStack(spacing:12){
                    Image(systemName:item.icon).font(.title3).frame(width:36)
                        .foregroundStyle(active ? Color.mint:theme.accent)
                    VStack(alignment:.leading,spacing:4){
                        Text(item.title).font(.body.weight(.medium)).lineLimit(2)
                        if let index=StudyTrack.waveNames.firstIndex(of:item.id){
                            Text("\(Int(StudyTrack.difference[index])) Hz").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    Image(systemName:active && audio.playing ? "pause.fill":"play.fill")
                        .font(.subheadline).foregroundStyle(active ? Color.mint:Color.secondary)
                        .frame(width:36,height:44)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(active && audio.busy)
            if item.source != nil{
                Menu{
                    Button("목록에서 삭제",systemImage:"trash",role:.destructive){remove=item}
                }label:{Image(systemName:"ellipsis").frame(width:44,height:44)}.accessibilityLabel("음원 관리")
            }
        }.padding(.vertical,5).padding(.horizontal,10).background(active ? Color.mint.opacity(0.08):.clear)
    }
    var body:some View{
        VesperPage{
            display
            if !audio.reason.isEmpty{Text(audio.reason).font(.callout).foregroundStyle(.orange)}
            Picker("음원 종류",selection:$group){
                Text("환경음").tag(0);Text("바이노럴").tag(1);Text("내 음악").tag(2)
            }.pickerStyle(.segmented)
            if group==1{Label("스테레오 이어폰 권장",systemImage:"headphones").font(.caption).foregroundStyle(.secondary)}
            if group==2{
                Button{upload=true}label:{
                    if importing{ProgressView()}
                    else{Label("파일 가져오기",systemImage:"plus").frame(maxWidth:.infinity,minHeight:36)}
                }.buttonStyle(.bordered).disabled(importing)
            }
            if !list.isEmpty{
                VStack(spacing:0){
                    ForEach(list){track in
                        if list.first != track{Divider().padding(.leading,58)}
                        row(track)
                    }
                }.vesperSurface()
            }
        }.navigationTitle("집중 음악")
        .onChange(of:audio.track){_,_ in drag=nil}
        .onAppear{
            if let track=audio.track{group=track.source != nil ? 2:StudyTrack.waveNames.contains(track.id) ? 1:0}
        }
        .fileImporter(isPresented:$upload,allowedContentTypes:[.audio]){result in
            switch result{
            case let .success(url):load(url)
            case let .failure(error):if (error as NSError).code != NSUserCancelledError{message="파일을 열지 못했습니다."}
            }
        }
        .alert("집중 음악",isPresented:Binding(get:{!message.isEmpty},set:{if !$0{message=""}})){
            Button("확인"){message=""}
        }message:{Text(message)}
        .confirmationDialog("이 기기에서 음원을 삭제할까요?",isPresented:Binding(get:{remove != nil},set:{if !$0{remove=nil}}),titleVisibility:.visible,presenting:remove){track in
            Button("삭제",role:.destructive){
                if library.revise({$0.soundFiles?.removeAll{$0.id==track.id}}){
                    if audio.track==track{audio.stop()}
                    track.removeCopy()
                }
            }
            Button("취소",role:.cancel){}
        }message:{item in Text(item.title)}
    }
}

extension StudyTrack{
    func removeCopy(){
        guard let source,source.hasPrefix(id+"."),let file=try? Self.url(source) else{return}
        try? FileManager.default.removeItem(at:file)
    }
}
