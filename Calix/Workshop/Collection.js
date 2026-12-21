'use strict';
let produce=[];const currentLanguage=()=>'ko',locale=()=>'ko-KR',t=(s,p)=>p?s.replace('{0}',String(p[0])):s;
const Bird="Bird";
const BookOpen="BookOpen";
const Castle="Castle";
const Cherry="Cherry";
const Compass="Compass";
const Crown="Crown";
const Eclipse="Eclipse";
const Feather="Feather";
const Flame="Flame";
const Flower2="Flower2";
const Gem="Gem";
const Hourglass="Hourglass";
const KeyRound="KeyRound";
const Leaf="Leaf";
const MoonStar="MoonStar";
const Orbit="Orbit";
const Snowflake="Snowflake";
const Sunrise="Sunrise";
const Trees="Trees";
const Waves="Waves";
const Aperture="Aperture";
const Apple="Apple";
const Archive="Archive";
const Banana="Banana";
const Bed="Bed";
const Bookmark="Bookmark";
const CalendarHeart="CalendarHeart";
const Check="Check";
const Clock4="Clock4";
const Coffee="Coffee";
const CookingPot="CookingPot";
const Footprints="Footprints";
const Handshake="Handshake";
const HeartHandshake="HeartHandshake";
const LibraryBig="LibraryBig";
const Lock="Lock";
const ShoppingBasket="ShoppingBasket";
const Sprout="Sprout";
const Sun="Sun";
const Ticket="Ticket";
const TreeDeciduous="TreeDeciduous";
const TreePine="TreePine";
const Trophy="Trophy";
const InfinityIcon="InfinityIcon";
const Telescope="Telescope";
const CircleDashed="CircleDashed";
const Film="Film";
const LockKeyhole="LockKeyhole";
const Mail="Mail";
const Radio="Radio";
const Sparkles="Sparkles";
const Sunset="Sunset";
const Heart="Heart";
const MapPin="MapPin";
const badgeNames={"calix-developer":"Calix Developer","care-1":"첫 돌봄","care-2":"찬장 가득","care-3":"다정한 손","care-4":"손길의 달력","care-5":"한 상 가득","study-1":"열 분의 씨앗","study-2":"일곱 번의 만남","study-3":"서른 번의 만남","study-4":"사계절의 산책자","study-5":"해를 넘긴 나무","review-1":"복습 불씨","review-2":"복습 불꽃","review-3":"스무 번째 다시 읽기","review-4":"책갈피 지도","review-5":"스무 개의 서랍","time-1":"첫 모래시계","time-2":"몰입의 오후","time-3":"열 번 밝힌 등불","time-4":"백 시간의 나이테","time-5":"천 시간의 궤도","growth-1":"바나나 브로치","growth-2":"키위의 단면","growth-3":"소요산 승차권","growth-4":"월하백련 압화","growth-5":"영원의 각인","journey-1":"머그잔 옆 쉼표","journey-2":"일곱 번의 숨 고르기","journey-3":"나란히 난 발자국","journey-4":"삼십 일의 동행","journey-5":"끊기지 않은 길","hardcore-1":"유리 새벽","hardcore-2":"달력 밖의 사람","hardcore-3":"오래된 동행","hardcore-4":"대서고의 마지막 열쇠","hardcore-5":"별이 식은 뒤"};
const goals = {
  meals: ["먹이 {0}개 주기", 1],
  biggest_meal_day: ["하루에 먹이 {0}개 주기", 1],
  pets: ["쓰다듬기 {0}회", 1],
  pet_days: ["쓰다듬은 날 {0}일", 1],
  study_days: ["하루 10분 이상 집중 {0}일", 1],
  review_days: ["하루 10분 이상 복습 {0}일", 1],
  activities: ["서로 다른 학습 항목 {0}개 기록", 1],
  focused_seconds: ["누적 집중 {0}시간", 3600],
  best_day_seconds: ["하루에 {0}시간 집중", 3600],
  hyper_days: ["하루 4시간 이상 집중 {0}일", 1],
  level: ["성장 Lv. {0} 도달", 1],
  rest_days: ["하루 1분 이상 휴식 {0}일", 1],
  shared_days: ["10분 이상 집중하고 과일을 돌본 날 {0}일", 1],
  longest_streak: ["하루 10분 이상 집중 {0}일 연속", 1],
  longest_endurance_streak: ["하루 4시간 이상 집중 {0}일 연속", 1],
  deep_days: ["하루 6시간 이상 집중 {0}일", 1],
  steady_days: ["하루 2시간 이상 집중 {0}일", 1],
  longest_hyper_weeks: ["주 3일 이상, 12시간 집중 {0}주 연속", 1],
}         ;

                                 

function label(words      ) {
  return words[({ ko: 0, en: 1, ja: 2, "zh-Hans": 3, "zh-Hant": 4 }         )[currentLanguage()]];
}

const wardrobeName = () => label(["꾸미기","Style","着せ替え","装扮","裝扮"]);
const slots = {
  title: () => label(["칭호","Title","称号","称号","稱號"]),
  frame: () => t("성장 테두리"),
  nameplate: () => label(["이름표","Nameplate","ネームプレート","名牌","名牌"]),
};
                               
                                                
                                        

