import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {JSDOM} from 'jsdom'
const {window:w}=new JSDOM('<body><button data-start520>Gewerkora Live</button></body>',{url:'https://gewerkora-staging.onrender.com/live.html',runScripts:'outside-only',pretendToBeVisual:true})
const d=w.document,q=s=>d.querySelector('#occ656 '+s),qa=s=>[...d.querySelectorAll('#occ656 '+s)],pause=ms=>new Promise(r=>setTimeout(r,ms))
const wait=async(f)=>{for(let i=0;i<80;i++){if(f())return;await pause(50)}throw Error('timeout')}
w.HTMLDialogElement.prototype.showModal=function(){this.open=true}
w.matchMedia=()=>({matches:false})
w.Response=Response
w.AbortController=AbortController
w.scrollIntoView=()=>{}
w.owner350=()=>w.profile?.owner===true
w.profile={owner:true};w.ownerIdleExpired=()=>false;w.base='https://test.example';w.cfg={publishableKey:'fixture-public'};w.token='fixture-token'
w.gwSidebarMobileOpen=false;w.gwSidebarSync=()=>{};w.events350={}
w.WebSocket=class{constructor(){w.ws=this;this.readyState=1;setTimeout(()=>this.onopen?.(),5)}send(raw){const x=JSON.parse(raw);if(x.event==='phx_join'){this.private=x.payload.config.private;this.topic=x.topic;setTimeout(()=>this.onmessage({data:JSON.stringify({topic:x.topic,event:'phx_reply',payload:{status:'ok'},ref:x.ref})}),5)}}close(){this.readyState=3;this.onclose?.()}}
let deny=false,version=1
const ts=i=>new Date(Date.now()-10000*i).toISOString()
const job='00000000-0000-4000-8000-000000000033'
const event=(id,trace,area,label,state,detail={},code='',person='System')=>({id,trace,ts:ts(3),area,label,state,detail,code,person,mode:'test',source:'ERP',job})
let events=[event('1','case/1','order','Anfrage eingegangen','recorded',{},'AN-1','Anna Test'),event('2','case/1','order','Kontakt <script> geprüft','recorded',{},'AU-1','Anna Test'),event('3','wf/1','auto','Aufgabe erstellt','waiting',{rule:'Anfrage prüfen',effect:'task',task:'Task-347'},'AU-1'),event('4','settings/1','settings','Regel geändert','done',{before:{revision:1},after:{revision:2}}),event('5','cron/1','system','Zeitplan fehlgeschlagen','error',{http_status:503})]
w.fetch=async (url,o)=>{
 if(url.endsWith('gw_occ656')){
  if(deny)return new Response('{}',{status:403})
  const unchanged=JSON.parse(o.body).known===String(version)
  return new Response(JSON.stringify({version:String(version),server:new Date().toISOString(),staging:true,topic:'gw520:test',unchanged,events:unchanged?undefined:events,summary:{rules350:21,rules640:0,cron_enabled:25,cron_registered:25,cron_running:0,workflow_open:16,workflow_escalated:4},services:[]}))
 }
 return new Response(JSON.stringify({server:new Date().toISOString(),sources:[{source:'GitHub',state:'connected',detail:'fixture'},{source:'Render',state:'unconfigured',detail:'Nicht konfiguriert'}],events:[{...event('dev','dev/1','development','CI-Lauf gestartet','running'),mode:'external',source:'GitHub',person:'GitHub',code:'abcdef12'}]}))
}
w.eval(read('integration/stream520.js','utf8')+'\n'+read('integration/occ656.js','utf8')+'\n'+read('integration/live520.js','utf8')+'\nwindow.openOCC=startOcc656;window.csv=occCSV656;')
const click=(k,v)=>q('[data-occ="'+k+'"]'+(v?'[data-value="'+v+'"]':'')).click()
const change=(s,v)=>{q(s).value=v;q(s).dispatchEvent(new w.Event('change',{bubbles:true}))}
try{
 d.querySelector('[data-start520]').click()
 await wait(()=>q('.occ-traces')?.textContent.includes('CI-Lauf gestartet')&&q('output').dataset.state==='push')
 assert.equal(w.ws.private,true)
 assert.equal(qa('.occ-trace').length,5)
 assert.equal(qa('.pulse').length,0)
 assert(q('.occ-traces').textContent.includes('Kontakt <script> geprüft'));assert.equal(qa('script').length,0)
 click('trace','wf/1');click('tab','data');assert(q('.occ-detail').textContent.includes('Task-347'))
 click('tab','rules');assert(q('.occ-detail').textContent.includes('Anfrage prüfen'))
 click('trace','settings/1');click('tab','data');assert(q('.occ-detail').textContent.includes('Revision: 1'));assert(q('.occ-detail').textContent.includes('Revision: 2'))
 change('#occ-area','development');assert.equal(qa('.occ-trace').length,1);change('#occ-area','')
 change('#occ-status','error');assert.equal(qa('.occ-trace').length,1);click('reset')
 change('#occ-q','AU-1');assert.equal(qa('.occ-trace').length,2);click('reset')
 events=[{...event('6','settings/1','settings','Einstellung gespeichert','done'),ts:new Date().toISOString()},...events];version++
 click('reload');await wait(()=>qa('.occ-trace.pulse').length>0)
 click('reload');await wait(()=>qa('.occ-trace.pulse').length===0)
 click('tv');assert(!q('.occ-traces').textContent.includes('Anna Test'));assert(!q('.occ-table').textContent.includes('AU-1'));assert(!q('.occ-detail').textContent.includes('Task-347'));assert(!q('.occ-traces').textContent.includes('abcdef12'))
 click('tv');click('replay');assert(!q('.occ-replay').hidden);click('play-next');click('play-end');assert(q('.occ-replay').hidden)
 assert(w.csv([{...events[0],label:'=1+1'}]).includes("'=1+1"))
 deny=true;click('reload');await wait(()=>d.querySelector('#occ656').textContent.includes('Sitzung gesperrt'))
 assert.equal(qa('.occ-trace').length,0)
 q('button').click();w.profile={owner:false};w.openOCC();assert(!d.querySelector('#occ656'))
 console.log('PASS R656 DOM · owner entry, private channel, independent traces, external data, four tabs, search/filter, redaction, event-only pulse, replay, CSV and access revocation')
}finally{w.close()}
