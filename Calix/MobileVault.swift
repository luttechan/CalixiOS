import Foundation
import Security

struct MobileAccess:Codable {
    let account:String
    let refresh:String
    let pairing:String
}

// No account password, device backups or synchronizable Keychain entries.
enum MobileVault {
    private static func query(_ name:String)->[String:Any]{
        [kSecClass as String:kSecClassGenericPassword,
         kSecAttrService as String:(Bundle.main.bundleIdentifier ?? "Calix")+".mobile-exchange.v1",
         kSecAttrAccount as String:name,
         kSecAttrSynchronizable as String:false]
    }
    static func exists(_ name:String="default")->Bool{
        SecItemCopyMatching(query(name) as CFDictionary,nil)==errSecSuccess
    }
    static func read(_ name:String="default")throws->MobileAccess {
        var q=query(name)
        q[kSecMatchLimit as String]=kSecMatchLimitOne
        q[kSecReturnData as String]=true
        var result:CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary,&result)==errSecSuccess,let data=result as? Data,
              let value=try? JSONDecoder().decode(MobileAccess.self,from:data) else{throw ExchangeIssue.device}
        return value
    }
    static func store(_ access:MobileAccess,_ name:String="default")throws{
        guard UUID(uuidString:access.account) != nil,!access.refresh.isEmpty,access.refresh.utf8.count<=2048,
              (try? MobileExchange.key(access.pairing)) != nil else{throw ExchangeIssue.device}
        let q=query(name)
        let attributes:[String:Any]=[kSecValueData as String:try JSONEncoder().encode(access),
                                     kSecAttrAccessible as String:kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let code=SecItemUpdate(q as CFDictionary,attributes as CFDictionary)
        if code==errSecItemNotFound{
            let request=q.merging(attributes){_,new in new}
            guard SecItemAdd(request as CFDictionary,nil)==errSecSuccess else{throw ExchangeIssue.device}
        }else if code != errSecSuccess {throw ExchangeIssue.device}
    }
    @discardableResult static func clear(_ name:String="default")->Bool{
        let status=SecItemDelete(query(name) as CFDictionary)
        return status==errSecSuccess || status==errSecItemNotFound
    }
}
extension StudyDeskData{
    var shareable:[String:DeskEdit]{
        let common:Set<String> = ["goal","book","quote","block","memo","rest","room","care","style","research","enrollment","examPlan","exam"]
        let optional:Set<String> = ["day","habit","medicine"]
        return edits.filter{common.contains($0.value.kind) || (health && optional.contains($0.value.kind))}
    }
    mutating func readyToSend(_ batch:[String:DeskEdit],receipt:String?,at version:Int,owner uid:String)->Bool{
        guard uid==owner,version==revision else{return false}
        guard batch.allSatisfy({edits[$0.key]==$0.value}) else{return false}
        sent=batch
        pendingAck=receipt
        return true
    }
    mutating func acknowledge(_ receipt:String?,refused:Set<String>,newVersions:[String:String]){
        if let expected=pendingAck,receipt != expected{
            // Another device may have updated the mailbox. Our own edits still need to be sent.
            sent.removeAll()
            pendingAck=nil
            return
        }
        for (key,edit) in sent{
            if refused.contains("planner/"+key){
                conflicts[key]=edits[key] ?? edit
                edits.removeValue(forKey:key)
            }else if edits[key]==edit{
                edits.removeValue(forKey:key)
            }else if edits[key] != nil{
                edits[key]?.base=newVersions[key]
            }
        }
        sent.removeAll()
        pendingAck=nil
    }
}
#if DEBUG
enum MailChecks{
    static func test()throws{
        let id="calix-test"
        MobileVault.clear(id)
        defer{MobileVault.clear(id)}
        let uid=UUID().uuidString.lowercased()
        let test=MobileAccess(account:uid,refresh:"first",pairing:"AAECAwQFBgcICQoLDA0ODxAREhMUFRYXGBkaGxwdHh8")
        try MobileVault.store(test,id)
        try MobileVault.store(MobileAccess(account:uid,refresh:"second",pairing:test.pairing),id)
        guard MobileVault.exists(id),try MobileVault.read(id).refresh=="second",MobileVault.clear(id),!MobileVault.exists(id) else{throw ExchangeIssue.device}
        var desk=StudyDeskData()
        desk.owner=uid;desk.revision=7
        desk.save("memo",["id":.text("a"),"text":.text("first")])
        desk.save("day",["id":.text("b")])
        desk.save("unknown",["id":.text("x")])
        let outbound=desk.shareable
        guard outbound.count==1,!desk.readyToSend(outbound,receipt:"A",at:8,owner:uid),
              !desk.readyToSend(outbound,receipt:"A",at:7,owner:"x"),
              desk.readyToSend(outbound,receipt:"A",at:7,owner:uid) else{throw ExchangeIssue.mismatch}
        desk.acknowledge("other",refused:[],newVersions:[:])
        guard desk.shareable==outbound,desk.readyToSend(outbound,receipt:"A",at:7,owner:uid) else{throw ExchangeIssue.mismatch}
        desk.save("memo",["id":.text("a"),"text":.text("second")])
        desk.acknowledge("A",refused:[],newVersions:["memo/a":"v2"])
        guard desk.edits["memo/a"]?.base=="v2",desk.shareable["memo/a"]?.value?.field("text")=="second" else{throw ExchangeIssue.mismatch}
        desk.health=true
        let final=desk.shareable
        guard final.count==2,desk.readyToSend(final,receipt:"last",at:7,owner:uid) else{throw ExchangeIssue.mismatch}
        desk.acknowledge("last",refused:["planner/day/b"],newVersions:[:])
        guard desk.conflicts["day/b"] != nil,desk.edits["unknown/x"] != nil,desk.shareable.isEmpty else{throw ExchangeIssue.mismatch}
    }
}
#endif
