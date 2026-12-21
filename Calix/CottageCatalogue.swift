import Foundation
import CryptoKit
import UIKit

extension DeskValue {
    var strings:[String] {array.map(\.string)}
    var integers:[Int] {array.compactMap{Int($0.string)}}
    var amounts:[String:Int] {object.compactMapValues{Int($0.string)}}
    static func names(_ list:[String])->Self {.list(list.map(Self.text))}
    static func quantities(_ row:[String:Int])->Self {.map(row.mapValues(Self.whole))}
    func decode<T:Decodable>(_ type:T.Type)->T? {
        guard let bytes=try? JSONEncoder().encode(self) else{return nil}
        return try? JSONDecoder().decode(type,from:bytes)
    }
}
extension Dictionary where Key==String, Value==DeskValue {
    func subtree(_ key:String)->DeskValue { self[key] ?? .null }
}

struct CottageItem:Decodable,Identifiable,Hashable {
    let id,name,slot,rarity,condition,target:String
    var level:Int { CottageCatalogue.rarities.firstIndex(of:rarity) ?? 0 }
    var gear:Bool {slot=="weapon" || slot=="trinket"}
}
struct SkyIsland:Decodable,Identifiable {
    let id,name,title,epithet:String
    let chapter,cell,points:Int
}
struct SkyChapter:Decodable {let name:String;let destinations:[SkyIsland]}
struct MineSite:Decodable,Identifiable {
    struct Mineral:Decodable,Identifiable {
        let id,name:String
        let chance,cap:Int
    }
    let id,name:String
    let band:Int
    let materials:[Mineral]
}
struct CottageCatalogue:Decodable {
    static let rarities=["common","rare","legendary","transcendent"]
    static let slots=["wall","desk","floor","rug","weapon","trinket"]
    static let slotName=["wall":"벽 장식","desk":"책상 위","floor":"바닥 가구","rug":"러그","weapon":"과일 무기","trinket":"과일 소품"]
    static let colors=["새싹","꽃봉오리","달열매","별사탕"]
    static let wallpapers=["original","berry-milk","cocoa-check","pear-blossom","blueberry-stars"]
    static let regionKeys=["orchard","city","commute","river","library","overlook"]
    static let pictures=["ground","frontier","cinder","lunar","abyss","eternal"]
    static let names=["토마토","바나나","망고","키위","파인애플","마라탕","과일 탕후루","소요산","월하백련","황금사과","별의 열매","암브로시아","엘릭서","이그드라실","천상의 이슬","퀸테센스","아스트룸","엠피레움","아이테르니타스","캘릭스","루멘 프리마","아스트롤라비움","성해수","오케아노스","엘리시움","크로노스","모나드","아페이론","압솔루툼","Calix Omnium"]
    static let growth=[0,24,70,150,276,450,620,730,1500,2450,3600,5000,6700,8800,11600,15000,18900,23200,27900,32800,34200,35700,37300,39000,40800,42700,44700,46900,49300,51900]
    static let directory=Bundle.main.resourceURL?.appendingPathComponent("Workshop",isDirectory:true)
    static let shared:CottageCatalogue? = {
        guard let url=directory?.appendingPathComponent("Catalogue.json"),
              let bytes=try? Data(contentsOf:url,options:.mappedIfSafe),
              var data=try? JSONDecoder().decode(Self.self,from:bytes),
              data.items.count>800, data.weights.count==4, data.kits.count>=3, data.sites.count>=36,
              data.weights.reduce(0,+)==1000, data.odds.count==3,data.upgrade.count==10,
              data.upgrade.allSatisfy({$0.count==4 && $0[2]>0}),
              data.ranks.count==5, data.chapters.count==5 else {return nil}
        for (i,item) in data.items.enumerated(){data.index[item.id]=i}
        for ch in data.chapters {for dest in ch.destinations {data.bySky[dest.id]=dest}}
        for site in data.sites {data.bySite[site.id]=site}
        return data
    }()
    let items:[CottageItem]
    let weights,ranks:[Int]
    let spaceLevel,rename,renovation,guarantee,interval,starCap,itemCap:Int
    let parts,components:[String:[String]]
    let finish,starters,bonus,palettes:[String]
    let limits:[String:[Int]]
    let slotsBuild,titles,finishNames,themeTitles:[String:String]
    let kits:[DeskRow]
    let regions,bonuses:[String:Int]
    let chapters:[SkyChapter]
    let themes:[[String]]
    let odds:[[String:Int]]
    let upgrade:[[Int]]
    let sites:[MineSite]
    let recipes:[String:[[String:Int]]]
    let bundles:[String:[[Int]]]
    var index=[String:Int]()
    var bySky=[String:SkyIsland]()
    var bySite=[String:MineSite]()
    enum CodingKeys:String,CodingKey {
        case items,weights,ranks,spaceLevel,rename,renovation,guarantee,interval,starCap,itemCap,parts,components,finish,starters,bonus,palettes,limits,slotsBuild,titles,finishNames,themeTitles,kits,regions,bonuses,chapters,themes,odds,upgrade,sites,recipes,bundles
    }
    func item(_ key:String)->CottageItem? {index[key].map{items[$0]}}
    func title(_ key:String)->String {
        item(key)?.name ?? finishNames[key] ?? titles[key] ?? themeTitles[key] ?? bySite[key]?.name ?? key
    }
    func material(_ key:String)->String {
        let site=String(key.prefix(while:{$0 != "/"}))
        return bySite[site]?.materials.first(where:{$0.id==key})?.name ?? key
    }
}

