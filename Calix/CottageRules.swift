import Foundation

extension Cottage {
    func groups(_ c:CottageCatalogue)->[[CottageItem]] {
        let taken=Set(owned)
        var local=[[CottageItem]](repeating:[],count:4)
        var chapter=local, ordinary=local
        let destination=c.bySky[sky]
        for item in c.items where !taken.contains(item.id) {
            switch item.condition {
            case "craft":continue
            case "space":
                if let destination,let origin=c.bySky[item.target],origin.chapter==destination.chapter,origin.cell<=destination.cell {
                    chapter[item.level].append(item)
                    if origin.id==destination.id {local[item.level].append(item)}
                }
            case "region":if item.target==region {ordinary[item.level].append(item)}
            default:if stats.number(item.condition)>=(Int(item.target) ?? Int.max) {ordinary[item.level].append(item)}
            }
        }
        return (0..<4).map {i in !local[i].isEmpty ? local[i]:(!chapter[i].isEmpty ? chapter[i]:ordinary[i])}
    }
    func weights(_ c:CottageCatalogue,_ groups:[[CottageItem]])->[Int] {
        if !groups[3].isEmpty && starWait>=c.starCap-1 {return [0,0,0,1000]}
        var result=c.weights.indices.map{groups[$0].isEmpty ? 0:c.weights[$0]}
        let sum=result.reduce(0,+)
        if result[0]>0 {result[0]+=1000-sum}
        else if sum>0 && itemWait>=c.itemCap-1 {
            let values=result.map{$0*1000}
            let order=values.indices.sorted{(values[$0]%sum)>(values[$1]%sum)}
            result=values.map{$0/sum}
            for index in order.prefix(1000-result.reduce(0,+)){result[index]+=1}
        }
        return result
    }
    mutating func unseal(_ n:Int,_ c:CottageCatalogue,_ random:inout RoomRoll)throws->RoomPrize {
        guard (1...10000).contains(n),boxes>=n else {throw RoomIssue.amount}
        var prize=RoomPrize()
        prize.count=n
        boxes-=n
        var pool=groups(c)
        var copied=n
        for _ in 0..<n {
            if pool.allSatisfy(\.isEmpty){break}
            var number=random.below(1000)
            var winner:CottageItem?
            for (tier,tickets) in weights(c,pool).enumerated(){
                if number<tickets {
                    winner=pool[tier][random.below(pool[tier].count)]
                    break
                }
                number-=tickets
            }
            if !pool[3].isEmpty {starWait=winner?.level==3 ? 0:starWait+1}
            guard let item=winner else {itemWait+=1;continue}
            itemWait=0
            owned.append(item.id)
            prize.items.append(item.id)
            if item.level<3 {patterns[item.id,default:0]+=1;copied-=1}
            pool=groups(c)
        }
        prize.points=n-prize.items.count
        points+=prize.points
        var paint=c.finish.filter{!finishes.contains($0)}
        for _ in 0..<n where !paint.isEmpty {
            if finishWait+1>=c.guarantee || random.below(100)<c.renovation {
                let piece=paint.remove(at:random.below(paint.count))
                prize.finishes.append(piece);finishes.append(piece);finishWait=0
            } else {finishWait+=1}
        }
        var extras=c.bonus.filter{!components.contains($0)}
        let won=min(extras.count,(componentWait+n)/c.interval)
        componentWait=(componentWait+n)%c.interval
        for _ in 0..<won {
            let piece=extras.remove(at:random.below(extras.count))
            components.append(piece);prize.parts.append(piece)
        }
        if extras.isEmpty {componentWait=0}
        let valid=owned.filter{(c.item($0)?.level ?? 3)<3}
        if copied>0 && !valid.isEmpty {
            let start=random.below(valid.count)
            for offset in 0..<copied {patterns[valid[(start+offset)%valid.count],default:0]+=1}
        }
        for _ in 0..<n {if random.below(100)<c.rename {prize.tickets+=1}}
        prize.tickets=min(prize.tickets,max(0,2147483647-tickets))
        tickets+=prize.tickets
        fusionRev+=1
        return prize
    }
    func chances(_ tier:Int,_ c:CottageCatalogue)->[String:Int] {
        guard c.odds.indices.contains(tier) && misses.indices.contains(tier) else{return [:]}
        var rule=c.odds[tier]
        if misses[tier]+1 >= (rule["cap"] ?? 1) {
            rule["success"]=100;rule["stay"]=0;rule["breakage"]=0;rule["downgrade"]=0
        }
        return rule
    }
    mutating func fuse(_ ids:[String],theme:String,c:CottageCatalogue,random:inout RoomRoll)throws->RoomPrize {
        guard ids.count==3,let first=c.item(ids[0]),first.level<3,ids.allSatisfy({c.item($0)?.level==first.level}), c.themes[first.level].contains(theme) else {throw RoomIssue.item}
        for (key,keys) in Dictionary(grouping:ids,by:{$0}) where (patterns[key] ?? 0)<keys.count {throw RoomIssue.amount}
        let rank=first.level
        let targets=c.items.filter{$0.condition=="craft" && $0.target==theme}
        var choices=targets.filter{!owned.contains($0.id)}
        guard !choices.isEmpty || rank<2 else {throw RoomIssue.completed}
        if choices.isEmpty {choices=targets}
        let rule=chances(rank,c)
        let roll=random.below(100)
        var prize=RoomPrize()
        if roll<(rule["success"] ?? 0){prize.result="success"}
        else if roll<(rule["success"] ?? 0)+(rule["stay"] ?? 0){prize.result="stay"}
        else if roll<100-(rule["breakage"] ?? 0){prize.result="downgrade"}
        else {prize.result="break"}
        for id in ids.prefix(prize.result=="stay" ? 1:3) {
            if (patterns[id] ?? 0)<=1 {patterns[id]=nil}else{patterns[id,default:0]-=1}
        }
        if prize.result=="downgrade" {
            choices=owned.compactMap{c.item($0)}.filter{$0.level==rank-1}
            if choices.isEmpty {choices=c.items.filter{$0.level==rank-1 && ($0.condition=="start" || ($0.condition=="region" && $0.target=="orchard"))}}
        }
        if prize.result=="success" || prize.result=="downgrade" {
            let exact=choices.filter{$0.slot==first.slot}
            if !exact.isEmpty {choices=exact}
            guard !choices.isEmpty else{throw RoomIssue.item}
            let reward=choices[random.below(choices.count)]
            if !owned.contains(reward.id){owned.append(reward.id)}
            if reward.level<3 {patterns[reward.id,default:0]+=1}
            prize.items=[reward.id]
        }
        misses[rank]=prize.result=="success" ? 0:misses[rank]+1
        fusionRev+=1
        return prize
    }