const growthFrames = [
  { id: "summit", level: 8, name: "소요산 테두리", tint: "#64bf9e" },
  { id: "nectar", level: 12, name: "신들의 테두리", tint: "#fbb477" },
  { id: "quintessence", level: 16, name: "제5원소 테두리", tint: "#c7a4f8" },
  { id: "chalice", level: 20, name: "성배 테두리", tint: "#ffe497" },
]         ;

               
             
             
                   
                                                               
                                                                                                                                                               
                     
                             
                     
  

const outfits                    = [
  { id:"dewdrop", name:["새벽의 정원사","Dawn Gardener","暁の庭師","拂晓园丁","拂曉園丁"],
    icon:Leaf, cut:"laurel", colors:["#baffcd","#123d38","#459b81"], targets:[["shared_days",1]] },
  { id:"cherry", name:["한입의 행복","One Sweet Bite","ひとくちの幸せ","一口甜蜜","一口甜蜜"],
    icon:Cherry, cut:"tide", colors:["#ffd2de","#51253f","#df6683"], targets:[["meals",30]] },
  { id:"swallow", name:["봄을 데려온 제비","Herald of Spring","春を呼ぶ燕","报春燕","報春燕"],
    icon:Bird, cut:"wing", colors:["#c0f4ff","#243b60","#689fe8"], targets:[["longest_streak",7]] },
  { id:"bloom", name:["꽃비를 걷는 자","Petal Walker","花吹雪を歩む者","踏花行者","踏花行者"],
    icon:Flower2, cut:"laurel", colors:["#fff0d7","#662c56","#f59ac4"], targets:[["pet_days",30]] },
  { id:"quill", name:["여백의 시인","Poet of the Margins","余白の詩人","留白诗人","留白詩人"],
    icon:Feather, cut:"wing", colors:["#ffe6ac","#53361d","#c28a47"], targets:[["review_days",20]] },
  { id:"tide", name:["달의 해류","Lunar Current","月の潮流","月之洋流","月之洋流"],
    icon:Waves, cut:"tide", colors:["#b9fff9","#0b375c","#29b3cd"], targets:[["focused_seconds",100]] },
  { id:"hearth", name:["불씨를 지키는 자","Keeper of Embers","残り火の番人","守火人","守火人"],
    icon:Flame, cut:"spire", colors:["#ffda8c","#651f22","#ff7650"], targets:[["hyper_days",30]] },
  { id:"north", name:["북극성의 인도자","Polestar Guide","北極星の導き手","北辰引路人","北辰引路人"],
    icon:Compass, cut:"orbit", colors:["#cbdeff","#1b2762","#7f91ff"], targets:[["study_days",100]] },
  { id:"grove", name:["숲의 파수꾼","Grove Sentinel","森の番人","守林人","守林人"],
    icon:Trees, cut:"laurel", colors:["#e2ffac","#18392e","#719852"], targets:[["shared_days",100],["level",8]] },
  { id:"moon", name:["월하의 사서","Moonlit Librarian","月下の司書","月下司书","月下司書"],
    icon:BookOpen, cut:"spire", colors:["#e5d6ff","#37245b","#9973da"], targets:[["review_days",100],["activities",8]] },
  { id:"frost", name:["겨울을 건넌 별","Star Beyond Winter","冬を越えた星","越冬之星","越冬之星"],
    icon:Snowflake, cut:"wing", colors:["#ecfcff","#224165","#6acfff"], targets:[["longest_streak",90]] },
  { id:"opal", name:["백야의 연금술사","Midnight Alchemist","白夜の錬金術師","白夜炼金术师","白夜鍊金術師"],
    icon:Gem, cut:"spire", colors:["#ffdbf8","#432468","#43bab2"], targets:[["level",13],["focused_seconds",500]] },
  { id:"midnight", name:["밤을 새기는 자","Night Engraver","夜を刻む者","刻夜者","刻夜者"],
    icon:MoonStar, cut:"orbit", colors:["#ffe5ac","#241c54","#9367cc"], targets:[["focused_seconds",1000],["steady_days",180]] },
  { id:"archive", name:["금서고의 열쇠","Key to the Forbidden Archive","禁書庫の鍵","禁书库之钥","禁書庫之鑰"],
    icon:KeyRound, cut:"crown", colors:["#ffce8a","#412231","#bf6955"], targets:[["review_days",240],["study_days",365]] },
  { id:"atlas", name:["천구의 설계자","Celestial Architect","天球の設計者","天球设计师","天球設計師"],
    icon:Orbit, cut:"orbit", colors:["#94fff5","#13254d","#8e69ed"], targets:[["level",22],["shared_days",300]] },
  { id:"keep", name:["불야성의 군주","Lord of the Sleepless City","不夜城の主","不夜城之主","不夜城之主"],
    icon:Castle, cut:"crown", colors:["#ffe9b4","#55203a","#e04167"], targets:[["hyper_days",300],["focused_seconds",2000]] },
  { id:"aeon", name:["시간의 묘지기","Warden of Lost Time","時の墓守","时间守墓人","時間守墓人"],
    icon:Hourglass, cut:"tide", colors:["#f4eaff","#302150","#b594ec"], targets:[["focused_seconds",3000],["shared_days",400]] },
  { id:"horizon", name:["지평선 너머의 왕","King Beyond the Horizon","地平の彼方の王","地平尽头之王","地平盡頭之王"],
    icon:Sunrise, cut:"wing", colors:["#fff1bf","#523344","#f4955b"], targets:[["level",30],["study_days",500]] },
  { id:"last-sun", name:["태양을 삼킨 자","Devourer of the Sun","太陽を呑む者","吞日者","吞日者"],
    icon:Eclipse, cut:"eclipse", colors:["#ffdbc0","#310e23","#ff374d"], pinnacle:true,
    targets:[["level",30],["focused_seconds",4000],["hyper_days",500],["shared_days",500]] },
  { id:"afterlight", name:["영겁의 끝에 홀로 남은 자","Last of Eternity","永劫の果てに残りし者","永劫尽头的独行者","永劫盡頭的獨行者"],
    icon:Crown, cut:"crown", colors:["#fff9dc","#22204c","#d4aa52"], pinnacle:true,
    targets:[["level",30],["focused_seconds",5000],["shared_days",730],["review_days",365]] },
];

