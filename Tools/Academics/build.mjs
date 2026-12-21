import {build} from "vite"
import {fileURLToPath} from "node:url"
import fs from "node:fs"
import path from "node:path"
const root=path.dirname(fileURLToPath(import.meta.url))
const modules=path.join(root,"..","node_modules")
const output=path.resolve(process.argv[2],"Calix/Academics")
const substitute=["./App","./bridge","../App","./i18n","./SemesterSettings","./PageHeading","../windowDrag","@tauri-apps/api/core","@tauri-apps/api/window"]
const shim=path.join(root,"vesper.tsx").replaceAll("\\","/")
const toDocument=(key,styles)=>'<!doctype html><html lang="ko"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1, viewport-fit=cover"><meta name="color-scheme" content="light dark"><meta http-equiv="Content-Security-Policy" content="default-src \'none\';style-src \'self\' \'unsafe-inline\' file:;img-src \'self\' file: data: blob:;font-src \'self\' file: data:;script-src \'self\' file:;media-src blob: file: data:;worker-src blob:;connect-src blob:;base-uri \'none\';frame-src \'none\';form-action \'none\'">'+styles.map(x=>'<link rel="stylesheet" href="'+x+'">').join("")+'</head><body><div id="root"></div><script src="'+key+'.js"></script></body></html>'
for(const part of ["plans","scholar"]){
 const dir=path.join(output,part)
 const opts={root,base:"./",logLevel:"error",configFile:false,publicDir:false,
 plugins:[{name:"ios-bridge",enforce:"pre",
 resolveId(id,parent){
  if(substitute.includes(id)&&!parent?.includes("node_modules")&&!(id==="./bridge" && parent?.includes("scholar")))return shim
 },
 transform(code,file) {
  if(file.endsWith("/src/scholar/model.ts"))return code.replace('theme: "light",','theme: "system",')
  if(file.endsWith("/src/scholar/main.tsx"))return code.replace(/<b>단축키<\/b>[\s\S]*?<b>저장 및 이전/,'<b>저장 및 이전').replaceAll('이 PC에','이 기기에').replaceAll("다른 PC로","다른 기기로").replaceAll("  Ctrl K","").replaceAll("  Ctrl J","").replaceAll('onMouseDown={dragWindow}',"")
  if(file.endsWith("/src/scholar/io.ts"))return code.replace('await navigator.clipboard.writeText(text);','await invoke("copy",{text});')
  if(file.endsWith("/src/EnrollmentPage.tsx"))return code.replace("await navigator.clipboard.writeText(", "await window.calixCopy(")
  if(file.endsWith("/src/bufsRead.ts"))return code.replace(/const lib = await import\("pdfjs-dist"\);[\s\S]*?worker\.default;/,'const lib=await import("pdfjs-dist/legacy/build/pdf.mjs");globalThis.pdfjsWorker=await import("pdfjs-dist/legacy/build/pdf.worker.mjs");lib.GlobalWorkerOptions.workerSrc="app:embedded";').replace('stopAtErrors: true,','stopAtErrors:true,isEvalSupported:false,')
 }},
 {name:"preserve-offline",enforce:"post",generateBundle(_,bundle){
  const script=Object.values(bundle).find(x=>x.type==="chunk"&&x.isEntry)
  console.log(part,"entry",script.code.length,"packages",Object.keys(script.modules).filter(s=>s.includes("node_modules")).length)
  fs.writeFileSync(path.join(root,part+"-modules.txt"),Object.keys(script.modules).join("\n"))
 }}],
 oxc:{jsx:{runtime:"automatic"}},build:{outDir:dir,emptyOutDir:false,target:"safari17",cssCodeSplit:false,modulePreload:false,assetsInlineLimit:3200,rolldownOptions:{input:path.resolve(root,part+".tsx"),output:{format:"iife",entryFileNames:part+".js",assetFileNames:"[name][extname]"}}}}
 await build(opts)
 fs.writeFileSync(path.join(dir,'index.html'),toDocument(part,fs.readdirSync(dir).filter(n=>n.endsWith(".css"))))
}
const packages=new Set()
for(const name of ["plans","scholar"])for(const s of fs.readFileSync(path.join(root,name+"-modules.txt"),"utf8").split("\n")){
 const suffix=s.replaceAll("\\","/").split("/node_modules/").at(-1)
 if(suffix!==s && !suffix.startsWith("."))packages.add(suffix.split("/").slice(0,suffix.startsWith("@")?2:1).join("/"))
}
let notices="Calix Vesper\nEmbedded academic tools\n"
for(const lib of [...packages].sort()){
 const dir=lib==="scheduler"?path.join(fs.realpathSync(path.join(modules,"react-dom")),"../scheduler"):path.join(modules,lib)
 if(!fs.existsSync(path.join(dir,"package.json")))throw Error(lib)
 const meta=JSON.parse(fs.readFileSync(path.join(dir,"package.json"),"utf8"))
 const license=fs.readdirSync(dir).find(x=>/^licen[cs]e(\.(txt|md))?$/i.test(x))
 console.log(lib,meta.version,meta.license,license||'CHECK')
 notices+="\n\n"+lib+" "+meta.version+" — "+meta.license+"\n\n"
 if(license)notices+=fs.readFileSync(path.join(dir,license),"utf8")
}
fs.writeFileSync(path.join(output,"AcademicNotices.txt"),notices)
