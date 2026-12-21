#if DEBUG
import CryptoKit
import UIKit

enum CottageChecks {
    enum Fail: String, Error {case catalogue,assets,draw,fusion,economy,stars,restore,regions,materials,queued}
    static func test()throws {
        guard let c=CottageCatalogue.shared,c.items.count==828,c.index.count==828,
              c.bySite.count==44,c.bySky.count==30,c.starters.count+c.bonus.count==120,
              c.finish.count==48,c.finishNames.count==48,c.recipes.count==828 else {throw Fail.catalogue}
        guard (0..<32).allSatisfy({CottagePictures.cocoa($0)?.height==313}),CottagePictures.cocoa(32)==nil else{throw Fail.assets}
        guard let base=CottageCatalogue.directory,
              (0..<9).allSatisfy({FileManager.default.fileExists(atPath:base.appendingPathComponent("tiles-\($0).png").path)}),
              FileManager.default.fileExists(atPath:base.appendingPathComponent("Scene/room.js").path) else{throw Fail.assets}
        var demo=Cottage()
        demo.roll=String(repeating:"0123456789abcdef",count:2)
        demo.boxes=70
        demo.stats=["fruit":.whole(1),"days":.whole(1),"bond":.whole(1)]
        let today="2026-12-21"
        for op in ["open","open_ten","open_ten","open_all"] {
            _=try demo.command(RoomChange(op),c:c,day:today)
        }
        guard demo.boxes==0,demo.tickets==0,demo.owned.count==70,demo.finishes.count==16,demo.components.count==23 else {throw Fail.draw}
        let ids=["atelier-apple-blossom-runner","atelier-fox-picnic-musicbox","atelier-apple-blossom-rug"]
        let (_,prize)=try demo.command(RoomChange("fuse",.map(["theme":.text("bakery"),"ids":.names(ids)])),c:c,day:today)
        let content=(demo.owned+demo.finishes+c.starters+demo.components+demo.patterns.keys.sorted()).joined(separator:",")
        let digest=SHA256.hash(data:Data(content.utf8)).map{String(format:"%02x",$0)}.joined()
        guard prize?.items==["craft-bakery-rug"],demo.roll=="2d8918f96a1e9660bc79e8b18d36b02b",
              digest=="74db4c1aeffe03c8e8de73b6aa6c3202b28096368c7f2c33d5f61775c1c014d6" else{throw Fail.fusion}
        guard let key=demo.owned.first else {throw Fail.draw}
        _=try demo.command(RoomChange("equip",key),c:c,day:today)
        _=try demo.command(RoomChange("save_preset","1"),c:c,day:today)
        _=try demo.command(RoomChange("lighting","night"),c:c,day:today)
        _=try demo.command(RoomChange("apply_preset","1"),c:c,day:today)
        guard demo.room.lighting=="day",!demo.canVisit("rima-caeli",in:c) else{throw Fail.restore}
        guard (try? demo.command(RoomChange("equip","not-owned"),c:c,day:today))==nil,
              (try? demo.command(RoomChange("open"),c:c,day:today))==nil else{throw Fail.economy}
        for piece in c.items {
            for n in 0..<10 {
                demo.levels[piece.id]=n
                let quote=demo.quote(piece.id,c:c)
                if quote.cost.isEmpty || quote.cost.keys.contains(where:{c.material($0)==$0}) || !(1...100).contains(quote.chance) {throw Fail.stars}
            }
        }
        var ledger=Cottage()
        let id=UUID()
        let entries=[CalixFocusRecord(id:id,started:.now,seconds:3650)]
        ledger.awardFocus(entries,c);let materials=ledger.minerals
        ledger.awardFocus(entries,c)
        guard ledger.minerals==materials,ledger.boxes==2,ledger.points==7,ledger.level==1 else{throw Fail.materials}
        guard ledger.displayScore==4600 else{throw Fail.economy}
        try ledger.localCare("water",1,c:c)
        guard ledger.level==1 else{throw Fail.economy}
        try ledger.localCare("feed",1,c:c)
        guard ledger.level==2,ledger.displayScore==5200 else{throw Fail.economy}
        let rewards=Cottage.practice(["2026-12-14":1800,"2026-12-15":1800,"2026-12-16":1800,"2026-12-17":1800,"2026-12-20":3600,"2026-12-21":600],through:"2026-12-21")
        guard rewards.earned==228,rewards.today==8,rewards.days==0 else{throw Fail.economy}
        var live=StudyDeskData()
        let rows:DeskRow=["workshop":.map(["version":.whole(1),"turn":.text(demo.roll)]),"assistant_homes":.map(["boxes":.whole(2)])]
        live.receiveCottage(rows)
        guard var local=live.connectedRoom else{throw Fail.queued}
        let row=try local.command(RoomChange("name","단풍"),c:c,day:today).0
        live.save("room",row)
        live.receiveCottage(rows)
        guard live.connectedRoom?.name=="단풍",live.connectedRoom?.roll==local.roll else{throw Fail.queued}
        var staged=rows
        staged["rewards"] = .map(["balance":.whole(4),"pets_left":.whole(3),"growth":.whole(0)])
        var linked=StudyDeskData()
        linked.save("room",row)
        linked.save("care",["id":.text("sample-feed"),"action":.text("feed"),"count":.whole(3),"sequence":.whole(2),"who":.text("clone")])
        linked.receiveCottage(staged)
        guard linked.connectedRoom?.points==1,linked.connectedRoom?.serial==2,linked.connectedRoom?.roll==local.roll,
              linked.connectedRoom?.name=="단풍" else{throw Fail.queued}
        linked.receiveCottage(staged)
        guard linked.connectedRoom?.points==1,linked.connectedRoom?.serial==2 else{throw Fail.queued}
        linked.save("care",["id":.text("overdraw"),"action":.text("feed"),"count":.whole(3),"sequence":.whole(3)])
        linked.receiveCottage(staged)
        guard linked.connectedRoom?.points==1,linked.conflicts["care/overdraw"] != nil else{throw Fail.queued}
        try AssistantPass.validate()
        var both=demo
        both.name="클로네";both.affinity=34;both.room.lighting="night"
        let shared=both.owned
        both.select("gana")
        guard both.name.isEmpty,both.room.lighting=="day",both.affinity==0,both.owned==shared else{throw Fail.restore}
        both.name="초코";both.room.lighting="dusk";both.affinity=2
        both.select("clone")
        guard both.name=="클로네",both.room.lighting=="night",both.affinity==34 else{throw Fail.restore}
        both.select("gana")
        guard both.name=="초코",both.room.lighting=="dusk",both.affinity==2 else{throw Fail.restore}
        let sample:DeskRow=["version":.whole(1),"turn":.text(demo.roll),"who":.text("clone"),
                            "secondary":.map(["who":.text("gana"),"bond":.map(["points":.whole(23)])])]
        var paired=StudyDeskData()
        paired.companionID="gana"
        paired.receiveCottage(["workshop":.map(sample),"assistant_homes":.map(["boxes":.whole(5)])])
        guard paired.connectedRoom?.who=="gana",paired.connectedRoom?.affinity==23,paired.connectedRoom?.boxes==5 else{throw Fail.queued}
        var device = StudyDeskData()
        device.receiveCottage(["workshop":.map(sample),"assistant_homes":.map(["boxes":.whole(5)])])
        guard device.connectedRoom?.who=="clone",device.iPhoneCompanion=="clone" else {throw Fail.restore}
        device.chooseOnThisPhone("gana")
        device.chooseOnThisPhone("other")
        guard var phone=device.localRoom,!phone.hasPC,phone.who=="gana" else{ throw Fail.restore }
        _ = try phone.command(RoomChange("name","코코아"),c:c,day:today)
        _ = try phone.command(RoomChange("bond",.map(["action":.text("gift"),"gift":.text("chocolate")])),c:c,day:today)
        device.localRoom=phone
        device.chooseOnThisPhone("clone")
        guard device.localRoom?.name.isEmpty==true,device.localRoom?.affinity==0 else{throw Fail.restore}
        let stored = try JSONEncoder().encode(device)
        var relaunch = try JSONDecoder().decode(StudyDeskData.self,from:stored)
        relaunch.chooseOnThisPhone("gana")
        relaunch.receiveCottage(["workshop":.map(sample),"assistant_homes":.map(["boxes":.whole(5)])])
        guard relaunch.localRoom?.name=="코코아",relaunch.localRoom?.affinity==3,
              relaunch.localRoom?.hasPC==false,relaunch.deviceOrchardActive==true,
              relaunch.connectedRoom?.who=="clone",relaunch.connectedRoom?.secondary?.affinity==23,
              relaunch.connectedRoom?.boxes==5,relaunch.companionID==nil,
              relaunch.edits.isEmpty,relaunch.conflicts.isEmpty else{throw Fail.queued}
        var home=display(c)
        let boost=home.bonus(c)
        home.select("gana")
        guard boost>0,home.bonus(c)==boost else{throw Fail.economy}
        var gate=Cottage()
        gate.level=30
        let incomplete:DeskValue = .map(["key":.text("care"),"value":.whole(39),"target":.whole(40)])
        gate.routeState=["legs":.list([.map(["goals":.list([incomplete]),"required":.whole(1),"ready":.flag(true)])])]
        guard !gate.eligible(0) else{throw Fail.restore}
    }
    static func display(_ c:CottageCatalogue)->Cottage{
        var game=Cottage()
        game.personalStats=["pets_left":.whole(2)]
        game.name="별사탕 다락방";game.level=14;game.growth=11250;game.points=42;game.boxes=23
        game.stats=["fruit":.whole(14),"days":.whole(17),"bond":.whole(3)]
        game.owned=Array(c.items.prefix(29).map(\.id))
        game.patterns=Dictionary(uniqueKeysWithValues:game.owned.map{($0,2)})
        game.affinity=83;game.finishes=c.finish
        game.components=c.bonus
        game.room.plan=c.kits.first
        game.room.pieces=["desk":"ribbon-lamp","floor":"cocoa-stove","rug":"peach-rug"]
        game.levels=["ribbon-lamp":3]
        game.minerals=["orchard/0":8,"orchard/1":4,"orchard/2":2]
        game.region="river";game.updateTray(c)
        return game
    }
}
#endif
