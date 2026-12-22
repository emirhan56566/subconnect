export function smoke(source,rev){
const setup=`
const token="fixture",esc=s=>String(s??'').replaceAll("&","&amp;").replaceAll("<","&lt;").replaceAll('"',"&quot;"),berlinDate=()=>'2026-12-20',opButton=()=>''
const fixture={system:{time:'2026-12-20T08:00:00Z',bytes:1000,backups:[]},marketing:{},ads:[],contacts:[],tasks:[],post:[],docs:[],sources:[],partners:[],offers:[],members:[],cash:[],records:[],hub:{cases:[{id:'j',title:'Malerauftrag',created_at:'2026-12-20T09:00:00Z'}],bills:[]}}
async function rpc29(n,{p_op,p_data}){
 if(p_op==='load')return structuredClone(fixture)
 if(p_op==='save'){fixture.records.push({...p_data,item:'i',ver:1});return {}}
 if(p_op==='admin')return {jobs:['j'],offers:[],rows:[]}
 if(p_op==='list')return [{id:'test',kind:'Termin',detail:{title:'Testtermin',summary:'Aufmaß'},until_day:'2030-01-01'}]
 if(p_op==='customer')return []
 if(p_op==='review'||p_op==='submit_learning'){fixture[p_op]=p_data;return {}}
 if(['queue','learn'].includes(p_op))return [{item:'r',title:'Muster',ver:1,due:'2026-12-30',note:'Test',cents:100}]
 if(p_op==='create'){fixture.records.push({...p_data,item:'p',ver:1,data:{...p_data.data,state:'Offen'}});return {}}
 if(p_op==='finish'){fixture.records.find(x=>x.item==='p').data.state=p_data.state;return {}}
 if(p_op==='health')return {time:fixture.system.time,tables:4}
 if(p_op==='search')return [{title:'Muster',region:'Koblenz',lat:50,lon:7,source_url:'https://example.invalid/'}]
}
`
async function test(){
 const out=document.querySelector('output'),root=document.querySelector('main')
 const wait=()=>new Promise(r=>setTimeout(r,40)),get=s=>{let el=root.querySelector(s);if(!el)throw Error(s);return el}
 const check=(v,t)=>{if(!v)throw Error(t);out.textContent+='\n✓ '+t}
 try{
 for(let w of [390,1180]){
 root.style.width=w+'px';fixture.records=[]
 root.innerHTML='<gw-cockpit></gw-cockpit>';await wait()
 get('[data-cp=sort]').click();await wait()
 get('[data-cp=right]').click();await wait()
 check(get('[data-results]').textContent.includes('Prognose'),w+' px · Layout und Prognose')
 get('[name=ask]').form.requestSubmit();await wait()
 check(get('[data-answer]').textContent.includes('Malerauftrag'),w+' px · Auswertung')
 for(let key of ['road','crm','cases','team','partners','market','docs','money','risk','overview']){
 get('[data-key="'+key+'"]').click();await wait()
 if(key==='cases'){get('[data-cp=proposals]').click();await wait();get('[name=proposalJob]');get('[name=time]')}
 if(key==='market'){
 get('[data-key=watch40]').click();await wait()
 let form=get('[data-type=create40]'),el=form.elements
 el.country.value='DEU';el.term.value='Beton';el.title.value='Testauftrag';el.due.value='2026-12-26';el.note.value='Testbeleg';form.requestSubmit();await wait()
 get('[data-cp=search40]').click();await wait()
 check(get('[data-editor]').textContent.includes('Koblenz'),w+' px · Suchauftrag und Treffer')
 get('[data-cp=close]').click();await wait()
 get('[data-cp=finish40]').click();await wait()
 form=get('[data-type=finish40]');form.elements.state.value='Erledigt';form.elements.proof.value='Erledigt im Test';form.requestSubmit();await wait()
 check(get('[data-results]').textContent.includes('Erledigt'),w+' px · Abschluss mit Nachweis')}
 if(key==='risk'){get('[data-cp=health40]').click();await wait();get('[data-cp=close]').click();await wait()}
 if(!get('[data-results]').textContent||root.scrollWidth>w)throw Error(key+' '+root.scrollWidth+' / '+w)
 }
 check(true,w+' px · Zehn Ansichten ohne Überbreite')
 get('[data-key=road]').click();await wait()
 get('[data-cp=goal][data-key="29.1-0"]').click();await wait()
 let form=get('[data-type=goal]')
 form.elements.note.value='Testfall';form.elements.state.value='Abgenommen';form.elements.proof.value='Dokumentierter Test';form.requestSubmit()
 await wait()
 check(get('[data-results]').textContent.includes('1 / '+planGW.flatMap(g=>g.items).length),w+' px · Abnahme und Fortschritt')
 root.innerHTML='<gw-review40></gw-review40><gw-learning40></gw-learning40>';await wait()
 check(get('gw-review40 form').elements.state.options.length===3&&!!get('gw-learning40 form').elements.proof,w+' px · Mitarbeiterprüfung und Akademie')
 const review=get('gw-review40 form'),learning=get('gw-learning40 form')
 review.elements.state.value='Freigegeben';review.elements.proof.value='Test geprüft';review.requestSubmit(review.querySelector('button'))
 learning.elements.proof.value='Aufgabe gelöst';learning.requestSubmit();await wait()
 check(fixture.review?.state==='Freigegeben'&&fixture.submit_learning?.proof==='Aufgabe gelöst',w+' px · Freigabe und Lernnachweis übermittelt')
 fixture.review=fixture.submit_learning=null
 root.innerHTML='<gw-supplement job="j"></gw-supplement>';await wait()
 get('[data-choice]')
 const topic=get('[name=topic]');topic.value='Bewertung';topic.dispatchEvent(new Event('change',{bubbles:true}));get('[name=stars]')
 check(get('form').elements.topic.options.length===5,w+' px · Testkundenportal')
 }
 out.textContent+='\nAlle Prüfungen erfolgreich.'
 }catch(err){out.textContent+='\nFehler · '+err.message}
 root.remove()
}
return {html:`<!doctype html><html lang="de"><meta charset="utf-8"><meta name="robots" content="noindex,nofollow"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self'; style-src 'unsafe-inline'; form-action 'none'"><meta name="viewport" content="width=device-width,initial-scale=1"><title>Gewerkora · Entwicklungszentrale</title><style>*{box-sizing:border-box}body{font:16px/1.6 system-ui;color:#113c43;background:#f3f7fa;margin:4vw}output{white-space:pre-line}main{position:absolute;left:-5000px}</style><h2>Gewerkora · R55</h2><output>Oberflächentest · lokale Beispiele · ${rev}</output><main inert></main><script src="checks-${rev}.js"></script></html>`,js:setup+'\n;'+source+'\n;('+test.toString()+')()'}
}