function requirement([metric, amount]        ) {
  return t(goals[metric][0], [amount.toLocaleString(locale())]);
}
function fraction([metric, amount]        , counts          ) {
  const value = counts[metric];
  return value && Number.isFinite(value) ? Math.max(0, Math.min(1, value / (amount * goals[metric][1]))) : 0;
}
function available(item        , counts          ) {
  return item.targets.every(target => fraction(target, counts) === 1);
}
function resolveSlot(slot      , id        , counts          ) {
  if (slot === "frame" && growthFrames.some(frame => frame.id === id && frame.level <= (counts.level ?? 0))) return id;
  return outfits.find(item => item.id === id && available(item, counts))?.id ?? "";
}

const categories = [
  { id: "care", label: "돌봄", badges: [
    ["care-1", Apple, "meals", 1],
    ["care-2", ShoppingBasket, "meals", 25],
    ["care-3", HeartHandshake, "pets", 30],
    ["care-4", CalendarHeart, "pet_days", 14],
    ["care-5", CookingPot, "biggest_meal_day", 10],
  ] },
  { id: "study", label: "집중", badges: [
    ["study-1", Sprout, "study_days", 1],
    ["study-2", Leaf, "study_days", 7],
    ["study-3", TreeDeciduous, "study_days", 30],
    ["study-4", Trees, "study_days", 120],
    ["study-5", TreePine, "study_days", 365],
  ] },
  { id: "review", label: "복습", badges: [
    ["review-1", Bookmark, "review_days", 1],
    ["review-2", Flame, "review_days", 3],
    ["review-3", BookOpen, "review_days", 20],
    ["review-4", LibraryBig, "activities", 8],
    ["review-5", Archive, "activities", 20],
  ] },
  { id: "time", label: "시간", badges: [
    ["time-1", Hourglass, "focused_seconds", 1],
    ["time-2", Sun, "best_day_seconds", 4],
    ["time-3", MoonStar, "hyper_days", 10],
    ["time-4", Clock4, "focused_seconds", 100],
    ["time-5", Orbit, "focused_seconds", 1000],
  ] },
  { id: "growth", label: "성장 단계", badges: [
    ["growth-1", Banana, "level", 2],
    ["growth-2", Aperture, "level", 4],
    ["growth-3", Ticket, "level", 8],
    ["growth-4", Flower2, "level", 9, 9],
    ["growth-5", Trophy, "level", 20, 9],
  ] },
  { id: "journey", label: "여정", badges: [
    ["journey-1", Coffee, "rest_days", 1],
    ["journey-2", Bed, "rest_days", 7],
    ["journey-3", Footprints, "shared_days", 1],
    ["journey-4", Handshake, "shared_days", 30],
    ["journey-5", Compass, "longest_streak", 7],
  ] },
  { id: "hardcore", label: "하드코어", badges: [
    ["hardcore-1", Gem, "longest_hyper_weeks", 16],
    ["hardcore-2", CalendarHeart, "steady_days", 360],
    ["hardcore-3", InfinityIcon, "shared_days", 400],
    ["hardcore-4", KeyRound, "review_days", 300],
    ["hardcore-5", Telescope, "focused_seconds", 1350],
  ] },
]                                       ;

const alternatives                                              = {
  "hardcore-1": ["longest_endurance_streak", 100],
  "hardcore-2": ["deep_days", 120],
};

function badgeTargets(badge       )                     {
  const alternate = alternatives[badge[0]];
  return alternate ? [[badge[2], badge[3]], alternate] : [[badge[2], badge[3]]];
}

function badgeDescription(badge       , format                           ) {
  return badgeTargets(badge).map(([metric, goal]) => t(goals[metric][0], [format(goal)])).join(" / " + t("또는") + " ");
}

function isEarned(badge       , counts        ) {
  const override = counts.overrides?.[badge[0]];
  return override ? override === "grant" : badgeTargets(badge).some(([metric, goal]) => (counts[metric] ?? 0) >= goal * goals[metric][1]);
}

function earnedOrchardBadges(counts        ) {
  const badges = categories.flatMap(group => (group.badges                    )
    .filter(badge => isEarned(badge, counts))
    .map(([id, icon]) => ({ id: id          , icon, name: badgeNames[id] })));
  if (counts.qa_tester) badges.push({ id: "qa-tester", icon: Check, name: "Calix QA Tester" });
  if (counts.overrides?.["calix-developer"] === "grant") badges.push({ id: "calix-developer", icon: KeyRound, name: "Calix Developer" });
  return badges;
}


