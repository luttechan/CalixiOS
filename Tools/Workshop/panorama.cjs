// Rasterize original Aurora game components for native rendering. Run alongside collection.cjs.
const {chromium}=require('playwright'),fs=require('node:fs'),path=require('node:path'),{stripTypeScriptTypes}=require('node:module')
const root=path.join(process.argv[2],'desktop','src'),out=process.argv[3]
function code(p,start,end){
 let s=fs.readFileSync(path.join(root,p),'utf8')
 if(start)s=s.slice(s.indexOf(start))
 if(end)s=s.slice(0,s.indexOf(end))
 return stripTypeScriptTypes(s.replace(/^export /gm,""))
}
;(async()=>{
 const b=await chromium.launch({headless:true,executablePath:process.env.QA_CHROME||undefined})
 try{
 const page=await b.newPage()
 const js=[code("SanctuaryArt.ts"),code("pixelFruitArt.ts"),code("PixelScene.tsx","export function paintPixelTile","export function PixelScene"),code("FocusScenery.tsx","function drawCityStars","const sceneMotion")].join("\n")
 await page.addScriptTag({content:js})
 for(const name of ["grape","sealedArchive","eternalTemple","orchard","city","commute","river","exam","overlook","library","lastclass","temple","starHall"]){
  const art={orchard:"scenery-outdoors",city:"starlight",commute:"rainy-commute",river:"moonlit-river",exam:"finals-classroom",overlook:"soyosan-overlook",library:"dusk-library",lastclass:"after-last-class",temple:"chalice-temple",starHall:"scenery-oath"}
  const uri=art[name]?"data:image/png;base64,"+fs.readFileSync(path.join(root,"assets","orchard-"+art[name]+".png")).toString("base64"):null
  const image=await page.evaluate(async({name,uri})=>{
    const frame=document.createElement("canvas")
    if(name==="grape"){
      frame.width=40;frame.height=32
      paintPixelFruit(frame.getContext("2d"),0,true,false)
    }else if(uri){
      const tile=new Image()
      tile.src=uri;await tile.decode()
      paintPixelTile(frame,tile,name==="orchard"?0:name==="starHall"?2:undefined)
      if(name==="city")drawCityStars(frame)
    }else paintSanctuary(frame,name)
    const png=name==="grape"||!uri
    return {bytes:frame.toDataURL(png?"image/png":"image/webp",.944).split(",")[1],png}
  },{name,uri})
  const data=Buffer.from(image.bytes,"base64")
  if(!data.length)throw Error(name)
  const file="vista-"+name.toLowerCase()+(image.png?".png":".webp")
  fs.writeFileSync(path.join(out,file),data)
  console.log(file,data.length)
 }
 }finally{await b.close()}
})().catch(e=>{console.error(e);process.exitCode=1})
