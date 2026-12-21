import React,{createContext,useContext,useState,useEffect,useRef} from "react"
import {createPortal} from "react-dom"

export async function send(kind,body={}) {
  const result=await window.webkit.messageHandlers.calix.postMessage({kind,body})
  if(result?.error)throw Error(result.error)
  return result?.data
}
export const leave={current:null}
export const Context=createContext({leave})
export const useCalix=()=>useContext(Context)
export const t=(s,values=[])=>s.replace(/\{(\d+)\}/g,(_,n)=>values[n]??'')
export const locale=()=>"ko-KR"
export const semesterName=name=>name
export const useLanguage=()=>"ko"
export const weekdays=["월","화","수","목","금","토","일"]
export const getCurrentWindow=()=>null
export const dragWindow=()=>{}
export const rpc=(what,params)=>send(what,params)
export const invoke=async (what,value,options={})=>{
  if(what==="export_scholar"){
    const header=options.headers
    const name=new TextDecoder().decode(Uint8Array.from((header["x-name-utf8"]||"").match(/../g)||[],x=>parseInt(x,16)))
    let bytes=""
    for(let i=0;i<value.length;i+=24576)bytes+=btoa(String.fromCharCode(...value.subarray(i,i+24576)))
    return send(what,{name,ext:header["x-extension"],data:bytes})
  }
  return send(what,value)
}
window.calixPrepareExit=async ()=>{
  if(document.querySelector("dialog[open]")){
    document.querySelectorAll("dialog[open]").item(document.querySelectorAll("dialog[open]").length-1).dispatchEvent(new Event("cancel",{cancelable:true}))
    return false
  }
  try{if(leave.current)await leave.current();return true}catch{return false}
}
window.calixFlush=async()=>{if(leave.current)await leave.current()}
window.addEventListener('visibilitychange',()=>{if(document.hidden)window.calixFlush()?.catch(()=>{})})
if(typeof crypto.randomUUID!=="function"){
 Object.defineProperty(crypto,"randomUUID",{value:()=>("10000000-1000-4000-8000-100000000000").replace(/[018]/g,c=>(c^crypto.getRandomValues(new Uint8Array(1))[0]&15>>c/4).toString(16))})
}
if(!navigator.clipboard)Object.defineProperty(navigator,"clipboard",{value:{writeText:text=>send("copy",{text})}})
export const PageHeading=({children})=><header className="page-heading">{children}</header>
export function useDraftExit(close,changed,busy) {
  const [ask,set]=useState(false)
  const cancel=()=>{if(!busy)changed()?set(true):close()}
  return {cancel,beforeClose:cancel,confirmation:ask&&<Modal title="변경 사항을 버릴까요?" onClose={()=>set(false)}><div className="ep-inline"><button onClick={()=>set(false)}>계속 편집</button><button className="danger" onClick={close}>버리기</button></div></Modal>}
}
export function Modal({title,beforeClose,onClose,children,className}){
  const ref=useRef(),quit=useRef()
  quit.current=beforeClose||onClose
  useEffect(()=>{
    const d=ref.current
    d.showModal()
    const back=e=>{e.preventDefault();quit.current?.()}
    d.addEventListener('cancel',back)
    return ()=>{d.removeEventListener('cancel',back);d.close()}
  },[])
  return createPortal(<dialog ref={ref} className={'modal '+(className||"")} aria-label={typeof title==="string"?title:undefined}>
    <header className="sheet-bar"><strong>{title}</strong><button type="button" aria-label="닫기" onClick={()=>quit.current?.()}>×</button></header>
    <div className="modal-body">{children}</div>
    </dialog>,document.body)
}
export function TermEditor({onClose,onSaved}) {
  const {data,add}=useCalix()
  const [year,set]=useState(new Date().getFullYear()), [season,setSeason]=useState("1학기")
  return <Modal title="학기 추가" onClose={onClose}>
    <form onSubmit={e=>{e.preventDefault();const name=(data.mainTerm.startsWith("대학원 ")?"대학원 ":"")+year+"학년도 "+season;add(name);onSaved(name)}}>
      <label>학년도<input min="1900" max="2200" required type="number" value={year} onChange={e=>set(e.target.value)}/></label>
      <label>학기<select value={season} onChange={e=>setSeason(e.target.value)}>{["1학기","여름 계절학기","2학기","겨울 계절학기"].map(x=><option key={x}>{x}</option>)}</select></label>
      <button className="primary">추가</button>
    </form>
  </Modal>
}

window.calixCopy=text=>send("copy",{text})