const focusScenes = [
  { id: "orchard", days: 1, name: "과수원", tint: "#498677" },
  { id: "city", days: 7, name: "별빛 도시", tint: "#8971ac" },
  { id: "commute", days: 14, name: "비 오는 통학길", tint: "#759aca" },
  { id: "river", days: 30, name: "달빛 강", tint: "#499ad0" },
  { id: "exam", days: 60, name: "기말 전날의 강의실", tint: "#cdac73" },
  { id: "overlook", days: 90, name: "소요산에서 내려다본 마을", tint: "#54ae9b" },
  { id: "library", days: 150, name: "해진 도서관", tint: "#d69d70" },
  { id: "lastclass", days: 200, name: "마지막 수업 뒤", tint: "#d68c9f" },
  { id: "temple", days: 365, name: "성배의 신전", tint: "#d8c38a" },
]         ;
const oathScenes = [
  { id: "sealedArchive", rank: 1, name: "봉인된 서고", tint: "#b49cff" },
  { id: "starHall", rank: 2, name: "별의 회랑", tint: "#6ad7e5" },
  { id: "eternalTemple", rank: 3, name: "영원의 신전", tint: "#ffdfa1" },
]         ;

const hyperRewards = [
  { id: 1, days: 100, name: "Hyper I", tint: "#6bf0dc" },
  { id: 2, days: 200, name: "Hyper II", tint: "#c39cff" },
  { id: 3, days: 300, name: "Hyper III", tint: "#ffd685" },
]         ;


const pages = ["cup", "umbrella", "blossom"]         ;
const letters = ["stamp", "negative", "frame"]         ;
                                                          

const objects                                     = {
  pencil: ["몽당연필", "연필은 손가락 두 마디만 한데, 꼭대기의 지우개는 아직 새것이다."],
  cup: ["짝꿍 머그잔", "다 마셔야 보이는 작은 별이 컵 안쪽 바닥에 그려져 있다."],
  umbrella: ["빨간 테두리 우산", "손잡이 한쪽이 반들반들하다. 늘 그쪽을 내게 내줬다."],
  jar: ["유리병 속의 봄", "남은 딸기로 담근 잼. 뚜껑에 토마토 발자국이 찍혔다."],
  ticket: ["소요산행 표", "가방을 비우다 찾은 표. 뒷면엔 막차 시간이 적혀 있다."],
  tape: ["B면의 노래", "끝까지 들으면 의자 끄는 소리와 작은 웃음소리가 난다."],
  lamp: ["책상 등불", "이삿날 둘이서 한쪽씩 잡고 옮기다 갓을 찌그러뜨렸다."],
  parcel: ["두 번 묶은 리본", "포장을 풀고 나니 안에 똑같은 매듭이 하나 더 있었다."],
  blossom: ["사과꽃 책갈피", "노트를 덮을 때 꽃잎 하나가 살짝 접혔다."],
  fish: ["금붕어 문진", "책장을 넘길 때마다 유리 속 꼬리가 한 번씩 흔들린다."],
  watch: ["주머니 시계", "태엽을 감아 두면 꼭 수업이 끝날 무렵에 멎는다."],
  letter: ["보내지 못한 편지", "봉투만 세 번 갈았다. 결국 주소는 비워 뒀다."],
  camera: ["낡은 필름 카메라", "타이머를 맞추고 뛰어오면 늘 한 사람이 눈을 감고 있다."],
  telescope: ["접이식 망원경", "렌즈에 속눈썹이 붙었다. 첫 출항 날부터 줄곧 그 자리에 있다."],
  radio: ["휴대용 수신기", "주파수 눈금 위에 연필로 그은 선이 세 개 있다."],
  journal: ["붉은 끈의 노트", "맨 뒷장 안쪽에 조그만 주머니를 꿰매 두었다."],
  seed: ["첫 나무의 씨앗", "한때는 이 안에 과수원이 통째로 들어 있었다."],
  chalice: ["만물의 성배", "잔을 기울이면 수면 위로 돌아오는 길이 비친다."],
  stamp: ["별빛 소인", "보낸 날보다 받은 날이 하루 이르다."],
  negative: ["서른여섯 번째 컷", "필름 끝에 반쯤 걸린 사진. 가장자리에 빛이 샜다."],
  frame: ["두 번째 봄", "이번엔 셔터가 닫히기 전에 모두 웃었다."],
};

const conditions                         = {
  days:"하루 10분 이상 집중", care:"먹이를 주거나 쓰다듬은 날", items:"소꿉 도감 수집",
  decor:"한 방에 가구 배치", bond:"호감도 등급", review:"하루 10분 이상 복습",
  departure:"첫 출항", finds:"수집품을 발견한 지역",
};

const memoryNames                       = {
  cup: "맞은편 자리", umbrella: "우산이 기운 쪽", blossom: "접힌 꽃잎",
  stamp: "주소 없는 엽서", negative: "서른여섯 번째 컷", frame: "두 번째 봄",
};

// The speaker is the player. The companion never recites or remembers the old world.

