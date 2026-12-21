import React,{useState,useEffect} from 'react'
import {createRoot} from 'react-dom/client'
import {send,Context,leave} from './vesper'
import {EnrollmentPage} from '../src/EnrollmentPage'
import '../src/bufs.css'
import './plans.css'

function Enrollment(){
  const [data,set]=useState(null),[msg,say]=useState(''),[failure,setFailure]=useState(false)
  async function refresh(){const s=await send('context');set(s)}
  useEffect(()=>{refresh().catch(()=>setFailure(true))},[])
  useEffect(()=>{if(!msg)return;const timer=setTimeout(()=>say(''),3600);return()=>clearTimeout(timer)},[msg])
  if(!data)return <div role="status">{failure?'학기 정보를 열지 못했습니다.':'시간표 불러오는 중'}</div>
  const add=name=>set(x=>x.timetableTerms.some(t=>t.name===name)?x:{...x,timetableTerms:[...x.timetableTerms,{name}]})
  return <Context.Provider value={{data,refresh,notify:say,leave,add}}>
    <EnrollmentPage initial={data.mainTerm} onClose={semester=>send('dismiss',{semester})}/>
    {msg&&<div className="toast" role="status">{msg}</div>}
  </Context.Provider>
}
createRoot(document.getElementById("root")).render(<Enrollment/>)
