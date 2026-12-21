import AVFoundation
import MediaPlayer
import SwiftUI
import Observation
import UniformTypeIdentifiers

struct StudyTrack:Codable,Hashable,Identifiable{
    var id:String
    var title:String
    var icon:String
    var source:String?
    var offset:Double=0
    static let waveNames=["alpha","beta","gamma","theta","delta"]
    static let titles=["알파 파동","베타 파동","감마 파동","세타 파동","델타 파동"]
    static let difference=[10.0,18,40,6,2]
    static let ambience=[
        StudyTrack(id:"rain",title:"창가의 빗소리",icon:"cloud.rain.fill"),
        StudyTrack(id:"fireplace",title:"벽난로의 장작 소리",icon:"flame.fill"),
        StudyTrack(id:"city",title:"멀리 들리는 도시",icon:"building.2"),
        StudyTrack(id:"inside-car",title:"차창 너머로",icon:"car.fill"),
        StudyTrack(id:"airplane",title:"비행기 객실",icon:"airplane"),
        StudyTrack(id:"white-noise",title:"백색소음",icon:"waveform")
    ]
    static var beats:[StudyTrack]{
        waveNames.enumerated().map{i,name in StudyTrack(id:name,title:titles[i],icon:"headphones")}
    }
    static func url(_ name:String)throws->URL{
        guard UUID(uuidString:String(name.prefix(36))) != nil,!name.contains("/"),!name.contains("\\"),
              !name.contains("..") else{throw CocoaError(.fileReadCorruptFile)}
        var dir=try FileManager.default.url(for:.applicationSupportDirectory,in:.userDomainMask,appropriateFor:nil,create:true).appendingPathComponent("SoundDesk",isDirectory:true)
        if !FileManager.default.fileExists(atPath:dir.path){
            try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
            var flags=URLResourceValues();flags.isExcludedFromBackup=true
            try dir.setResourceValues(flags)
        }
        return dir.appendingPathComponent(name)
    }
    static func load(_ external:URL)throws->StudyTrack{
        let access=external.startAccessingSecurityScopedResource()
        defer{if access{external.stopAccessingSecurityScopedResource()}}
        let info=try external.resourceValues(forKeys:[.isRegularFileKey,.isSymbolicLinkKey,.fileSizeKey])
        guard external.isFileURL,info.isRegularFile==true,info.isSymbolicLink != true,
              let size=info.fileSize,size>0,size<=160*1024*1024 else{throw CocoaError(.fileReadTooLarge)}
        let ext=external.pathExtension.lowercased()
        guard ["m4a","aac","mp3","wav","aiff","aif","caf","flac"].contains(ext) else{throw CocoaError(.fileReadCorruptFile)}
        let id=UUID().uuidString
        let name=id+"."+ext
        let target=try url(name)
        let label=external.deletingPathExtension().lastPathComponent
        let key=label.lowercased()=="car" ? "inside-car":label.lowercased().replacingOccurrences(of:" ",with:"-")
        let title=(ambience+beats).first{$0.id==key}?.title ?? label
        do{
            try FileManager.default.copyItem(at:external,to:target)
            try FileManager.default.setAttributes([.protectionKey:FileProtectionType.completeUntilFirstUserAuthentication],ofItemAtPath:target.path)
            let player=try AVAudioPlayer(contentsOf:target)
            let offset=key=="inside-car" && player.duration>7 ? 7.0:0
            guard player.duration.isFinite,player.duration>0 else{throw CocoaError(.fileReadCorruptFile)}
            return StudyTrack(id:id,title:String(title.prefix(90)),icon:"music.note",source:name,offset:offset)
        }catch{try? FileManager.default.removeItem(at:target);throw error}
    }
}