const epithets                                                         = {
  "rima-caeli":["Riftwalker","裂け目を渡る者","裂隙行者","裂隙行者"],
  "portus-noctis":["Beacon Seeker","夜の灯台を見つけた者","夜灯寻踪者","夜燈尋蹤者"],
  "selene-fracta":["Moonshard Gatherer","月のかけらを拾う者","拾月者","拾月者"],
  "vallis-nivis":["Guide of the Midnight Sun","白夜の案内人","白夜向导","白夜嚮導"],
  "mare-vitreum":["Glasswave Voyager","硝子の波の航海者","琉璃踏浪者","琉璃踏浪者"],
  "corona-polaris":["Clad in Aurora","極光を纏う者","身披极光者","身披極光者"],
  "via-cineris":["Ashen Pilgrim","灰の巡礼者","灰烬行者","灰燼行者"],
  "nebula-ferri":["Nebula Smith","鉄の星雲の鍛冶師","铁星云铸匠","鐵星雲鑄匠"],
  "urbs-meridiana":["Meridian Sentinel","子午線の番人","子午线守卫","子午線守衛"],
  "fulgur-silentii":["Witness to Silent Thunder","雷の沈黙を聴く者","静雷聆听者","靜雷聆聽者"],
  "vesper-solis":["Witness to Sunset","落日の証人","落日见证者","落日見證者"],
  "helion-regia":["Heir to the Solar Throne","太陽の玉座の継承者","太阳王座继承者","太陽王座繼承者"],
  "lacus-astrorum":["Stars on the Lake","湖に星を浮かべた者","浮星于湖者","浮星於湖者"],
  "bibliotheca-umbrarum":["Shadow Librarian","影の書庫の司書","暗影书库管理员","暗影書庫管理員"],
  "rosarium-lunae":["Moonrose Guardian","月薔薇の守護者","月蔷薇守护者","月薔薇守護者"],
  "iris-tacita":["At Rainbow’s End","虹の果てに立つ者","虹尽之人","虹盡之人"],
  "mare-sidereum":["Reader of Stellar Tides","星の潮を読む者","星潮解读者","星潮解讀者"],
  "porta-somnii":["Opener of Dreams","夢の扉を開く者","梦门开启者","夢門開啟者"],
  "nox-inversa":["Wanderer of the Inverted Night","逆さの夜の旅人","逆夜旅人","逆夜旅人"],
  "exuviae-mundi":["Walker of Ruins","世界の残骸を歩む者","踏过残垣者","踏過殘垣者"],
  "axis-nullus":["Void Cartographer","虚空の測量士","虚空测绘师","虛空測繪師"],
  "vela-abyssi":["Abyss Sailor","深淵に帆を揚げた者","深渊扬帆者","深淵揚帆者"],
  "sepulcrum-lucis":["Keeper of the Last Ember","最後の火を抱く者","最后的执火者","最後的執火者"],
  "atra-corona":["Lord of the Black Crown","黒冠の主","黑冠之主","黑冠之主"],
  "hortus-aeternus":["Eternal Gardener","永遠の庭師","永恒园丁","永恆園丁"],
  "echo-primordii":["Voice of the Beginning","原初の声を聴く者","太初聆听者","太初聆聽者"],
  "speculum-mundi":["Mirror of All","万象を映す者","映照万象者","映照萬象者"],
  "nova-imperia":["Crown of the New Star","新星に冠を授けた者","为新星加冕者","為新星加冕者"],
  "ultima-fenestra":["Beyond the Last Horizon","最後の地平を越えた者","跨越终极地平线者","跨越終極地平線者"],
  "atrium-omnium":["Voyager of All Stars","すべての星路を渡った者","星路尽行者","星路盡行者"],
};


                        
                                                                                
                                                                                                                          
                                                                 
                                                                                          
                                                                                            
                                                                                               
                                                           
  

