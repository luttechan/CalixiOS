import Foundation
import SwiftUI

struct DeckChoice:Codable,Equatable {
    var name="Default"
    var model="Basic"
    var front="Front"
    var back="Back"
}

enum AnkiHandoff{
    static func make(_ endpoint:String,_ pairs:[(String,String)])->URL?{
        let allowed=CharacterSet(charactersIn:"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        func encode(_ value:String)->String{value.addingPercentEncoding(withAllowedCharacters:allowed) ?? ""}
        let query=pairs.map{encode($0.0)+"="+encode($0.1)}.joined(separator:"&")
        guard query.utf8.count<24*1024,["search","addnote","sync"].contains(endpoint) else{return nil}
        return URL(string:"anki://x-callback-url/"+endpoint+(query.isEmpty ? "":"?"+query))
    }
    static func due(_ name:String)->URL?{
        let safe=name.replacingOccurrences(of:"\\",with:"\\\\").replacingOccurrences(of:"\"",with:"\\\"")
        return make("search",[("query","\"deck:"+safe+"\" is:due")])
    }
    static func note(_ card:ReaderCard,_ book:String,_ target:DeckChoice)->URL?{
        let fields=card.tsv(title:book).components(separatedBy:"\t")
        let labels=[target.front,target.back,target.name,target.model].map(\.trimmed)
        guard labels.allSatisfy({!$0.isEmpty && $0.count<=320}),target.front.trimmed != target.back.trimmed,
              fields.count==2 else{return nil}
        return make("addnote",[("type",labels[3]),("deck",labels[2]),("tags","Calix"),
               ("fld"+labels[0],"<div>"+fields[0]+"</div>"),("fld"+labels[1],"<div>"+fields[1]+"</div>")])
    }
}

struct AnkiNote:View{
    let library:CalixLibrary
    let card:ReaderCard
    let title:String
    @State private var target=DeckChoice()
    @State private var issue=""
    @Environment(\.openURL) private var visit
    @Environment(\.dismiss) private var dismiss
    var body:some View{
        let output=AnkiHandoff.note(card,title,target)
        List{
            Section("보낼 내용"){
                Text(card.term).font(.title3.bold())
                Text(card.definition)
                if !card.example.isEmpty{Text(card.example).foregroundStyle(.secondary)}
                Text(title+"  \(card.page+1)쪽").font(.caption)
            }
            Section("AnkiMobile"){
                HStack{
                    TextField("덱",text:$target.name)
                    let decks=library.desk.records.subtree("ankiReview")["decks"].array
                    if !decks.isEmpty{
                        Menu("선택"){
                            ForEach(Array(decks.prefix(100)),id:\.self){deck in
                                Button(deck["name"].string){target.name=deck["name"].string}
                            }
                        }
                    }
                }
                TextField("노트 유형",text:$target.model)
                LabeledContent("앞면"){TextField("필드명",text:$target.front).multilineTextAlignment(.trailing)}
                LabeledContent("뒷면"){TextField("필드명",text:$target.back).multilineTextAlignment(.trailing)}
            }.autocorrectionDisabled().textInputAutocapitalization(.never)
            Section{
                Button("AnkiMobile에 추가"){
                    if let output,library.revise({$0.ankiTarget=target}){
                        visit(output){ok in
                            if ok{dismiss()}else{issue="AnkiMobile을 열 수 없습니다. 단어장에서 TSV로 저장할 수 있습니다."}
                        }
                    }
                }.disabled(output==nil)
                if !issue.isEmpty{Text(issue).foregroundStyle(.orange)}
                if output==nil {Text("덱, 노트 유형, 필드명과 카드 길이를 확인하세요.").font(.footnote)}
            }
        }.studySurface().navigationTitle("카드 내보내기").navigationBarTitleDisplayMode(.inline)
        .task{target=library.desk.ankiTarget ?? DeckChoice()}
    }
}

struct RecallDeck:View{
    let library:CalixLibrary
    @State private var query=""
    @State private var message=""
    @Environment(\.openURL) private var open
    private var view:DeskRow{library.desk.records.subtree("ankiReview").object}
    private var held:DeskRow{library.desk.records.subtree("anki_chest_days")[deskDate(.now)].object}
    private var entries:[DeskRow]{view.subtree("decks").array.map(\.object).filter{query.isEmpty || $0.field("name").localizedCaseInsensitiveContains(query)}}
    private var past:[CalixFocusRecord] {
        Array(library.data.focusHistory.filter{$0.activity?.hasPrefix("Anki")==true}.sorted{$0.started>$1.started}.prefix(15))
    }
    private func visit(_ url:URL?){
        guard let url else{return}
        message=""
        open(url){success in if !success{message="AnkiMobile을 열 수 없습니다."}}
    }
    private func stats(_ item:DeskRow,_ key:String,_ title:String,_ color:Color)->some View{
        VStack(alignment:.leading,spacing:7){
            Text(title).font(.caption.bold()).foregroundStyle(.secondary)
            Text(item.number(key).formatted()).monospacedDigit().lineLimit(1).minimumScaleFactor(0.52)
                .font(.system(.title,design:.rounded,weight:.semibold)).foregroundStyle(color)
        }.frame(maxWidth:.infinity,alignment:.leading).accessibilityElement(children:.combine)
    }
    @ViewBuilder private func counts(_ item:DeskRow)->some View{
        HStack{
            stats(item,"new","새 카드",.blue)
            stats(item,"learning","학습 중",.orange)
            stats(item,"review","복습",.mint)
        }.padding(.vertical,7)
        if !item.subtree("forecast").object.isEmpty{
            let forecast=item.subtree("forecast").object
            LabeledContent("기한 경과",value:"\(forecast.number("overdue"))장")
            LabeledContent("오늘까지",value:"\(forecast.number("pending"))장")
            LabeledContent("내일 추가",value:"+\(forecast.number("tomorrow"))장")
            LabeledContent("오늘 넘기면 내일",value:"\(forecast.number("ifSkipped"))장")
                .font(.subheadline.weight(.semibold)).foregroundStyle(.blue)
        }
    }
    private func deck(_ item:DeskRow)->some View{
        let title=item.field("name")
        let amount=held.number(item.field("id"))
        let total=item.number("new")+item.number("learning")+item.number("review")
        return DisclosureGroup{
            counts(item)
            if amount>0{Label("오늘 상자 \(amount)개 지급",systemImage:"shippingbox.fill").foregroundStyle(.mint)}
            Button("AnkiMobile 복습 대상 보기"){visit(AnkiHandoff.due(title))}
            if library.data.focus==nil{
                Button("이 덱으로 집중 시작"){
                    library.startFocus(seconds:nil,task:FocusLabel(title:"Anki / "+String(title.prefix(150)),review:true))
                }.disabled(library.desk.sitting != nil)
            }
        }label:{
            HStack{
                Image(systemName:"rectangle.stack.fill").foregroundStyle(.blue)
                Text(title).lineLimit(3)
                Spacer()
                Text(total.formatted()).foregroundStyle(.secondary).monospacedDigit()
            }
        }
    }
    private var stamp:String{
        let text=view.field("stamp")
        return text.isEmpty ? "":String(text.prefix(16)).replacingOccurrences(of:"T",with:" ")+" KST"
    }
    var body:some View{
        List{
            Section{
                Button{visit(URL(string:"anki://"))}label:{Label("AnkiMobile 열기",systemImage:"arrow.up.forward.app")}
                Button{visit(AnkiHandoff.make("sync",[]))}label:{Label("AnkiMobile 동기화",systemImage:"arrow.triangle.2.circlepath")}
                if !message.isEmpty{Text(message).foregroundStyle(.orange)}
            }
            if let focus=library.data.focus,focus.task?.title.hasPrefix("Anki / ")==true{
                Section{SessionDisplay(library:library,focus:focus,large:false).padding(.vertical,8)}
            }
            if !stamp.isEmpty{
                Section{
                    counts(view)
                }header:{Text("Aurora  "+stamp)}footer:{Text("상위 덱 수에 하위 덱이 포함됩니다.")}
                Section("덱"){
                    ForEach(entries,id:\.self){entry in deck(entry)}
                    if entries.isEmpty{Text("해당 덱 없음").foregroundStyle(.secondary)}
                }
            }else{
                Section{
                    switch view.field("issue"){
                    case "size":Text("덱 목록이 전송 한도를 넘었습니다.")
                    case "offline":Text("Aurora에서 AnkiConnect에 연결할 수 없었습니다.")
                    default:Text("Aurora에서 ‘Anki 덱 이름과 복습 수 포함’을 켜고 동기화하세요.")
                    }
                }
            }
            if !held.isEmpty{
                Section("오늘 받은 상자"){
                    LabeledContent("완료한 덱",value:"\(held.count)개")
                    LabeledContent("덱 완료 보상",value:"\(held.values.compactMap{Int($0.string)}.reduce(0,+))개")
                }
            }
            if !past.isEmpty{
                Section("최근 학습"){
                    ForEach(past){entry in
                        VStack(alignment:.leading,spacing:6){
                            Text(entry.activity ?? "Anki").font(.subheadline.bold())
                            Text(deskDate(entry.started)+"   "+CalixFocus.label(entry.seconds)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                    }
                }
            }
        }.studySurface().navigationTitle("Anki").searchable(text:$query,prompt:"덱 검색")
    }
}
#if DEBUG
enum RecallChecks{
    static func test()throws{
        let item=ReaderCard(term:"A & B + <",definition:"관계",page:7,example:"두 줄\nA\tB")
        let target=DeckChoice(name:"연습::A + #",model:"기본",front:"질문",back:"정답")
        guard let url=AnkiHandoff.note(item,"문헌",target),
              let values=URLComponents(url:url,resolvingAgainstBaseURL:false)?.queryItems,
              values.first(where:{$0.name=="fld질문"})?.value=="<div>A &amp; B + &lt;</div>",
              values.first(where:{$0.name=="deck"})?.value==target.name,
              !url.absoluteString.contains("+"),
              AnkiHandoff.due(target.name)?.scheme=="anki" else{throw ExchangeIssue.setup}
    }
}
#endif
