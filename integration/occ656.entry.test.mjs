import assert from 'node:assert/strict'
import {JSDOM, VirtualConsole} from 'jsdom'
import {readFileSync as read} from 'node:fs'
// Run after a local staging build; no authenticated account, calls or state mutation.
const html=read('staging-public/r656-online.html','utf8').replace(/<script[\s\S]*?<\/script>/g,'')
for(const route of ['/r656-online.html','/live.html','/r520-online.html','/r650-online.html']){
 const vc=new VirtualConsole(),errs=[];vc.on('jsdomError',e=>errs.push(e.message))
 const {window:w}=new JSDOM(html,{url:'https://gewerkora-staging.onrender.com'+route,runScripts:'outside-only',pretendToBeVisual:true,virtualConsole:vc})
 w.matchMedia=()=>({matches:false,addEventListener(){},removeEventListener(){},addListener(){},removeListener(){}})
 w.fetch=async()=>new Response('{}',{status:401});w.Response=Response;w.AbortController=AbortController
 w.scrollTo=()=>{};w.HTMLDialogElement.prototype.showModal=function(){this.open=true}
 try{
  w.eval(read('staging-public/marketplace-staging-config.js','utf8')+'\n'+read('staging-public/marketplace-staging.js','utf8'))
  await new Promise(r=>setTimeout(r,200))
  const d=w.document
  assert(d.querySelector('[data-form=login]'),route+' must require login')
  assert(!d.querySelector('#occ656,#gw-sidebar,#board140'),route+' must not expose internal UI')
  assert.equal(errs.length,0)
 }finally{w.close()}
}
console.log('PASS R656 assembled entries · R656, Live, R520 and legacy R650 require login and do not render internal UI unauthenticated')