// Each line corresponds to an earned form, including forms no longer in use.
const forms         = [
  ["한 뼘의 세계","A World in Miniature","小さな世界","方寸天地","方寸天地"],
  ["초승달 수확자","Crescent Reaper","三日月を刈る者","新月收割者","新月收割者"],
  ["한여름의 태양","Midsummer Sun","真夏の太陽","盛夏骄阳","盛夏驕陽"],
  ["비취의 눈","Jade Eye","翡翠の瞳","翡翠之眼","翡翠之眼"],
  ["가시왕관","Thorncrown","茨の冠","荆棘王冠","荊棘王冠"],
  ["홍련의 주방장","Crimson Chef","紅蓮の料理長","红莲主厨","紅蓮主廚"],
  ["달콤한 연금술","Sugar Alchemy","砂糖の錬金術","糖霜炼金术","糖霜鍊金術"],
  ["종착역의 승객","Last Passenger","終着駅の乗客","终点站的乘客","終點站的乘客"],
  ["달 아래 핀 설화","Snowbloom","月下の雪華","月下雪华","月下雪華"],
  ["황혼의 정원지기","Duskkeeper","黄昏の庭守","暮色园丁","暮色園丁"],
  ["별을 따는 손","Star Gatherer","星を摘む手","摘星之手","摘星之手"],
  ["신들의 식객","Guest of the Gods","神々の食客","众神的座上客","眾神的座上客"],
  ["불사의 묘약","Immortal Draught","不死の霊薬","不死灵药","不死靈藥"],
  ["아홉 세계의 뿌리","Root of Nine Worlds","九界の根","九界之根","九界之根"],
  ["천상의 한 방울","Heaven’s Drop","天の一滴","天穹一滴","天穹一滴"],
  ["제5원소의 주인","Fifth Element","第五元素の主","第五元素之主","第五元素之主"],
  ["항성의 심장","Heart of a Star","恒星の心臓","恒星之心","恆星之心"],
  ["가장 높은 하늘","Highest Heaven","至高天","至高天","至高天"],
  ["영원의 증인","Witness to Eternity","永遠の証人","永恒见证者","永恆見證者"],
  ["성배를 든 자","Grailbearer","聖杯を掲げる者","执杯者","執杯者"],
  ["여명의 파편","Shard of Dawn","黎明の欠片","黎明碎片","黎明碎片"],
  ["궤도를 재는 눈","Eye of the Orbit","軌道を測る眼","丈量星轨之眼","丈量星軌之眼"],
  ["은하를 맺는 가지","Bough of Galaxies","銀河を結ぶ枝","孕育星河之枝","孕育星河之枝"],
  ["원초의 파도","Primal Tide","原初の波","原初之潮","原初之潮"],
  ["낙원의 문지기","Warden of Paradise","楽園の門番","乐园守门人","樂園守門人"],
  ["시간의 지배자","Lord of Time","時の支配者","时间主宰","時間主宰"],
  ["만물의 기원","Origin of All","万物の起源","万物之源","萬物之源"],
  ["무한의 경계","Edge of Infinity","無限の境界","无穷之境","無窮之境"],
  ["유일무이","One and Only","唯一無二","独一无二","獨一無二"],
  ["만물의 성배","Grail of All","万物の聖杯","万物圣杯","萬物聖杯"],
];

const finale                   = [
  ["최후의 적색편이",["붉은 끝의 목격자","Witness to the Red Limit","赤き果ての目撃者","赤色尽头的见证者","赤色盡頭的見證者"]],
  ["무의 지평선",["빛이 닿지 않는 곳","Beyond Light","光の届かぬ場所","光之彼岸","光之彼岸"]],
  ["Nothingness",["무를 건넌 자","Voidwalker","虚無を渡る者","虚无行者","虛無行者"]],
  ["시공의 영점",["첫 빛을 본 자","Witness to First Light","最初の光を見た者","初光见证者","初光見證者"]],
  ["첫 별의 점화",["별을 깨운 자","Starwaker","星を起こす者","唤星者","喚星者"]],
  ["태초의 정원",["최초의 씨앗","First Seed","最初の種","最初的种子","最初的種子"]],
  ["지구의 반송파",["마지막 수신자","Last Receiver","最後の受信者","最后的接收者","最後的接收者"]],
  ["첫 나무 아래",["귀환자","The Returned","帰還者","归来者","歸來者"]],
];

// The original slots (growth/30 and story/1..8) remain stable across releases.
                                                 
const regalia                                 = {
  "growth/30": {icon:Trophy,cut:"crown",colors:["#ffedba","#3d2253","#f2c571"]},
  "story/1": {icon:Sunset,cut:"shift",colors:["#ffdbc8","#450d24","#fb5365"]},
  "story/2": {icon:Eclipse,cut:"horizon",colors:["#ffbbac","#200f25","#ba406b"]},
  "story/3": {icon:CircleDashed,cut:"void",colors:["#e5d8ff","#100f22","#8173ab"]},
  "story/4": {icon:Sun,cut:"nova",colors:["#fff2d3","#501125","#ff773f"]},
  "story/5": {icon:Sparkles,cut:"nova",colors:["#f6fffe","#1f3866","#87e2ff"]},
  "story/6": {icon:Sprout,cut:"bloom",colors:["#fffee1","#25524c","#a6ebc4"]},
  "story/7": {icon:Radio,cut:"signal",colors:["#b6fff8","#12304e","#41d7da"]},
  "story/8": {icon:Trees,cut:"bloom",colors:["#fff1ba","#382639","#f4b870"]},
  "story/lock": {icon:LockKeyhole,cut:"void",colors:["#ecc9fc","#1d0e31","#b170cb"]},
  "story/key": {icon:KeyRound,cut:"horizon",colors:["#d3e5ff","#111c36","#668bea"]},
  "story/stamp": {icon:Mail,cut:"film",colors:["#ffdfd4","#522d36","#d9907b"]},
  "story/negative": {icon:Film,cut:"film",colors:["#f6e9d3","#24262e","#ad9f85"]},
  "story/frame": {icon:Flower2,cut:"bloom",colors:["#ffebf1","#572943","#fa95b7"]},
  "story/chart": {icon:Orbit,cut:"signal",colors:["#d8f8ff","#271753","#8cb6ff"]},
  "story/witness": {icon:InfinityIcon,cut:"infinity",colors:["#fff7d0","#202340","#f7c877"]},
};
const afterword         = [
  ["별에 부친 안부","Postmarked in Starlight","星に宛てた便り","寄往星辰的问候","寄往星辰的問候"],
  ["빛을 현상하는 자","Keeper of the Darkroom","光を焼き付ける者","显影之人","顯影之人"],
  ["다시 피어난 봄","Spring Reborn","再び咲いた春","重绽之春","重綻之春"],
];