/// Generate original stereo loops locally. Imported tracks are never included in sync.
enum SoundBed{
    static func wav(_ key:String,seconds:Int=10)->Data{
        let rate=22050,length=rate*seconds
        var bytes=Data()
        bytes.reserveCapacity(length*4+44)
        func word(_ n:UInt16){bytes.append(UInt8(truncatingIfNeeded:n));bytes.append(UInt8(truncatingIfNeeded:n>>8))}
        func dword(_ n:Int){word(UInt16(truncatingIfNeeded:n));word(UInt16(truncatingIfNeeded:n>>16))}
        func tag(_ text:String){bytes.append(contentsOf:text.utf8)}
        tag("RIFF");dword(36+4*length);tag("WAVEfmt ");dword(16);word(1);word(2)
        dword(rate);dword(rate*4);word(4);word(16);tag("data");dword(length*4)
        let diff=StudyTrack.waveNames.firstIndex(of:key).map{StudyTrack.difference[$0]}
        let tau=2*Double.pi
        var random:UInt64=11246
        func next()->Double{random=random &* 6364136223846793005 &+ 1442695040888963407;return Double(random>>40)/8388608.0-1}
        var low=[0.0,0],slow=[0.0,0],mid=[0.0,0],drop=[0.0,0],pitch=[0.0,0]
        for n in 0..<length{
            let t=Double(n)/Double(rate)
            let wheel=tau*Double(n)/Double(length)
            let fire=key=="fireplace"
            let air=key=="airplane"
            let rain=key=="rain"
            for c in 0...1{
                let pan=Double(c)
                let sample:Double
                if let diff{
                    sample=sin(tau*(205+diff*pan)*t)*0.19
                }else{
                    let white=next()
                    low[c]+=0.045*(white-low[c]);slow[c]+=0.009*(low[c]-slow[c]);mid[c]+=0.43*(white-mid[c])
                    if rain || fire{
                        if next()>(fire ? 0.9996:0.9967){
                            drop[c]=(0.11+0.08*next())*(fire ? 1.8:1)
                            pitch[c]=rain ? 2200+next()*1310:600+next()*450
                        }
                        drop[c]*=rain ? 0.983:0.994
                        if rain{
                            let fall=drop[c]*sin(tau*pitch[c]*t)
                            sample=(0.21*mid[c]+0.27*low[c]+fall)*(0.94+0.06*sin(wheel*4+pan))
                        }else{sample=slow[c]*1.7+white*(0.031+drop[c])+mid[c]*0.08}
                    }else if key=="white-noise"{sample=white*0.165}
                    else{
                        let hum=air ? 92.0:key=="city" ? 61.0:74.0
                        let distance=0.55+0.28*sin(wheel+pan*0.8)+0.14*sin(wheel*4)
                        let pitch=hum*tau*t+sin(wheel*3+pan)*(air ? 0.25:1.3)
                        let drone=sin(pitch)*0.09+sin(2*pitch)*0.039
                        let base=slow[c]*1.15+low[c]*0.34+mid[c]*(air ? 0.09:0.035)
                        sample=base+drone*(air ? 0.7:distance)
                    }
                }
                let edge=diff==nil ? min(1.0,Double(min(n,length-1-n))/80.0):1
                word(UInt16(bitPattern:Int16(max(-1,min(1,sample))*edge*32760)))
            }
        }
        return bytes
    }
}