enum RoomIssue:String,LocalizedError {
    case expired="PC에서 소꿉집이 변경됐습니다. 다시 동기화하세요."
    case unavailable="과수원 자료를 열 수 없습니다."
    case item="보유 중인 아이템을 선택하세요."
    case amount="수량이 부족합니다."
    case region="아직 방문할 수 없는 지역입니다."
    case reached="오늘은 이미 완료했습니다."
    case bond="오늘 10분 이상 집중하면 받을 수 있습니다."
    case title="집 이름을 1~28자로 입력하세요."
    case sold="이름 변경권이 필요합니다."
    case save="저장하지 못했습니다. 여유 공간을 확인하세요."
    case full="작업이 많이 쌓였습니다. 먼저 동기화하세요."
    case completed="이미 완성한 세트입니다."
    var errorDescription:String? {rawValue}
}

struct RoomRoll {
    let token:String
    private var serial=0
    init(_ token:String){self.token=token}
    var next:String {
        SHA256.hash(data:Data((token+":next").utf8)).prefix(16).map{String(format:"%02x",$0)}.joined()
    }
    mutating func below(_ bound:Int)->Int {
        precondition(bound>0 && bound<=4294967296)
        let limit=4294967296/bound*bound
        while true {
            let hash=SHA256.hash(data:Data("\(token):\(serial)".utf8))
            serial+=1
            let value=hash.prefix(4).reduce(0){ $0*256+Int($1) }
            if value<limit{return value%bound}
        }
    }
}
struct RoomPrize:Identifiable {
    let id=UUID()
    var items=[String]()
    var finishes=[String]()
    var parts=[String]()
    var points=0
    var tickets=0
    var count=0
    var result=""
    var report:DeskRow {
        ["ids":.names(items),"bonus":.names(parts),"finishes":.names(finishes),"points":.whole(points),
         "tickets":.whole(tickets),"count":.whole(count)]
    }
}
struct FurnishedRoom:Codable {
    var pieces=[String:String]()
    var offsets=[String:[Int]]()
    var wallpaper="original"
    var lighting="day"
    var finish=[String:String]()
    var plan:DeskRow?
    init(){}
    init(room:DeskRow, finish:DeskRow, plan:DeskValue){
        for key in CottageCatalogue.slots.prefix(4) where !room.field(key).isEmpty {pieces[key]=room.field(key)}
        offsets=room.subtree("layout").object.mapValues(\.integers).filter{$0.value.count==2}
        if !room.field("wallpaper").isEmpty {wallpaper=room.field("wallpaper")}
        if !room.field("lighting").isEmpty {lighting=room.field("lighting")}
        self.finish=finish.mapValues(\.string)
        self.plan=plan.object.isEmpty ? nil:plan.object
    }
}
struct Cottage:Codable {
    var who="clone"
    var secondary:CottageProfile?
    var name=""
    var tickets=0
    var boxes=0
    var roll=deskID()
    var serial=0
    var owned=[String]()
    var room=FurnishedRoom()
    var gear=[String:String]()
    var presets=[String:FurnishedRoom]()
    var finishes=[String]()
    var components=[String]()
    var finishWait=0,componentWait=0
    var region="orchard"
    var sky=""
    var background=""
    var route=0
    var routeState:DeskRow=[:]
    var memories:DeskRow=[:]
    var stats:DeskRow=[:]
    var level=1
    var growth=0
    var affinity=0
    var bondDay=""
    var used=[String]()
    var studied=false
    var patterns=[String:Int]()
    var misses=[0,0,0]
    var fusionRev=0
    var starWait=0,itemWait=0
    var mine="orchard"
    var mineRev=0
    var minerals=[String:Int]()
    var levels=[String:Int]()
    var attempts=[String:Int]()
    var oldCosts:DeskRow=[:]
    var due=1800
    var points=0
    var totalCredited=0
    var hasPC=false
    var counted:Set<UUID>=[]
    var seenDeparture=false
    var siteMisses=[String:Int]()
    var personalStats:DeskRow=[:]
    var syncBlocked=false
    var regionID:String {sky.isEmpty ? region:sky}
    var companion:String {who=="gana" ? "가나":"클로네"}
    var label:String {name.isEmpty ? "소꿉집":name}
    init(){}
    init?(_ data:DeskRow){
        let server=data.subtree("workshop")
        let home=data.subtree("assistant_homes")
        guard server["version"] == .whole(1),server["turn"].string.count==32,!home.object.isEmpty else {return nil}
        hasPC=true
        roll=server["turn"].string
        who=server["who"].string=="gana" ? "gana":"clone"
        let tags=data.subtree("assistant_home_names")
        name=tags["names"][who].string;tickets=tags.object.number("tickets")
        let r=home["rooms"][who]
        let p=data.subtree("orchard_fusion")
        let inside=p["interior"],build=inside["building"]
        room=FurnishedRoom(room:r.object,finish:inside["rooms"][who].object,plan:build["rooms"][who])
        gear=home["fruit"].object.mapValues(\.string)
        finishes=inside["owned"].strings;components=build["owned"].strings
        finishWait=inside.object.number("misses");componentWait=build.object.number("count")
        boxes=home.object.number("boxes");owned=home["owned"].strings
        if !r["region"].string.isEmpty {region=r["region"].string}
        sky=r["space"].string;seenDeparture=r.object.yes("space_departed")
        route=home.object.number("route_verified")
        background=home["space_background"].string
        memories=server["memories"].object
        for (key,saved) in server["memories"]["presets"].object {
            var source=saved.object
            source.merge(saved["items"].object){_,new in new}
            presets[key]=FurnishedRoom(room:source,finish:inside["presets"][who][key].object,plan:build["presets"][who][key])
        }
        routeState=server["route"].object
        let rewards=data.subtree("rewards").object
        level=min(30,max(1,rewards.number("earnedTier")+1));growth=Int(Double(rewards.field("growth")) ?? 0)
        personalStats=rewards
        personalStats["score"] = .whole(Int(((Double(rewards.field("growth")) ?? 0)*100).rounded()))
        personalStats["mineSet"] = data.subtree("orchard_stars")["site"]
        stats=server["stats"].object
        let bond=server["bond"]
        affinity=bond.object.number("points");bondDay=bond["day"].string;used=bond["used"].strings
        personalStats["todaySeconds"]=bond["study_seconds"]
        studied=bond.object.yes("study_claimed")
        patterns=p["stock"].amounts
        if p["misses"].integers.count==3 {misses=p["misses"].integers}
        fusionRev=p.object.number("revision");starWait=p.object.number("star_misses");itemWait=p.object.number("item_misses")
        let stars=data.subtree("orchard_stars")
        mine=stars["site"].string.isEmpty ? regionID:stars["site"].string
        mineRev=stars.object.number("rev")
        minerals=server["balance"].amounts
        levels=stars["levels"].amounts
        oldCosts=server["prices"].object
        for (key,steps) in stars["failures"].object {
            let current=steps[String((levels[key] ?? 0)+1)]
            attempts[key]=Int(current.string) ?? current.object.number("count")
        }
        due=max(1,min(1800,server.object.number("minutes")))
        points=rewards.number("balance")
    }
    func canVisit(_ id:String, in c:CottageCatalogue)->Bool {
        if let requirement=c.regions[id] {return level>=requirement}
        if let destination=c.bySky[id] {return level>=c.spaceLevel && growth>=destination.points}
        if id.hasPrefix("end-"),let stage=Int(id.dropFirst(4)) {return stage>0 && stage<=route}
        return false
    }
    func equipped(_ part:String)->String? {room.pieces[part] ?? gear[part]}
    var displayScore:Int{
        let score=personalStats["score"]==nil ? growth*100:personalStats.number("score")
        return max(0,score+Int(((Double(personalStats.field("tierCredit")) ?? 0)*100).rounded()))
    }
    func bonus(_ c:CottageCatalogue)->Double {
        let current=roomBonus(room,c)
        if let other=secondary {return max(current,roomBonus(other.room,c))}
        return current
    }
    func roomBonus(_ layout:FurnishedRoom,_ c:CottageCatalogue)->Double {
        let entries=layout.pieces.values.compactMap{c.item($0)}
        let value=entries.reduce(0){$0+($1.level+1)*2}
        var grouped=[String:Int]()
        for item in entries where ["craft","space","region"].contains(item.condition) {
            let group=c.bySky[item.target].map{String($0.chapter)} ?? item.target
            grouped[item.condition+group,default:0]+=1
        }
        let matching=grouped.values.max() ?? 0
        let slots=Dictionary(grouping:owned.compactMap{c.item($0)},by:{$0.slot})
        let variety=entries.filter{(slots[$0.slot]?.count ?? 0)>=5}.count*2
        let base=value+(entries.count==4 ? 6:0)+(matching==4 ? 8:matching>1 ? 4:0)+variety
        var star=0
        for (slot,amount) in c.bonuses {star+=amount*(levels[layout.pieces[slot] ?? gear[slot] ?? ""] ?? 0)}
        return Double(min(40,base))+Double(star)/10
    }
}