const regions                           = [
  ["orchard","새싹 과수원",["새싹지기","Sproutkeeper","芽吹きの番人","护芽人","護芽人"]],
  ["city","별빛 도시",["도시의 점등사","Lamplighter","街の点灯夫","城市点灯人","城市點燈人"]],
  ["commute","비 오는 통학길",["빗속의 동행자","Rain Companion","雨の道連れ","雨中同行者","雨中同行者"]],
  ["river","달빛 강",["달을 건지는 뱃사공","Moon Ferryman","月をすくう渡し守","捞月船夫","撈月船夫"]],
  ["library","해진 도서관",["폐관 후의 독자","After Hours Reader","閉館後の読者","闭馆后的读者","閉館後的讀者"]],
  ["overlook","소요산 전망대",["능선의 관측자","Ridge Observer","稜線の観測者","山脊观测者","山脊觀測者"]],
];

const groups = {
  feat: () => t("업적"), growth: () => t("성장 단계"), home: () => t("소꿉집"),
  map: () => t("과수원 지도"), space: () => t("별의 항로"),
  story: () => label(["종막","Finale","終幕","终幕","終幕"]),
  memories: () => label(["추억","Memories","思い出","回忆","回憶"]),
  badge: () => t("기념 배지"), study: () => t("학습"),
};
                                 
const styles                                      = {
  feat:[Trophy,0], growth:[Flower2,3], home:[Heart,1], map:[MapPin,8], space:[Orbit,7],
  story:[Crown,18], memories:[MoonStar,10], badge:[Gem,4], study:[BookOpen,5],
};
                                                              

