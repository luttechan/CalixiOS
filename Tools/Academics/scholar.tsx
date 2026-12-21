import React from 'react'
import {createRoot} from 'react-dom/client'
import {send} from './vesper'
import Shell from '../src/scholar/main'
import "katex/dist/katex.min.css"
import '../src/scholar/style.css'
import './scholar.css'
document.body.classList.add("vesper-scholar")
createRoot(document.getElementById('root')).render(<Shell closeDesk={()=>send("dismiss")}/>)
