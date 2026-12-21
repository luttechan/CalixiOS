import React from 'react'
import {flushSync} from 'react-dom'
import {createRoot} from 'react-dom/client'
import {RoomFinish} from './Interiors'
import './assistant-home.css'
import './home-studio.css'
const root=createRoot(document.querySelector('main'))
function Backdrop({room,wallpaper,lighting,finish,plan,region,sky}) {
  const data={selected:finish,building:{selected:plan}}
  const index=Math.max(0,['orchard','city','commute','river','library','overlook'].indexOf(region))
  const skyURL=sky&&/^[a-z0-9-]+$/.test(sky) ? '../'+sky+'.webp':null
  const view=<span className="home-region-art" style={{
    backgroundImage:'url('+(skyURL||"../orchard-home-regions.webp")+')',
    backgroundSize:skyURL?"cover":index===0?"600% 400%":"300% 200%",
    backgroundPosition:skyURL?"50% 50%":((index%3)*50)+"% "+(index<3?0:100)+"%"
  }}/>
  return <div className="home-scene" data-room={room} data-wallpaper={wallpaper} data-built={!!plan} data-lighting={lighting}>
    {wallpaper!=="original"&&!plan&&!finish.paper&&<div className="home-wallpaper"/>}
    <RoomFinish wallpaper={wallpaper} place={sky?"space":region} data={data} room={room} view={view}/>
  </div>
}
let generation=0
const frame=()=>new Promise(done=>requestAnimationFrame(done))
window.displayRoom=async model=>{
  const ticket=++generation
  flushSync(()=>root.render(<Backdrop {...model}/>))
  const shell=document.querySelector('.home-scene')
  const start=performance.now()
  const layers=[shell,shell.querySelector('.home-region-art')].filter(Boolean)
  const scenes=layers.map(node=>getComputedStyle(node).backgroundImage.match(/^url\(["']?(.+?)["']?\)$/)?.[1]).filter(Boolean)
  const images=scenes.map(src=>{const img=new Image();img.src=src;return img.decode()})
  while(shell.querySelector('.rb-shell[data-ready="false"]')||[...shell.querySelectorAll('.rb-layer')].some(el=>el.width<320)){
    if(ticket!==generation||performance.now()-start>7500)return false
    await frame()
  }
  await Promise.all(images)
  await frame()
  await frame()
  return ticket===generation
}