    func quote(_ key:String,sub:String="",c:CottageCatalogue)->(cost:[String:Int],chance:Int,left:Int) {
        let star=levels[key] ?? 0
        guard (0..<10).contains(star),let item=c.item(key),let bills=c.recipes[key],bills.indices.contains(star) else {return ([:],0,0)}
        let legacy=oldCosts[key]?.object
        let rule=c.upgrade[star]
        let failures=attempts[key] ?? 0
        let left=legacy?.number("until") ?? max(1,rule[3]-failures)
        let chance=legacy?.number("chance") ?? (left==1 ? 100:min(100,rule[0]+rule[1]*(failures/rule[2])))
        if sub.isEmpty {return (legacy?.subtree("costs").amounts ?? bills[star],chance,left)}
        guard let band=c.bySite[sub]?.band,band<star,let prices=c.bundles["\(star+1)/\(item.rarity)"], prices.indices.contains(band) else{return ([:],0,0)}
        var cost=[String:Int]()
        for (n,amount) in prices[band].enumerated(){cost["\(sub)/\(n)"]=amount}
        return (cost,chance,left)
    }
    mutating func upgrade(_ key:String,sub:String,c:CottageCatalogue,random:inout RoomRoll)throws->DeskRow {
        let request=quote(key,sub:sub,c:c)
        guard owned.contains(key),!request.cost.isEmpty,let primary=request.cost.keys.first(where:{$0.hasSuffix("/0")}),
              request.cost.allSatisfy({(minerals[$0.key] ?? 0)>=$0.value}) else {throw RoomIssue.amount}
        let ok=request.chance==100 || random.below(100)<request.chance
        let spent=ok ? request.cost:[primary:1]
        for (material,count) in spent {minerals[material,default:0]-=count}
        if ok {levels[key,default:0]+=1;attempts[key]=nil}
        else {attempts[key,default:0]+=1}
        oldCosts[key]=nil
        mineRev+=1
        return ["win":.flag(ok),"spent":.quantities(spent)]
    }
}