// Stage titles are separate from frames and plates. Hidden episodes are never enumerated before completion.
function earnedTitles(data        )          {
  const rows          = [];
  function add(group       , key        , name        , source        , index         , targets                    = []) {
    const [icon, style] = styles[group];
    const base = outfits[index ?? style];
    const id = group + "/" + key;
    const motif = regalia[id];
    rows.push({group, source, outfit:{...base, icon, id, targets, ...motif, storySet:!!motif,
      pinnacle:id==="story/chart" || id==="story/witness",
      name:[name,name,name,name,name]}});
  }
  forms.slice(0, data.level).forEach((name, i) => add("growth",String(i+1),label(name),
    "Lv. "+(i+1)+"  "+t(produce[i]),Math.floor(i/2)));
  if (data.grape) add("growth","grape",label(["비밀의 포도송이","Secret Vintage","秘密の葡萄","秘密葡萄","秘密葡萄"]),t("포도"),11);
  for (const [id, area, name] of regions) if (data.regions.includes(id)) add("map",id,label(name),t(area));
  for (const scene of focusScenes) if (data.study_days >= scene.days)
    add("map","scene-"+scene.id,t(scene.name),t("공부한 날 {0}일",[scene.days]),5);
  for (const place of data.destinations) {
    const words = epithets[place.id];
    add("space",place.id,words ? label([place.title,...words]) : place.title,
      currentLanguage() === "ko" ? place.name : place.latin,[7,6,9,12,14][place.chapter]);
  }
  if (data.departure) add("space","departure",label(["궤도 개척자","Orbit Pioneer","軌道の開拓者","轨道先锋","軌道先鋒"]),t("첫 출항"));
  finale.slice(0,data.route).forEach(([scene,name],i) => add("story",String(i+1),label(name),t(scene),i<4?18:19));
  for (const relic of data.relics) {
    if (relic==="lock") add("story",relic,label(["봉인의 수호자","Seal Keeper","封印の守り手","封印守护者","封印守護者"]),t("창세의 자물쇠"));
    if (relic==="key") add("story",relic,label(["운명을 여는 자","Fate Unbound","運命を開く者","开启命运者","開啟命運者"]),t("창세의 열쇠"));
  }
  if (data.route === finale.length) {
    // Older albums may contain the souvenir without a chapter cursor.
    const count = Math.max(data.afterword ?? 0,
      ...letters.map((id,i)=>data.memories.includes(id) ? i+1 : 0));
    letters.slice(0,count).forEach((id,i)=>add("story",id,label(afterword[i]),t(memoryNames[id])));
    if (data.finds >= 30) add("story","chart",label(["별의 바다를 접은 자","Cartographer of the Last Sea","星の海を畳む者","折叠星海之人","摺疊星海之人"]),t("지역 수집품")+" 30 / 30");
    if (count===letters.length && Object.keys(objects).every(key=>data.memories.includes(key))) {
      add("story","witness",label(["두 우주의 증인","Witness of Two Universes","二つの宇宙の証人","两个宇宙的见证者","兩個宇宙的見證者"]),t(memoryNames.frame),
        undefined, [["focused_seconds",5000],["shared_days",730]]);
    }
  }
  const ranks = ["첫 만남","낯익은 사이","과수원 친구","든든한 동료","오랜 단짝"];
  ranks.slice(0,data.bond).forEach((name,i)=>add("home","bond-"+i,t(name),t("호감도")+" "+(i+1)));
  for (const key of data.memories) {
    const entry = objects[key                        ];
    if (entry) add("memories",key,t(entry[0]),groups.memories());
  }
  for (const badge of earnedOrchardBadges(data)) {
    if (!badge.id.startsWith("calix-") && badge.id!=="qa-tester") add("badge",badge.id,t(badge.name),groups.badge());
  }
  const hypers         = [
    ["한계 돌파","Limit Break","限界突破","突破极限","突破極限"],
    ["과열된 심장","Heart on Fire","燃える心臓","炽热之心","熾熱之心"],
    ["임계점 너머","Beyond Critical","臨界を超えて","超越临界","超越臨界"],
  ];
  hypers.slice(0,data.hyper).forEach((name,i)=>add("feat","hyper-"+i,label(name),hyperRewards[i].name,6));
  oathScenes.slice(0,data.oath).forEach((scene,i)=>add("feat",scene.id,t(scene.name),t("성배의 두 번째 서약"),13));
  if (data.graduated) add("study","graduate","Ad Astra",t("졸업"),19);
  const catalogTarget = data.collection === data.collectionSize ? data.collectionSize
    : data.originalCollection || data.collectionSize;
  const goals                                                  = [
    ["home","rain",Number(data.watered),1,["단비","Sweet Rain","恵みの雨","甘霖","甘霖"],"물 주기"],
    ["home","craft",data.craft,1,["견습 공방장","Apprentice","見習い職人","见习工匠","見習工匠"],"합성"],
    ["home","artisan",data.craft,12,["별을 벼리는 대장장이","Starforger","星を鍛える者","铸星师","鑄星師"],"합성"],
    ["home","interior",data.furniture,100,["궁정 장식가","Court Decorator","宮廷装飾家","宫廷装饰师","宮廷裝飾師"],"가구"],
    ["home","gear",data.equipment,20,["왕실 보물지기","Treasurer","王室の宝守","王室司库","王室司庫"],"과일 장비"],
    ["home","plans",data.interiors.structure,5,["공중정원의 건축가","Sky Architect","空中庭園の建築家","空中花园建筑师","空中花園建築師"],"집 구조"],
    ["home","paper",data.interiors.paper,5,["벽 너머의 화가","Muralist","壁画家","壁画师","壁畫師"],"벽지"],
    ["home","floor",data.interiors.surface,5,["모자이크 장인","Mosaic Master","モザイク職人","镶嵌大师","鑲嵌大師"],"바닥재"],
    ["home","catalog",data.collection,catalogTarget,["만물 수집가","Collector of All","万物の蒐集家","万物收藏家","萬物收藏家"],"소꿉 도감"],
    ["space","all-finds",data.finds,30,["은하의 고고학자","Galactic Archaeologist","銀河の考古学者","银河考古学家","銀河考古學家"],"지역 수집품"],
    ["study","tasks",data.assignments,30,["마감의 지배자","Deadline Tamer","締切の支配者","截止日主宰","截止日主宰"],"과제 제출"],
    ["study","movie",data.videos,50,["엔딩까지","Through the Credits","最後の一秒まで","看完片尾","看完片尾"],"영상 수강"],
    ["study","todos",data.checklist,100,["백전백승","A Hundred Victories","百戦百勝","百战百胜","百戰百勝"],"체크리스트"],
    ["study","term",data.terms,4,["사계의 설계자","Four Seasons","四季の設計者","四季设计师","四季設計師"],"시간표"],
    ["study","rest",data.rest_days,30,["쉼표의 미학","The Art of Rest","休息の美学","休憩美学","休憩美學"],"잠시 휴식"],
  ];
  for (const [group,key,current,target,name,source] of goals)
    if (current >= target && target > 0) add(group,key,label(name),t(source)+" "+target);
  return rows;
}

function gallery(payload){
 const {produce:names,ledger:data}=JSON.parse(payload)
 produce=names
 const honors=earnedTitles(data),earned=earnedOrchardBadges(data),out=[]
 function outfit(item,group,source=""){
  const {id,icon,colors,storySet,targets}=item
  out.push({id,icon,colors,group,source,name:label(item.name),slots:group==="정원"||storySet?7:1,
    goal:targets.map(requirement).join("\n"),fill:Math.min(1,...targets.map(r=>fraction(r,data))),ok:available(item,data)})
 }
 for(const entry of honors)outfit(entry.outfit,groups[entry.group](),entry.source)
 for(const item of outfits)outfit(item,"정원")
 for(const f of growthFrames)out.push({id:f.id,name:f.name,icon:"Laurel",colors:[f.tint,"#172532",f.tint],group:"성장 단계",source:"",slots:2,goal:"Lv. "+f.level,fill:Math.min(1,data.level/f.level),ok:data.level>=f.level})
 const medals=[]
 for(const c of categories)for(const b of c.badges){
   if(b[4]&&b[4]>data.level&&!isEarned(b,data))continue
   medals.push({id:b[0],name:badgeNames[b[0]],icon:b[1],group:c.label,ok:isEarned(b,data),
    fill:Math.max(...badgeTargets(b).map(r=>fraction(r,data))),goal:badgeDescription(b,n=>String(n))})
 }
 for(const b of earned)if(!medals.some(m=>m.id===b.id))medals.push({...b,group:"Calix",ok:true,fill:1,goal:""})
 return JSON.stringify({out,medals})
}
