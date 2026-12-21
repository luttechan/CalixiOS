// node Tools/Workshop/collection.cjs path/to/Calix Calix/Workshop
// Bundle only the shipped content tables and pure rules. No network or dynamic source.
const fs=require("node:fs"),path=require("node:path"),{stripTypeScriptTypes}=require("node:module")
const [, ,root,out]=process.argv
const read=(name)=>fs.readFileSync(path.join(root,"desktop","src",name),"utf8")
const icons=new Set()
function part(file,a,b){
 const body=read(file), start=body.indexOf(a), end=b?body.indexOf(b,start+1):body.length
 if(start<0||end<0)throw Error(file+" section")
 for(const block of body.matchAll(/import\s*\{([^}]*)\}\s*from\s*"lucide-react"/g)){
  for(const k of block[1].split(",")){
   if(k.trim()&&!k.includes("type "))icons.add(k.trim().split(" as ").at(-1))
  }
 }
 return body.slice(start,end).replace(/^export /gm,"")
}
const parts=[
 part("orchardMetrics.ts","export const goals"),
 part("regaliaCatalog.ts","export function label"),
 part("OrchardBadges.tsx","const categories","export function orchardBadgeRequirements"),
 part("FocusScenery.tsx","export const focusScenes","export const inventoryScenes"),
 part("FocusScenery.tsx","export const hyperRewards","export function readFocusInventory"),
 part("memoryStories.ts","export const pages","export function story").replace("const titles:", "const memoryNames:"),
 part("orchardTitles.ts","const epithets")
]
const art=Array.from(icons,n=>"const "+n+"="+JSON.stringify(n)+";").join("\n")
const badgeNames=JSON.parse(fs.readFileSync(path.join(root,"learning_calendar","orchard_badge_catalog.json"),"utf8"))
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
const program=["'use strict';","let produce=[];const currentLanguage=()=>'ko',locale=()=>'ko-KR',t=(s,p)=>p?s.replace('{0}',String(p[0])):s;",
 art,"const badgeNames="+JSON.stringify(badgeNames)+";",stripTypeScriptTypes(parts.join("\n")),gallery.toString()].join("\n")
const context=require("node:vm").createContext({})
require("node:vm").runInContext(program,context)
for(const level of [1,30]){
 const data={produce:Array(30).fill("Fruit"),ledger:{regions:[],destinations:[],relics:[],memories:[],level,bond:0,hyper:0,oath:0,route:0,interiors:{},collection:0,collectionSize:828,study_days:1}}
 const result=JSON.parse(context.gallery(JSON.stringify(data)))
 if(result.medals.length!== (level===30?35:33)||result.out.length<20||result.out.some(r=>!r.name))throw Error("invalid catalogue")
 console.log(level,result.medals.length,result.out.length)
}
fs.writeFileSync(path.join(out,"Collection.js"),program+"\n")
