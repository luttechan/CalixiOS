// node Tools/Workshop/build-scene.mjs <Aurora desktop folder>
import {createRequire} from 'node:module'
import {readFileSync,existsSync} from 'node:fs'
import {fileURLToPath, pathToFileURL} from 'node:url'
import path from 'node:path'
const here=path.dirname(fileURLToPath(import.meta.url))
const root=path.resolve(process.argv[2]), src=path.join(root,'src')
const target=path.resolve(here,'../../Calix/Workshop/Scene')
const require=createRequire(path.join(root,'package.json'))
process.env.NODE_ENV='production'
const {build}=await import(pathToFileURL(require.resolve('vite')).href)
const entry=path.join(src,'VesperBackdrop.tsx')
if(!existsSync(path.join(src,'RoomConstruction.tsx')))throw Error('Aurora source is missing')
await build({
  configFile:false,envFile:false,mode:'production',publicDir:false,root,base:'./',logLevel:'error',
  define:{'process.env.NODE_ENV':JSON.stringify('production')},
  oxc:{jsx:{runtime:'automatic',development:false}},
  plugins:[{name:'local-workshop',enforce:'pre',resolveId(id){
    if(id.replaceAll('\\','/')===entry.replaceAll('\\','/'))return entry
    if(id==='./i18n')return '\0only-graphics'
  },load(id){
    if(id.replaceAll('\\','/')===entry.replaceAll('\\','/'))return readFileSync(path.join(here,'Scene.tsx'),'utf8')
    if(id==='\0only-graphics')return 'export const t=x=>x, currentLanguage=()=>"ko", useLanguage=currentLanguage, languageOptions=[["ko"],["en"],["ja"],["zh"],["tw"]]'
  }}],
  build:{outDir:target,emptyOutDir:false,assetsInlineLimit:0,copyPublicDir:false,target:'safari17',cssCodeSplit:false,sourcemap:false,
    rolldownOptions:{input:entry,output:{entryFileNames:'room.js',assetFileNames:'[name][extname]',format:'iife'}}}
})
const bundle=readFileSync(path.join(target,'room.js'),'utf8')
if(/jsxDEV|react\.development|[A-Za-z]:[\\/](?:Users|Codex|Development)|__DEV__/.test(bundle))throw Error('Unexpected development build')
if(!existsSync(path.join(target,'style.css')))throw Error('Missing room CSS')
console.log('Vesper room production bundle:',Buffer.byteLength(bundle))
