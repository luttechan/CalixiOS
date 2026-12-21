import SwiftUI

struct KeepsakeDesk:View {
    @Bindable var store:CottageStore
    let presets:Bool
    @State private var expanded=""
    @State private var destination=""
    @State private var chosen=""
    @State private var change=""
    private var data:DeskRow{store.state.memories}
    private var pages:[String]{data.subtree("tray").array.map{$0["id"].string}.filter{!$0.isEmpty}}
    private let legends:[String:(String,String)]=[
        "pencil":("몽당연필","연필은 손가락 두 마디만 한데, 꼭대기의 지우개는 아직 새것이다."),
        "cup":("짝꿍 머그잔","다 마셔야 보이는 작은 별이 컵 안쪽 바닥에 그려져 있다."),
        "umbrella":("빨간 테두리 우산","손잡이 한쪽이 반들반들하다. 늘 그쪽을 내게 내줬다."),
        "jar":("유리병 속의 봄","남은 딸기로 담근 잼. 뚜껑에 토마토 발자국이 찍혔다."),
        "ticket":("소요산행 표","가방을 비우다 찾은 표. 뒷면엔 막차 시간이 적혀 있다."),
        "tape":("B면의 노래","끝까지 들으면 의자 끄는 소리와 작은 웃음소리가 난다."),
        "lamp":("책상 등불","이삿날 둘이서 한쪽씩 잡고 옮기다 갓을 찌그러뜨렸다."),
        "parcel":("두 번 묶은 리본","포장을 풀고 나니 안에 똑같은 매듭이 하나 더 있었다."),
        "blossom":("사과꽃 책갈피","노트를 덮을 때 꽃잎 하나가 살짝 접혔다."),
        "fish":("금붕어 문진","책장을 넘길 때마다 유리 속 꼬리가 한 번씩 흔들린다."),
        "watch":("주머니 시계","태엽을 감아 두면 꼭 수업이 끝날 무렵에 멎는다."),
        "letter":("보내지 못한 편지","봉투만 세 번 갈았다. 결국 주소는 비워 뒀다."),
        "camera":("낡은 필름 카메라","타이머를 맞추고 뛰어오면 늘 한 사람이 눈을 감고 있다."),
        "telescope":("접이식 망원경","렌즈에 속눈썹이 붙었다. 첫 출항 날부터 줄곧 그 자리에 있다."),
        "radio":("휴대용 수신기","주파수 눈금 위에 연필로 그은 선이 세 개 있다."),
        "journal":("붉은 끈의 노트","맨 뒷장 안쪽에 조그만 주머니를 꿰매 두었다."),
        "seed":("첫 나무의 씨앗","한때는 이 안에 과수원이 통째로 들어 있었다."),
        "chalice":("만물의 성배","잔을 기울이면 수면 위로 돌아오는 길이 비친다."),
        "stamp":("별빛 소인","보낸 날보다 받은 날이 하루 이르다."),
        "negative":("서른여섯 번째 컷","필름 끝에 반쯤 걸린 사진. 가장자리에 빛이 샜다."),
        "frame":("두 번째 봄","이번엔 셔터가 닫히기 전에 모두 웃었다.")
    ]
    private let symbols=["pencil":"pencil","cup":"mug.fill","umbrella":"umbrella.fill","jar":"takeoutbag.and.cup.and.straw","ticket":"ticket","tape":"music.note","lamp":"lamp.desk.fill","parcel":"gift.fill","blossom":"bookmark.fill","fish":"fish","watch":"clock.fill","letter":"envelope.fill","camera":"camera","telescope":"binoculars","radio":"radio","journal":"book.closed","seed":"leaf","chalice":"trophy","stamp":"envelope","negative":"film","frame":"photo"]
    private func story(_ id:String)->[String] {
        let gana=store.state.who=="gana"
        switch id {
        case "cup":return gana ? [
      "문제 하나를 한참 붙들고 있었다. 가나가 초콜릿 포장지를 벗기는 소리만 들렸다.",
      "작은 접시가 공책 옆으로 슬그머니 다가왔다. 초콜릿 한 조각이 놓여 있었다.",
      "가나는 남은 초콜릿을 도로 쌌다. 첫 조각을 내게 준 거였다.",
    ] : [
      "클로네가 가위바위보를 하자더니, 이기자마자 딸기 컵을 가져갔다.",
      "내 앞에는 사과가 그려진 컵이 남았다.",
      "다 마시고 보니 컵 바닥에 작은 별이 있었다. 클로네는 내가 그걸 볼 때까지 턱을 괴고 기다렸다.",
    ]
        case "umbrella":return gana ? [
      "버스가 지나갔다. 정류장엔 가나와 나만 남았다.",
      "가나가 우산을 폈다. 나는 가방부터 품에 안았다.",
      "집에 도착해서야 가나의 한쪽 어깨가 흠뻑 젖은 걸 봤다.",
    ] : [
      "우산은 하나였다. 클로네는 내가 가방부터 챙기는 게 불만인 눈치였다.",
      "자꾸 우산이 내 쪽으로 기울었다. 클로네는 팔이 아픈지 벌써 두 번이나 손을 바꿨다.",
      "정류장에 도착하니 클로네의 한쪽 어깨가 다 젖어 있었다. 돌아올 땐 내가 우산을 들었다.",
    ]
        case "blossom":return gana ? [
      "가나는 떨어진 사과꽃 중에 꽃잎 하나가 접힌 걸 골랐다.",
      "노트에 끼우고 그 옆에 연필로 꽃 모양을 따라 그렸다.",
      "접힌 부분을 펴 주려다 말았다. 그래야 나중에도 이 꽃을 알아볼 테니까.",
    ] : [
      "클로네가 두꺼운 책을 전부 가져오랬다. 사과꽃 한 송이에 전공 책 세 권을 얹었다.",
      "일주일 뒤, 노트 속 꽃을 본 클로네가 입술을 삐죽였다. 꽃잎 하나가 접혀 있었다.",
      "나는 그 모양 그대로 노트에 따라 그렸다. 다른 꽃이랑 헷갈리지 않게.",
    ]
        case "stamp":return [
      "우편함 바닥에 낡은 엽서 한 장이 붙어 있었다.",
      "앞면에는 돌아오는 길에 들른 세 곳이 나란히 그려져 있었다.",
      "우표를 붙일 자리엔 필름 보관 번호가 찍혀 있었다. 아래쪽에는 필름을 찾을 역을 고르는 칸이 있었다.",
    ]
        case "negative":return [
      "엽서가 돌아왔다. 이번엔 필름 한 통과 함께.",
      "현상액 속에서 사진이 한 장씩 떠올랐다. 책상 위의 컵, 비에 젖은 정류장, 노트에 눌러 둔 사과꽃.",
      "마지막 사진엔 덩그러니 빈 울타리만 찍혔다. 가만히 보니 위로 초록색 꼭지가 살짝 삐져나와 있었다.",
    ]
        case "frame":return gana ? [
      "가나가 낡은 사진을 들고 나무 아래에 섰다. 한참 자리를 맞춰 보더니 나를 불렀다.",
      "이번에는 내가 카메라를 들었다. 토마토가 울타리에 올라서다 기우뚱했다.",
      "가나가 웃음을 터뜨린 순간, 셔터를 눌렀다.",
      "사진 뒷면에 오늘 날짜를 썼다. 가나는 그 옆에 꽃잎 한 장이 접힌 사과꽃을 그렸다.",
    ] : [
      "클로네는 사진 속 빈자리에 서서 내게 카메라를 건넸다.",
      "토마토가 울타리 위로 올라왔다. 꼭지까지 다 담으려고 한 발 물러섰다가 돌부리에 걸렸다.",
      "클로네가 웃음을 터뜨렸다. 그 순간에 셔터를 눌렀다.",
      "사진 뒷면에 오늘 날짜를 썼다. 클로네는 그 옆에 꽃잎 한 장이 접힌 사과꽃을 그렸다.",
    ]
        default:return []
        }
    }
    var body:some View {
        ScrollView {
            LazyVStack(alignment:.leading,spacing:14) {
                if presets {
                    ForEach(["1","2","3"],id:\.self){key in snapshot(key)}
                } else {
                    if let spring=data["spring"]?.object,!spring.isEmpty {epilogue(spring)}
                    if pages.isEmpty {ContentUnavailableView("아직 빈 서랍입니다",systemImage:"tray")}
                    ForEach(pages,id:\.self){id in card(id)}
                    ForEach(data.subtree("tray").array.indices,id:\.self){i in
                        let row=data.subtree("tray").array[i].object
                        if let goal=Self.goals[row.field("goal")] {
                            LabeledContent(goal,value:"\(row.number("count")) / \(row.number("target"))").font(.subheadline).foregroundStyle(.secondary).padding(.vertical,5)
                        }
                    }
                }
            }.padding().frame(maxWidth:680)
        }
        .confirmationDialog("배치 \(chosen)",isPresented:Binding(get:{!change.isEmpty},set:{if !$0{change=""}}),titleVisibility:.visible){
            Button(change=="save_preset" ? "현재 배치로 덮어쓰기":"삭제",role:.destructive){_=store.send(RoomChange(change,chosen))}
            Button("취소",role:.cancel){}
        }
    }
    private static let goals=["days":"10분 이상 집중한 날","care":"먹이 또는 쓰다듬기 일수","items":"소품 수집","decor":"가구 배치","bond":"호감도 등급","review":"10분 이상 복습한 날","departure":"첫 출항","finds":"지역 수집품 발견"]
    private func snapshot(_ id:String)->some View {
        let saved=store.state.presets[id]
        return VStack(alignment:.leading,spacing:12) {
            Text("배치 \(id)").font(.headline)
            if let saved {
                HStack {
                    ForEach(CottageCatalogue.slots.prefix(4),id:\.self){key in
                        if let object=saved.pieces[key] {CottageTile(key:object,size:52).accessibilityLabel(store.catalog.title(object))}
                    }
                    Spacer()
                    Button(role:.destructive){chosen=id;change="remove_preset"}label:{Image(systemName:"trash").frame(width:44,height:44)}.accessibilityLabel("배치 삭제")
                }
                Button("배치 적용"){_=store.send(RoomChange("apply_preset",id))}.buttonStyle(OrchardPill())
            }
            Button("현재 배치 저장"){
                if saved==nil {_=store.send(RoomChange("save_preset",id))}
                else {chosen=id;change="save_preset"}
            }.frame(maxWidth:.infinity,minHeight:44)
        }.cottagePanel()
    }
    private func card(_ id:String)->some View {
        let fixed=data.field("pin")==id
        let title=legends[id]?.0 ?? id
        return VStack(alignment:.leading,spacing:12){
            HStack {
                Label(title,systemImage:symbols[id] ?? "star").font(.headline)
                Spacer()
                Button { _=store.send(RoomChange("pin",fixed ? .null:.text(id))) } label:{
                    Image(systemName:fixed ? "pin.fill":"pin").foregroundStyle(fixed ? Color.pink:Color.secondary).frame(width:44,height:44)
                }.accessibilityLabel(fixed ? "고정 해제":"기념품 고정")
            }
            Text(legends[id]?.1 ?? "").foregroundStyle(.secondary).font(.subheadline)
            if !story(id).isEmpty {
                if expanded==id {
                    ForEach(story(id),id:\.self){line in Text(line).font(.body).lineSpacing(4)}
                }
                Button(expanded==id ? "접기":data.subtree("seen").strings.contains(id) ? "다시 읽기":"펼쳐 보기"){
                    if expanded==id {expanded=""}
                    else if ["cup","umbrella","blossom"].contains(id) && !data.subtree("seen").strings.contains(id){
                        if store.send(RoomChange("read_page",id)){expanded=id}
                    } else {expanded=id}
                }.frame(minHeight:42)
            }
        }.cottagePanel()
    }
    @ViewBuilder private func epilogue(_ spring:DeskRow)->some View {
        let done=spring.number("done")
        let days=spring.number("days")
        let stops=spring.subtree("stops").strings
        let next=spring.subtree("targets").integers
        if next.indices.contains(done),done<3 {
            VStack(alignment:.leading,spacing:12){
                Label("후일담  \(done+1) / 3",systemImage:"envelope.open.fill").font(.headline)
                if done==0 {
                    Picker("기항지",selection:$destination){
                        Text("선택").tag("")
                        ForEach(stops,id:\.self){id in Text(store.catalog.title(id)).tag(id)}
                    }
                }
                if days<next[done]{Text("10분 이상 집중한 날  \(days) / \(next[done])").font(.subheadline)}
                Button("엽서 열기"){
                    var request:DeskRow=["chapter":.whole(done)]
                    if done==0 {request["stop"] = .text(destination)}
                    if store.send(RoomChange("spring",.map(request))){expanded=["stamp","negative","frame"][done]}
                }.buttonStyle(OrchardPill(fill:.pink)).disabled(days<next[done] || (done==0 && !stops.contains(destination)))
            }.cottagePanel()
        }
    }
}