@MainActor @Observable final class StudyAudio:NSObject,AVAudioPlayerDelegate {
    static let shared=StudyAudio()
    private(set) var playing=false
    private(set) var track:StudyTrack?
    private(set) var busy=false
    private(set) var reason=""
    var level:Double=0.24 {didSet{player?.volume=Float(level)}}
    var repeatTrack=true{didSet{player?.numberOfLoops=repeatTrack && track?.offset==0 ? -1:0}}
    @ObservationIgnored private var player:AVAudioPlayer?
    @ObservationIgnored private var generation=UUID()
    @ObservationIgnored private var transport=false
    var duration:Double{max(0,(player?.duration ?? 0)-(track?.offset ?? 0))}
    var position:Double{min(duration,max(0,(player?.currentTime ?? 0)-(track?.offset ?? 0)))}
    private override init(){super.init()}
    private func register(){
        guard !transport else{return}
        transport=true
        let commands=MPRemoteCommandCenter.shared()
        commands.playCommand.addTarget{[weak self]_ in Task{@MainActor in self?.resume()};return .success}
        commands.pauseCommand.addTarget{[weak self]_ in Task{@MainActor in self?.pause()};return .success}
        commands.stopCommand.addTarget{[weak self]_ in Task{@MainActor in self?.stop()};return .success}
        let board=NotificationCenter.default
        board.addObserver(self,selector:#selector(route(_:)),name:AVAudioSession.routeChangeNotification,object:nil)
        board.addObserver(self,selector:#selector(interruption(_:)),name:AVAudioSession.interruptionNotification,object:nil)
    }
    @objc nonisolated private func route(_ note:Notification){
        if let reason=note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,reason==AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue{Task{@MainActor in self.pause()}}
    }
    @objc nonisolated private func interruption(_ note:Notification){
        if let type=note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,type==AVAudioSession.InterruptionType.began.rawValue {Task{@MainActor in self.pause()}}
    }
    private func nowPlaying(){
        let feed=MPNowPlayingInfoCenter.default()
        guard let track else{feed.nowPlayingInfo=nil;return}
        feed.nowPlayingInfo=[
            MPMediaItemPropertyTitle:track.source==nil ? track.title:"집중 음악",
            MPMediaItemPropertyArtist:"Calix Vesper",
            MPMediaItemPropertyPlaybackDuration:duration,
            MPNowPlayingInfoPropertyElapsedPlaybackTime:position,
            MPNowPlayingInfoPropertyPlaybackRate:playing ? 1.0:0.0
        ]
    }
    func play(_ choice:StudyTrack) {
        if track==choice && !busy && player != nil {if playing{pause()}else{resume()};return}
        let job=UUID()
        generation=job
        if let old=player{
            old.setVolume(0,fadeDuration:0.22)
            Task{try? await Task.sleep(for:.milliseconds(240));old.stop()}
        }
        busy=true;track=choice;player=nil;playing=false;reason=""
        Task {
            do{
                let next:AVAudioPlayer
                if let name=choice.source {
                    next=try AVAudioPlayer(contentsOf:StudyTrack.url(name))
                }else{
                    let bytes=await Task.detached(priority:.userInitiated){SoundBed.wav(choice.id)}.value
                    guard job==generation else{return}
                    next=try AVAudioPlayer(data:bytes)
                }
                guard job==generation else{return}
                next.numberOfLoops=repeatTrack && choice.offset==0 ? -1:0
                next.delegate=self;next.volume=0;next.currentTime=choice.offset
                player=next;busy=false;resume()
            }catch{if job==generation{fail()}}
        }
    }
    func resume(){
        guard let player,!busy else{return}
        do{
            let session=AVAudioSession.sharedInstance()
            try session.setCategory(.playback,mode:.default)
            try session.setActive(true)
            register()
            guard player.play() else{fail();return}
            player.setVolume(Float(level),fadeDuration:0.85)
            playing=true;nowPlaying()
        }catch{fail()}
    }
    private func fail(){stop();reason="음원을 재생하지 못했습니다."}
    func pause(){
        if busy{stop();return}
        player?.pause();playing=false;nowPlaying()
        try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
    }
    func stop(){
        let token=UUID()
        generation=token
        let old=player
        old?.setVolume(0,fadeDuration:0.35)
        busy=false;player=nil;track=nil;playing=false;nowPlaying()
        Task{
            try? await Task.sleep(for:.milliseconds(380));old?.stop()
            if token==generation{try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)}
        }
    }
    func go(_ time:Double){player?.currentTime=(track?.offset ?? 0)+max(0,min(duration-0.02,time));nowPlaying()}
    nonisolated func audioPlayerDidFinishPlaying(_ player:AVAudioPlayer,successfully flag:Bool){
        let id=ObjectIdentifier(player)
        Task{@MainActor in
            guard let current=self.player,ObjectIdentifier(current)==id else{return}
            if flag && repeatTrack{go(0);resume()}else{stop()}
        }
    }
}

#if DEBUG
enum SoundChecks{
    static func test()throws{
        for track in StudyTrack.beats+StudyTrack.ambience{
            let music=SoundBed.wav(track.id,seconds:1)
            let decoder=try AVAudioPlayer(data:music)
            guard decoder.numberOfChannels==2,abs(decoder.duration-1)<0.01 else{throw ExchangeIssue.key}
        }
    }
}
#endif
