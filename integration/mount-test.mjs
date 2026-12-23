import vm from 'node:vm'
import assert from 'node:assert/strict'
import {integrate,uiVersion} from './mount.mjs'
import {readFileSync} from 'node:fs'
const html=readFileSync('r81/Gewerkora-R81-Rollenvergleich.html','utf8')
const fixture=JSON.parse(html.split('const data=')[1].split('\nconst $=')[0])
const script=integrate(process.cwd())
assert(script.includes(uiVersion+' · Testbetrieb'))
assert(!script.includes('R90')&&!script.includes('/*UI_VERSION*/'))
assert(readFileSync('workspace90.js','utf8').includes('Gewerkora · '+uiVersion))
assert(!script.includes('fetch(\'/api\''))
for(const role of Object.keys(fixture)){
 const state=structuredClone(fixture[role])
 state.context={code:'AU-2026-000001',linked:true,steps:{proof:true,report:true},positions:[],candidates:[]}
 state.allowed=state.allowed.filter(a=>!['jobs','member','revoke','invoice','importcase'].includes(a))
 state.visible=state.visible.filter(k=>k!=='members')
 const ids={}
 function node(tag){return {tag,style:{setProperty(){}},dataset:{},children:[],setAttribute(){},add(){},replaceChildren(){this.children=[]},append(...a){this.children.push(...a)},prepend(...a){this.children.unshift(...a)},addEventListener(){},querySelector(){return null},scrollIntoView(){}}}
 const panel=node('panel')
 panel.querySelector=k=>/^(#\w+|nav|#bar h1)$/.test(k)?(ids[k]??=node(k)):null
 let component,called=0
 const ctx={HTMLElement:class{getAttribute(k){return k==='job'?'test':null}attachShadow(){return panel}isConnected=true;style={setProperty(){}}},customElements:{define(name,c){component=c}},AbortController,document:{createElement:node,addEventListener(){}},token:'synthetic',ownerSessionReady:true,profile:{owner:role==='Inhaber',staff_role:role==='Inhaber'?null:role},Option:class{},opsCase:'test',gwProcessCurrent:{steps:[]},fetch:async(url,params)=>{
 assert.equal(url,'/erp-api');assert.equal(JSON.parse(params.body).job,'test');called++
 return {status:200,ok:true,headers:{get:()=>'application/json'},async json(){return {ok:state}}}
 }}
 vm.runInNewContext(script,ctx)
 const saved=ctx.token
 ctx.token=''
 new component().connectedCallback()
 assert.equal(called,0)
 ctx.token=saved
 const instance=new component()
 instance.connectedCallback()
 await new Promise(resolve=>setImmediate(resolve))
 assert.equal(called,1)
 assert.equal(ids['#error'].textContent,'')
 assert(ids.nav.children.length)
 for(const b of ids.nav.children){b.onclick();assert(ids['#view'].children.length>1)}
 instance.disconnectedCallback();assert(instance.controller.signal.aborted)
}
console.log('OK · eingebettete Betriebszentrale · fünf Rollen · Navigation und Sitzungswechsel mit DOM-Testdouble')
