// R281–350 • owner-only workflow controls. Browser never executes scheduled actions.
const help350={
 stale:'Die Ausgangslage hat sich geändert. Bitte die Akte öffnen und den aktuellen Stand prüfen.',
 session:'Die Inhabersitzung oder der Testbetrieb ist nicht aktiv. Bitte neu anmelden.',
 stopped:'Der zentrale Stopp ist aktiv. In der Workflow-Zentrale nach Prüfung wieder starten.',
 config:'Eingaben prüfen. Berichte haben feste Zeitfenster. Aufgaben benötigen einen eindeutigen Auftragsbezug.',
 conflict:'Der Eintrag wurde inzwischen geändert. Aktualisieren und den Stand prüfen.',
 reason:'Bitte einen Grund mit 4 bis 300 Zeichen angeben.',
 confirm:'Die Bestätigung fehlt. Aktion erneut prüfen.',
 job:'Die zugehörige Akte ist nicht mehr verfügbar. Daten aktualisieren.',
 limit:'Maximal 100 Regeln. Bitte eine pausierte Regel bearbeiten.'}
for(const [k,v] of Object.entries(help350))gwFix('R350 '+k,'Workflow konnte nicht ausgeführt werden.',v)
const effect350={notice:'Hinweis',review:'Prüfauftrag',draft:'Textentwurf',task:'Aufgabe in der Akte',report:'Bericht'}
const events350={run:'Manueller Lauf',scheduled:'Zeitplan',created:'Eintrag erstellt',error:'Fehler',engine_error:'Lauf abgebrochen',save:'Regel gespeichert',toggle:'Status geändert',stop:'Not-Aus',resume:'Betrieb fortgesetzt',resolved:'Auslöser entfallen',escalated:'An Inhaber eskaliert',edit:'Entwurf aktualisiert',approve:'Intern geprüft',dismiss:'Zurückgewiesen',retry:'Erneut ausgeführt'}
const tabs350={home:'Übersicht',inbox:'Freigaben',rules:'Workflows',templates:'Vorlagen',edit:'Erstellen',schedule:'Zeitplan',errors:'Fehler',log:'Protokoll',archive:'Archiv'}
const priority350={normal:'Normal',high:'Hoch',urgent:'Dringend'}
const dateTime350=s=>s?new Date(s).toLocaleString('de-DE',{timeZone:'Europe/Berlin',dateStyle:'short',timeStyle:'short'}):'Noch kein Lauf'
const owner350=()=>!!(profile?.owner&&!profile.staff_role&&ownerSessionReady&&gwWorkspace())
const shortcut350=()=>owner350()?'<button type="button" data-open350 aria-haspopup="dialog">Workflows</button>':''
const link350=()=>owner350()?'<div class="f100-row"><button type="button" data-open350 aria-haspopup="dialog">Workflow-Zentrale öffnen</button></div>':''
function workflowMatch350(value){
 const q=value.trim().toLocaleLowerCase('de').replace(/[\s-]/g,'')
 return !!q&&owner350()&&['workflows','workflowzentrale','automatisierung','automationen','arbeitsabläufe'].some(s=>s.includes(q))
}
// Only consume the bookmark once, after the normal owner login and second factor.
let pending350=location.pathname==='/workflows.html'
function landing350(){
 if(!pending350||!owner350())return
 pending350=false
 queueMicrotask(()=>start350())
}
document.addEventListener('click',e=>{
 if(!e.target.closest('[data-open350]')||!owner350())return
 if(gwSidebarMobileOpen){gwSidebarMobileOpen=false;gwSidebarSync()}
 start350()
})
function start350(initial='home'){
 if(!owner350()||document.getElementById('auto350'))return
 const el=document.createElement('dialog'),h=h220
 const button=(k,label,id='',cls='')=>'<button type="button" class="'+cls+'" data-wf="'+k+'" data-wid="'+h(id)+'">'+h(label)+'</button>'
 const badge=(s,c='')=>'<span class="tag350 '+c+'">'+h(s)+'</span>'
 const date=s=>s?new Date(s+'T12:00Z').toLocaleDateString('de-DE'):'–'
 el.id='auto350';el.setAttribute('aria-labelledby','title350')
 el.innerHTML='<header><b id="title350">Workflow-Zentrale · R670</b>'+(typeof link600==='function'?link600('rules'):'')+shortcut390('flows','Team-Verteilung')+button('reload','Aktualisieren','','light350')+button('exit','Schließen','','light350')+'</header><aside></aside><nav aria-label="Workflow-Bereiche"></nav><output role="status"></output><main><span data-loading660>Regeln und Prüfaufträge werden geladen …</span></main>'
 document.body.append(el);el.showModal()
 const $=s=>el.querySelector(s),root=$('main'),nav=$('nav'),hint=$('output')
 let d,page=initial,edit=null,dirty=false,working=false,filter='',area='',search='',archive=[],more=false
 const rpc=(op,p={})=>request220('gw_auto350',{op,p})
 const write=(op,p={})=>rpc(op,{...p,confirm:'yes'})
 const template=k=>d.templates.find(t=>t.trigger_key===k)
 const pending=()=>d.items.filter(x=>x.state==='open')
 const issues=()=>d.items.filter(x=>x.state==='error')
 const sorted=items=>items.slice().sort((x,y)=>Number(!!y.escalated)-Number(!!x.escalated)||['urgent','high','normal'].indexOf(x.priority)-['urgent','high','normal'].indexOf(y.priority)||x.due_on.localeCompare(y.due_on))
 const guard=()=>!dirty||confirm('Ungespeicherte Eingaben verwerfen?')
 const heading=(t,n='')=>'<h3>'+h(t)+(n===''?'':' · '+n)+'</h3>'
 const field=(k,l,v='',type='text',extra='')=>input220(k,l,type,'value="'+h(v)+'" '+extra)
 const choose=(k,l,o,v)=>'<label>'+h(l)+'<select name="'+k+'">'+Object.entries(o).map(([id,t])=>'<option value="'+h(id)+'" '+(id===v?'selected':'')+'>'+h(t)+'</option>').join('')+'</select></label>'
 const empty=t=>'<p class="empty350">'+h(t)+'</p>'
 const info=msg=>{hint.textContent=msg;if(msg)hint.scrollIntoView({block:'nearest'})}
 const ask=()=>{const reason=prompt('Grund eingeben · 4 bis 300 Zeichen');if(reason===null)return null;check220(reason.trim().length>=4&&reason.length<=300,help350.reason);return reason}
 el.oncancel=e=>{if(working||!guard())e.preventDefault()}
 el.onclose=()=>el.remove()
 async function safe(fn){
  if(working)return
  working=true;el.setAttribute('aria-busy','true');hint.textContent=''
  try{await fn()}catch(err){
   const pendingView=root.querySelector('[data-loading660]')
   if(pendingView)pendingView.textContent='Mit „Aktualisieren“ erneut versuchen.'
   info(err.local220?err.message:gwFixes.get(err.message)?.join(' ')||'Kein bestätigtes Ergebnis. Inhabersitzung prüfen und den Stand aktualisieren.')
  }finally{working=false;el.removeAttribute('aria-busy')}
 }
 async function load(msg=''){
  const res=await rpc('read')
  if(!el.isConnected)return
  check220(res?.test_only&&Array.isArray(res.rules)&&Array.isArray(res.items),'Workflow-Daten nicht verfügbar. Sitzung prüfen.')
  d=res;dirty=false
  if(page==='archive')await history(false)
  if(page==='edit'&&!edit)edit=fromTemplate('reply')
  draw();info(msg)
 }
 async function history(append){
  const res=await rpc('archive',append?{before:archive.at(-1)?.id}:{})
  archive=append?archive.concat(res.rows):res.rows;more=res.rows.length===80
 }
 function fromTemplate(k){
  const t=template(k)
  return {...t,priority:'normal',scope:'all',due_days:0,escalate_h:t.effect==='report'?0:48,max_day:12}
 }
 async function go(next,opt=''){
  if(next==='archive')await history(false)
  page=next;filter=opt;search='';area='';dirty=false
  if(next==='edit')edit=typeof opt==='object'?{...opt}:fromTemplate(opt||'reply')
  draw()
 }
 function metric(t,n,next,limit='',tone=''){
  return '<button class="metric350 '+tone+'" type="button" data-wf="metric" data-wid="'+next+'|'+limit+'"><span>'+h(t)+'</span><strong>'+n+'</strong></button>'
 }
 function dashboard(){
  const q=pending(),active=d.rules.filter(r=>r.enabled).length,flagged=q.filter(t=>t.escalated)
  const groups=new Map()
  for(const x of q){const k=x.trigger_key;groups.set(k,(groups.get(k)||0)+1)}
  const counts=[...groups].sort((a,b)=>b[1]-a[1])
  return '<div class="toolbar350">'+heading('Arbeitsstand')+button('new','+ Workflow erstellen')+(!d.switch.stopped?button('run','Jetzt ausführen','','light350'):'')+'</div>'+
   '<div class="tiles350">'+metric('Offene Einträge',q.length,'inbox')+metric('Zur internen Prüfung',q.filter(t=>['review','draft'].includes(t.effect)).length,'inbox','review')+metric('Eskaliert',flagged.length,'inbox','raised',flagged.length?'orange350':'')+metric('Fehler',issues().length,'errors','',issues().length?'red350':'')+metric('Heute erstellt',sum280(d.rules,r=>r.done_today),'log')+metric('Regeln aktiv',active,'rules','active')+'</div>'+
   '<div class="split350"><section>'+heading('Nach Auslöser')+
   (counts.map(([k,n])=>'<button type="button" class="signal350" data-wf="metric" data-wid="inbox|'+k+'"><span>'+h(template(k).title)+'</span><strong>'+n+' ›</strong></button>').join('')||empty('Keine offenen Hinweise.'))+
   '</section><section>'+heading('Zuerst prüfen')+(sorted(q).slice(0,4).map(t=>card(t,true)).join('')||empty('Keine offenen Vorgänge.'))+'</section></div>'+
   heading('Zeitsteuerung')+'<p>Letzter erfolgreicher Lauf · '+dateTime350(d.switch.last_tick)+' · Ortszeit Berlin</p>'+button('page','Zeitplan und Pausen','schedule','light350')+button('page','Testsimulation öffnen','edit','light350')
 }
 function detail(v){
  const lines=[]
  for(const [k,l] of Object.entries({gross:'Provision brutto',balance:'Saldo',min:'Minimum',max:'Maximum',spread:'Preisspanne',budget:'Planbudget',spent:'Erfasste Ausgaben',cash:'Testzahlungen abzüglich Rückzahlungen'}))if(v[k]!=null)lines.push(l+' · '+f100Money(Number(v[k])))
  for(const [k,l] of Object.entries({person:'In der Akte zugeordnet',count:'Angebote',pending:'Offene Antworten',level:'Mahnstufe',intakes:'Anfragen im Zeitraum',tasks:'Offene Aufgaben bei Erstellung'}))if(v[k]!=null)lines.push(l+' · '+v[k])
  for(const [k,l] of Object.entries({due:'Zahlungsziel',deadline:'Abgabe',expires:'Gültig bis'}))if(v[k])lines.push(l+' · '+date(v[k]))
  if(v.start)lines.unshift(date(v.start)+' bis '+date(v.end))
  return (lines.length?'<p>'+lines.map(h).join('<br>')+'</p>':'')+(v.channels?table220([['Werbekanal','Kosten','Anfragen','Je Anfrage'],...v.channels.map(x=>[x.channel,f100Money(x.spent),x.leads,x.cpl==null?'–':f100Money(x.cpl)])]):'')
 }
 function card(t,compact=false,archived=false){
  const v=t.info||{},error=t.state==='error'
  const state={approved:'Intern geprüft',resolved:'Auslöser entfallen',dismissed:'Zurückgewiesen'}[t.state]
  const lead='<div class="row350">'+badge(effect350[t.effect])+(state?badge(state,'ok350'):error?badge('Fehler','bad350'):t.escalated?badge('Eskaliert','bad350'):badge(priority350[t.priority],t.priority==='urgent'?'bad350':'ok350'))+'</div>'+
   '<h4>'+h(t.title)+'</h4><small>'+h([v.label,v.object].filter(Boolean).join(' · '))+'</small>'
  if(compact)return '<article>'+lead+button('focus','Ansehen',t.id,'light350')+'</article>'
  const actions=t.job?button('case','Akte öffnen',t.id,'light350'):t.trigger_key==='certificate'?button('legacy','Fachbetriebe','companies','light350'):t.trigger_key==='deadline'?button('legacy','Ausschreibungen','erp_tenders55','light350'):['marketing','budget'].includes(t.trigger_key)?button('legacy','Marketing','erp_marketing','light350'):''
  const editable=!archived&&!d.switch.stopped
  const transfer=t.state==='approved'&&!d.switch.stopped?(t.trigger_key==='mail'&&t.effect==='draft'?button('transfer','Im Posteingang übernehmen',t.id):t.trigger_key==='invoice'?button('transfer','Rechnungsentwurf anlegen',t.id):''):''
  return '<article id="item350-'+t.id+'">'+lead+'<p class="msg350">'+h(t.note)+'</p>'+detail(v)+
   '<small>Nr. '+t.id+' · Erstellt '+dateTime350(t.created)+' · Fällig '+date(t.due_on)+'</small>'+
   (t.task?'<p>Mit einer Aufgabe in der Akte verknüpft. Die interne Prüfung schließt diese Aufgabe nicht ab.</p>':'')+
   (error?'<p>Die Ausführung ist fehlgeschlagen. Prüfe Akte, Status und Protokoll vor einem erneuten Versuch.</p>':'')+
   (editable&&t.effect==='draft'&&!error?'<details><summary>Entwurf bearbeiten</summary><form data-draft="'+t.id+'"><label>Interner Text<textarea name="note" minlength="3" maxlength="2000" required>'+h(t.note)+'</textarea></label><button>Entwurf speichern</button></form></details>':'')+
   '<div class="row350">'+actions+transfer+(v.bill?button('bill','Rechnung öffnen',t.id,'light350'):'')+
   (editable?button(error?'retry':'approve',error?'Erneut versuchen':['review','draft'].includes(t.effect)?'Intern freigeben':'Als geprüft ablegen',t.id)+button('dismiss','Zurückweisen',t.id,'light350'):'')+'</div></article>'
 }
 function list(){
  const q=page==='archive'?archive:page==='errors'?issues():sorted(pending())
  let body=''
  if(page==='inbox')body+=choose('filter','Anzeigen',{'':'Alle offenen Einträge',review:'Prüfaufträge und Entwürfe',raised:'Eskaliert',reports:'Berichte',...Object.fromEntries(d.templates.map(t=>[t.trigger_key,t.title]))},filter)
  const matches=q.filter(x=>!filter||filter==='review'&&['review','draft'].includes(x.effect)||filter==='raised'&&x.escalated||filter==='reports'&&x.effect==='report'||x.trigger_key===filter)
  if(page==='errors'){
   const failures=d.history.filter(t=>t.op==='engine_error')
   if(failures.length)body+='<aside>Letzter abgebrochener Lauf · '+dateTime350(failures[0].at)+' · '+h(failures[0].data.code)+'. Protokoll und letzten erfolgreichen Lauf prüfen.</aside>'
  }
  return heading(page==='inbox'?'Freigaben und Hinweise':tabs350[page],matches.length)+body+
   (page==='inbox'?'<p>Interne Freigaben archivieren den Prüfauftrag. Versand, Vergabe, Zahlung und Rechnungsfreigabe bleiben getrennte Schritte.</p>':'')+
   '<div class="cards350">'+(matches.map(x=>card(x,false,page==='archive')).join('')||empty('Keine passenden Einträge.'))+'</div>'+
   (page==='archive'&&more?button('more','Ältere Einträge laden'):'')
 }
 function ruleList(){
  const active=page==='rules',rows=active?d.rules:d.templates
  const areas=Object.fromEntries(d.templates.map(t=>[t.area,t.area]))
  const matches=rows.filter(r=>(!area||template(r.trigger_key).area===area)&&(!active||!filter||(filter==='active'?r.enabled:!r.enabled)))
  return '<div class="toolbar350">'+heading(active?'Workflows':'Vorlagen',matches.length)+button('new','+ Workflow erstellen')+'</div><div class="form350">'+choose('area','Bereich',{'':'Alle Bereiche',...areas},area)+(active?choose('filter','Status',{'':'Alle',active:'Aktiv',paused:'Pausiert'},filter):'')+field('search','Suche',search,'search')+'</div><div class="cards350">'+
   matches.map(r=>{
    const t=template(r.trigger_key)
    return '<article data-search350="'+h([r.title,t.condition_text,t.area].join(' ').toLowerCase())+'"><div class="row350">'+badge(t.area)+(active?badge(r.enabled?'Aktiv':'Pausiert',r.enabled?'ok350':''):'')+'</div><h4>'+h(r.title)+'</h4><p>'+h(t.condition_text)+'</p><p>'+h(effect350[r.effect])+' · '+(r.delay_h?r.delay_h+' Std. Wartezeit':'Ohne Wartezeit')+'</p>'+
    (active?'<small>'+r.runs+' Einträge · Heute '+r.done_today+' von '+r.max_day+' · Revision '+r.rev+'</small><div class="row350">'+button('modify','Bearbeiten',r.id,'light350')+button('simulate','Testlauf',r.id,'light350')+(!d.switch.stopped||r.enabled?button('toggle',r.enabled?'Pausieren':'Aktivieren',r.id):'')+'</div>':button('create','Als Vorlage verwenden',t.trigger_key))+'</article>'
   }).join('')+'</div>'
 }
 function editor(){
  const t=template(edit.trigger_key),fixed=t.effect==='report',effects={...effect350}
  if(fixed)for(const k of ['task','review','notice','draft'])delete effects[k]
  else delete effects.report
  if(['late','certificate','budget','deadline'].includes(t.trigger_key))delete effects.task
  const num=(k,l,max,min=0)=>field(k,l,edit[k],'number','required min="'+min+'" max="'+max+'"')
  return heading(edit.id?'Workflow bearbeiten':'Workflow erstellen')+
   '<form data-editor350>'+field('title','Bezeichnung',edit.title,'text','required minlength="3" maxlength="90"')+
   '<h4>1 · Wenn</h4>'+(edit.id?'<p>'+h(t.title)+'</p>':choose('trigger_key','Auslöser',Object.fromEntries(d.templates.map(t=>[t.trigger_key,t.area+' · '+t.title])),edit.trigger_key))+
   '<aside>'+h(t.condition_text)+'</aside><div class="form350">'+choose('scope','Gültig für',fixed||['certificate','budget'].includes(t.trigger_key)?{all:'Alle'}:{all:'Alle passenden Akten',inquiry:'Anfragen',order:'Aufträge',sos:'SOS'},edit.scope)+
   (fixed?'':num('delay_h','Wartezeit in Stunden',2160))+'</div><h4>2 · Dann</h4><div class="form350">'+choose('effect','Interne Aktion',effects,edit.effect)+choose('priority','Priorität',priority350,edit.priority)+'</div>'+
   '<label>Text · {Fall} und {Objekt} werden automatisch ersetzt<textarea name="message" minlength="3" maxlength="1000" required>'+h(edit.message)+'</textarea></label>'+
   '<h4>3 · Fristen und Grenzen</h4><div class="form350">'+num('due_days','Fällig nach Tagen',90)+(fixed?'':num('escalate_h','Eskalation nach Stunden · 0 aus',2160))+num('max_day','Maximal pro Tag',50,1)+'</div>'+
   '<p>Eskalationen werden im Inhaberbereich hervorgehoben. Entfällt der Auslöser, wird der offene Hinweis archiviert. Bereits angelegte Aufgaben bleiben in der Akte.</p>'+
   '<div class="row350">'+button('preview','Testlauf ohne Speichern','','light350')+'<button type="submit">Pausiert speichern</button></div></form><section id="preview350"></section>'
 }
 async function preview(form){
  if(!form.reportValidity())return
  const r={...edit,...Object.fromEntries(new FormData(form))}
  const result=await rpc('preview',r)
  if(!el.isConnected)return
  const box=$('#preview350')
  box.innerHTML=heading('Testsimulation')+'<aside>Keine Änderungen · '+result.total+' passende Auslöser · '+result.ready+' jetzt fällig und neu · Tageskontingent noch '+result.left+'</aside>'+
   '<p>Die Vorschau zeigt höchstens 25 Treffer. Pausen und die gemeinsame Obergrenze gelten für den tatsächlichen Lauf.</p>'+
   (result.rows.map(x=>'<article>'+badge(x.used?'Bereits erfasst':x.ready?'Bereit':'Wartet')+' <small>'+dateTime350(x.when)+'</small><h4>'+h([x.info.label,x.info.object].filter(Boolean).join(' · ')||r.title)+'</h4><p>'+h(effect350[r.effect])+' · '+h(x.note)+'</p>'+detail(x.info)+'</article>').join('')||empty('Derzeit keine passenden Vorgänge.'))
  box.scrollIntoView({block:'start'})
 }
 function schedule(){
  return heading('Interner Zeitplan')+
   '<article><b>'+(!d.scheduler?'Zeitplan fehlt':d.switch.stopped?'Angehalten':'Alle 10 Minuten')+'</b><p>Berlin · Letzter erfolgreicher Lauf '+dateTime350(d.switch.last_tick)+'</p><p>Höchstens 25 neue Einträge je Lauf und 100 pro Kalendertag, zusätzlich zum Limit je Regel. Tagesberichte ab 07 Uhr, Wochenberichte ab Montag 07 Uhr. Pro Zeitraum entsteht höchstens ein Bericht je Regel.</p>'+
   (d.switch.stopped?'':button('run','Jetzt ausführen'))+button('power',d.switch.stopped?'Wieder starten':'Zentraler Not-Aus','',d.switch.stopped?'':'stop350')+
   '<p>Der Stopp blockiert neue Läufe und Bearbeitungen der Warteschlange sowie den Start der beiden älteren Regelwerke. Unabhängige Systemdienste und manuelle Fallbearbeitung laufen weiter.</p>'+
   (d.switch.reason?'<p>Letzter Grund · '+h(d.switch.reason)+'</p>':'')+'</article>'+
   heading('Einzelne Regeln')+button('metric','Aktive Workflows','rules|active','light350')+button('metric','Pausierte Workflows','rules|paused','light350')+
   heading('Bisherige Abläufe')+'<p>Diese Regeln laufen nach ihren bisherigen Zeitplänen. Konfigurationen bleiben erhalten.</p>'+
   button('legacy','Arbeitsautomatisierung · '+d.legacy.rules+' aktiviert','erp_automation','light350')+button('legacy','Aufgabenvorlagen · '+d.legacy.plans+' aktiviert','erp_workflows','light350')
 }
 function log(){
  return heading('Letzte 120 Ereignisse')+table220([['Zeit · Berlin','Aktion','Regel','Eintrag','Auslöser','Details'],...d.history.map(e=>{
   const v=e.data||{}
   return [dateTime350(e.at),events350[e.op]||e.op,d.rules.find(r=>r.id===e.rule_id)?.title||'–',e.item||'–',e.actor?'Inhaber':'Zeitplan',v.reason||v.code||(v.created!=null?v.created+' neu · '+v.resolved+' entfallen · '+v.escalated+' eskaliert · '+v.errors+' Fehler':v.enabled!=null?'V'+v.revision+' · '+(v.enabled?'Aktiv':'Pausiert'):effect350[v.effect]||'–')]
  })])
 }
 function draw(){
  if(!el.isConnected)return
  $('aside').innerHTML='<div class="toolbar350"><span>'+badge(d.switch.stopped?'Angehalten':d.scheduler?'Zeitplan aktiv':'Zeitplan prüfen',d.switch.stopped||!d.scheduler?'bad350':'ok350')+' Testbetrieb · Keine externen Aktionen</span>'+button('power',d.switch.stopped?'Wieder starten':'Not-Aus','',d.switch.stopped?'':'stop350')+'</div>'
  nav.innerHTML=Object.entries(tabs350).map(([k,l])=>button('page',l+(k==='inbox'?' · '+pending().length:k==='errors'?' · '+issues().length:''),k)).join('')
  nav.querySelector('[data-wid="'+page+'"]').setAttribute('aria-current','page')
  root.innerHTML=({home:dashboard,rules:ruleList,templates:ruleList,edit:editor,inbox:list,schedule,log,errors:list,archive:list})[page]()
  el.scrollTop=0;dirty=false
  if(search)searchCards()
 }
 function searchCards(){
  for(const a of el.querySelectorAll('[data-search350]'))a.hidden=!a.dataset.search350.includes(search.toLowerCase().trim())
 }
 el.oninput=e=>{
  if(e.target.name==='search'){search=e.target.value;searchCards();return}
  if(e.target.closest('form')){
   dirty=true
   if($('#preview350'))$('#preview350').innerHTML=''
  }
 }
 el.onchange=e=>{
  const {name,value}=e.target
  if(name==='trigger_key'){edit=fromTemplate(value);draw()}
  if(name==='filter'){if(!guard()){e.target.value=filter;return}filter=value;draw()}
  if(name==='area'){area=value;draw()}
 }
 el.onsubmit=e=>{
  e.preventDefault()
  const form=e.target,v=Object.fromEntries(new FormData(form))
  safe(async()=>{
   if(form.hasAttribute('data-editor350')){
    if(edit.enabled&&!confirm('Beim Speichern wird diese Regel pausiert. Fortfahren?'))return
    const saved=await write('save',{...edit,...v})
    check220(saved?.saved==='save','Speicherung nicht bestätigt.')
    page='rules';filter='paused';area='';search='';edit=null
    return load('Pausiert gespeichert. Bitte Testlauf prüfen und anschließend aktivieren.')
   }
   if(form.dataset.draft){
    const t=d.items.find(x=>x.id===Number(form.dataset.draft))
    await write('edit',{id:t.id,rev:t.rev,note:v.note});return load('Entwurf aktualisiert. Kein Versand.')
   }
  })
 }
 el.onclick=e=>{
  const b=e.target.closest('button[data-wf]')
  if(!b)return
  const {wf:k,wid:id}=b.dataset
  safe(async()=>{
   if(k==='preview')return preview($('form[data-editor350]'))
   if(k!=='power'&&!guard())return
   if(k==='exit')return el.close()
   if(k==='reload'){if(page==='edit')edit=null;return load('Aktualisiert')}
   if(k==='page')return go(id)
   if(k==='metric')return go(...id.split('|'))
   if(k==='more'){await history(true);return draw()}
   if(k==='new'||k==='create')return go('edit',id)
   if(k==='focus'){await go('inbox');$('#item350-'+Number(id))?.scrollIntoView({block:'center'});return}
   if(k==='legacy'){el.close();await run(async()=>erpOpenApp(id));return}
   if(k==='power'){
    const reason=ask();if(!reason)return
    if(d.switch.stopped&&!confirm('Aktive Regeln und bisherige Zeitpläne wieder starten?'))return
    await write(d.switch.stopped?'resume':'stop',{rev:d.switch.rev,reason})
    page='schedule';return load(d.switch.stopped?'Betrieb wieder aufgenommen.':'Zentraler Stopp aktiviert.')
   }
   if(k==='run'){
    if(!confirm('Aktive Regeln jetzt ausführen? Aktivierte Aufgabenregeln können interne Testaufgaben anlegen.'))return
    const result=await write('run')
    return load(result.blocked?'Lauf gesperrt oder abgebrochen. Protokoll prüfen.':result.created+' neu · '+result.resolved+' entfallen · '+result.escalated+' eskaliert · '+result.errors+' Fehler')
   }
   const r=d.rules.find(x=>x.id===Number(id))
   if(k==='modify'||k==='simulate'){
    await go('edit',r)
    if(k==='simulate')return preview($('form[data-editor350]'))
    return
   }
   if(k==='toggle'){
    if(!r.enabled&&!confirm('„'+r.title+'“ für bestehende und neue Treffer aktivieren? Aktion · '+effect350[r.effect]+' · max. '+r.max_day+' pro Tag.'))return
    await write('toggle',{id:r.id,rev:r.rev})
    return load(r.enabled?'Regel pausiert.':'Regel aktiviert.')
   }
   const t=[...d.items,...archive].find(x=>x.id===Number(id))
   if(!t)return
   if(k==='transfer'){
    const target=await write('transfer',{id:t.id,rev:t.rev})
    if(!el.isConnected||!target.test_only||target.job!==t.job)return
    if(t.trigger_key==='mail'){
     el.close();start220('mail','',target);return
    }
    const current=await f100RPC(t.job,'read')
    check220(current.eligible&&!current.bill,'Rechnung existiert bereits oder der Leistungsabschluss ist unvollständig. Bitte die Auftragsakte öffnen.')
    if(!confirm('Einen neuen internen Testentwurf aus den Stammdaten vorbereiten? Es wird keine Rechnung freigegeben.'))return
    const saved=await f100RPC(t.job,'new',null,null,{confirm:'yes'})
    check220(saved?.id,'Entwurf konnte nicht bestätigt werden. Bitte in der Akte prüfen.')
    const fresh=await f100RPC(t.job,'read',saved.id)
    if(el.isConnected){await f100Show(fresh);el.close()}
    return
   }
   if(k==='case'){
    el.close()
    await run(async()=>{opsCase=t.job;opsTab='orders';view='operations';erpCaseTab=({reply:'partners',document:'documents',evidence:'documents',mail:'communication',offer:'offers',late:'tasks',missing:'customer',duplicate:'customer'})[t.trigger_key]||'process';gwProcessSelectedJob=t.job;gwProcessSelectedPhase=({intake:1,duplicate:1,missing:1,sos:1,reply:3,offer:4,mail:3,evidence:8,invoice:9,approval:9,dunning:9,refund:9,failed:9,settled:10})[t.trigger_key]||1;orderDocFocus=erpCaseTab==='process'?'gw-process-phase-detail':''})
    return
   }
   if(k==='bill'){
    const f=await f100RPC(t.job,'read',t.info.bill)
    if(el.isConnected){await f100Show(f);el.close()}
    return
   }
   if(['approve','dismiss','retry'].includes(k)){
    const reason=k==='dismiss'?ask():''
    if(reason===null)return
    if(k==='retry'&&!confirm('Erneut versuchen? Eine verknüpfte interne Aufgabe kann angelegt werden.'))return
    if(k==='approve'&&['review','draft'].includes(t.effect)&&!confirm('Interne Prüfung abschließen und archivieren? Es wird nichts versendet oder gebucht.'))return
    const result=await write(k,{id:t.id,rev:t.rev,reason})
    if(result.saved==='approve'&&['mail','invoice'].includes(t.trigger_key)){page='archive';filter=''}
    return load(events350[result.saved]||'Gespeichert')
   }
  })
 }
 safe(()=>load())
}
