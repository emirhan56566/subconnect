// Self-contained smoke test for the staging build. CSP denies all connections.
export function qa29(source,rev){
const setup=`
const token="fixture",base="",cfg={},esc=s=>String(s??'').replaceAll("&","&amp;").replaceAll("<","&lt;").replaceAll('"',"&quot;"),work27=async()=>[],berlinDate=()=>new Date().toISOString().slice(0,10)
let messages=[],steps=[]
async function fetch(url,opt){
 const d=JSON.parse(opt.body),q=d.p_data
 let out={}
 if(url.endsWith('gw_team_26'))out=d.p_op==='overview'?{actor:'u',people:[{uid:'u',name:'Test',cfg:{finance28:true,mail29:true}}],jobs:[{id:'j',title:'Koblenz',region:'West'}],files:[],assignments:[],queue:[],personal:{}}:{fee28:35000,invoice:{id:'d',number:'TEST',simulation:true},steps:[{ord:27+steps.length,title:'Finanzen',key:'invoice',hash:'abc',right:'direct'}]}
 if(url.endsWith('gw_staff28'))steps.push(d.p_step)
 if(url.endsWith('gw_post29')){
 if(d.p_op==='list')out={messages,files:[]}
 else messages.push({...q,kind:d.p_op,id:String(messages.length+1),created:new Date(),history:[{state:'Eingang',id:1,created:new Date()}]})
 }
 return Response.json(out)
}
`
async function test(){
 const report=document.querySelector('output'),root=document.querySelector('main')
 const wait=()=>new Promise(r=>setTimeout(r,60))
 const get=s=>{let e=root.querySelector(s);if(!e)throw Error('Fehlendes Element '+s);return e}
 const check=(v,t)=>{if(!v)throw Error(t);report.innerText+='\n✓ '+t}
 try{
 for(let w of [390,1180]){
 root.style.width=w+'px';steps=[];messages=[]
 root.innerHTML='<gw-team page="r26_jobs"></gw-team>';await wait()
 get('[data-do=job]').click();await wait()
 for(let n=27;n<=30;n++){
 const f=get('form[data-id="'+n+'"]')
 f.elements.note.value='Testnachweis';f.elements.confirmed.checked=true;f.requestSubmit();await wait()
 }
 check(steps.join(',')==='27,28,29,30',w+' px · Finanzschritte')
 get('gw-post summary').click();get('[data-post=in]').click();await wait()
 const f=get('gw-post form')
 for(const [k,v] of Object.entries({address:'test@example.invalid',ref:'TEST-29',subject:'Fassade',body:'<img src=x>'}))f.elements[k].value=v
 f.elements.confirmed.checked=true;f.requestSubmit();await wait()
 get('[data-post=reply]').click();await wait()
 const reply=get('gw-post form')
 check(!root.querySelector('gw-post img')&&reply.elements.subject.value==='AW: Fassade',w+' px · Posteingang und Textdarstellung')
 reply.elements.confirmed.checked=true;reply.requestSubmit();await wait()
 check(messages[1].parent==='1',w+' px · Antwortzuordnung')
 check(root.scrollWidth<=w,w+' px · Seitenbreite')
 }
 report.innerText+='\nAlle Prüfungen erfolgreich.'
 }catch(e){report.innerText+='\nFehler · '+e.message}
 root.remove()
}
return {html:`<!doctype html><html lang="de"><meta charset="utf-8"><meta name="robots" content="noindex,nofollow"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; form-action 'none'"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Gewerkora · Oberflächentest</title><style>*{box-sizing:border-box}body{font:16px/1.6 system-ui;color:#113c43;background:#f3f7fa;margin:4vw}output{white-space:pre-line}main{position:absolute;left:-5000px}</style><h2>Gewerkora · R29</h2><output>Oberflächentest mit lokalen Testdaten · ${rev}</output><main inert></main><script src="qa-${rev}.js"></script></html>`,js:setup+'\n;'+source+'\n;('+test.toString()+')()'}
}
