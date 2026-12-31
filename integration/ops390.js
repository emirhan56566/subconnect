// R351–390 · access, internal routing, supplier quality, searchable copies, test ledger.
const pages390={team:'Mitarbeiter & Rechte',flows:'Workflow-Verteilung',inbox:'Meine Hinweise',partners:'Fachbetriebe',files:'Dokumentensuche',finance:'Rechnungsprüfung'}
const faults390={
 session:'Testbetrieb und Anmeldung prüfen. Erneut anmelden, wenn die Sitzung abgelaufen ist.',
 role:'Das Konto braucht eine aktive Mitarbeiterfreigabe. Die Verwaltung ist dem Inhaber vorbehalten.',
 period:'Zeitraum, freie Plätze und Koordinaten prüfen. Maximal ein Jahr im Voraus.',
 target:'Einen anderen freigegebenen Mitarbeiter mit passenden Phasenrechten und einen Grund wählen.',
 changed:'Der Stand hat sich geändert oder ist geschützt. Aktualisieren und Auswahl erneut prüfen.',
 job:'Eine aktive, interne Testakte auswählen.',
 confirm:'Die Bestätigung fehlt. Aktion erneut prüfen.',
 pending:'Eine Rechnung wartet auf diesen Prüfer. Erst zurückziehen oder prüfen lassen.',
 field:'Bitte Pflichtangaben, Auswahl und Datum prüfen.',
 input:'Titel, Kategorie, Zuordnung und Text mit mindestens drei Zeichen prüfen.',
 duplicate:'Nur gleiche Firmen oder Domains ohne offene Einladungen oder verknüpftes Quellkonto bündeln. Keine Ketten zulässig.',
 score:'Nur verknüpfte Fachbetriebe mit abgeschlossenem, vollständig bezahltem Testauftrag bewerten.',
 paused:'Zuerst die Grundregel und die Zeitsteuerung in der Workflow-Zentrale prüfen.',
 space:'Das Limit von 8 MiB für Scan-Kopien dieser Akte ist erreicht. Kleinere Vorschau wählen.',
 image:'Nur die intern erzeugte JPEG-Vorschau kann gespeichert werden.',
 deleted:'Diese Fassung wurde entfernt. Verzeichnis aktualisieren.',
 link:'Die Kundennummer hat sich geändert. Entwurf zurückholen und Empfängerstammdaten aktualisieren.',
 number:'Die Rechnungsnummer ist dauerhaft geschützt. Bei Korrekturen die Stornofunktion verwenden.',
 review:'Bitte den aktuellen Entwurf erneut zur Prüfung vorlegen.',
 bill:'Rechnungsanschrift, Positionen, Steuer und Fälligkeit prüfen.',
 amount:'Die Einzelpositionen ergeben einen anderen Gesamtbetrag. Mengen und Preise kontrollieren.',
 test:'Diese Aktion setzt die geschützte Testumgebung voraus.'
}
for(const [k,v] of Object.entries(faults390))gwFix('R390 '+k,'Änderung nicht bestätigt.',v)
const shortcut390=(page,title,job='')=>'<button type="button" aria-haspopup="dialog" data-center390="'+page+'" data-job390="'+esc(job)+'">'+esc(title||pages390[page])+'</button>'
document.addEventListener('click',e=>{
 const b=e.target.closest('[data-center390]')
 if(!b||!gwWorkspace())return
 if(gwSidebarMobileOpen){gwSidebarMobileOpen=false;gwSidebarSync()}
 launch390(b.dataset.center390,b.dataset.job390)
})
async function rpc390(op,p={}){
 if(!gwWorkspace())throw Error('R390 session')
 if(owner350())await ownerSessionCheck()
 const s=token,who=profile
 const r=await http('/rest/v1/rpc/gw_ops390',{op,p})
 if(!r||!s||s!==token||who!==profile||!gwWorkspace())throw Error('R390 session')
 return r
}
async function notify390(){
 if(!profile?.staff_role||!gwWorkspace()||document.hidden)return
 const button=document.querySelector('#gw-sidebar [data-center390=inbox]')
 if(!button)return
 try{
  const {rows}=await rpc390('inbox')
  if(!button.isConnected||!profile?.staff_role)return
  button.textContent=pages390.inbox+(rows.length?' · '+rows.length:'')
  const summary=button.closest('details')?.querySelector('summary')
  if(!summary)return
  summary.querySelector('[data-count390]')?.remove()
  if(rows.length){
   const count=document.createElement('span')
   count.dataset.count390='';count.textContent=rows.length
   count.title='Offene Workflow-Hinweise'
   summary.append(count)
  }
 }catch{if(button.isConnected)button.textContent=pages390.inbox+' · prüfen'}
}
setInterval(notify390,180000)
function launch390(tab='team',job='',selected580='',day580=''){
 const own=owner350()
 if(!gwWorkspace()||(!own&&tab!=='inbox')||document.getElementById('ops390'))return
 const dlg=document.createElement('dialog'),h=v=>esc(String(v??''))
 dlg.id='ops390';dlg.setAttribute('aria-labelledby','title390')
 const btn=(action,text,id='',alt=false)=>'<button type="button" data-do390="'+action+'" data-val="'+h(id)+'" class="'+(alt?'soft390':'')+'">'+h(text)+'</button>'
 const tag=(text,warn=false)=>'<span class="tag390'+(warn?' warn390':'')+'">'+h(text)+'</span>'
 const box=(title,body)=>'<article><h3>'+h(title)+'</h3>'+body+'</article>'
 const row=body=>'<div class="row390">'+body+'</div>'
 const grid=body=>'<div class="grid390">'+body+'</div>'
 const field=(k,l,v='',type='text',extra='')=>'<label>'+h(l)+'<input type="'+type+'" name="'+k+'" value="'+h(v)+'" '+extra+'></label>'
 const sel=(k,l,options,v='')=>'<label>'+h(l)+'<select name="'+k+'">'+options.map(([id,text])=>'<option value="'+h(id)+'" '+(String(id)===String(v)?'selected':'')+'>'+h(text)+'</option>').join('')+'</select></label>'
 const check=(name,label,on=false)=>'<label class="inline390"><input type="checkbox" name="'+name+'" value="yes" '+(on?'checked':'')+'>'+h(label)+'</label>'
 const form=(k,body,save='Speichern')=>'<form data-op="'+k+'">'+body+(save?'<button type="submit">'+h(save)+'</button>':'')+'</form>'
 const note=(v='')=>field('note','Begründung / Prüfvermerk',v,'text','required minlength="3" maxlength="350"')
 const today=()=>state.today||berlinDate()
 const format=s=>s?new Date(s).toLocaleString('de-DE',{timeZone:'Europe/Berlin'}):'–'
 const clean=d=>Object.fromEntries(new FormData(d))
 const empty=t=>'<p class="empty390">'+h(t)+'</p>'
 const tabs=own?Object.entries(pages390):[['inbox',pages390.inbox]]
 dlg.innerHTML='<header>'+row('<b id="title390">Prüfzentrale · R430</b>'+btn('refresh','Aktualisieren','',true)+btn('exit','Schließen','',true))+'<small>Geschützter Testbetrieb · Nur fiktive Daten · Keine externen Aktionen</small><nav aria-label="Prüfbereiche">'+tabs.map(([k,t])=>btn('page',t,k,true)).join('')+'</nav></header><output role="status" aria-live="polite"></output><main></main>'
 document.body.append(dlg);dlg.showModal()
 const $=s=>dlg.querySelector(s),root=$('main'),out=$('output')
 let state={people:[],jobs:[],rules:[]},working=false,dirty=false,person=tab==='team'?selected580:'',rid='',pid=tab==='partners'?selected580:'',firms=[],day=day580,query='',offset=0,archived='active',loaded=[],current=null,scan=null,routePreview='',dayJob=job
 const who=id=>state.people.find(t=>t.uid===id)?.name||'Inhaber'
 const jobs=(k='job',v=job,all='Akte wählen')=>sel(k,'Auftragsakte',[['',all],...state.jobs.map(t=>[t.id,t.label])],v)
 const users=()=>state.people.map(t=>[t.uid,t.name+' · '+(t.role||'Team')+(t.ready?'':' · gesperrt')])
 const warn=msg=>{out.textContent=msg;out.classList.toggle('bad390',true)}
 const info=msg=>{out.textContent=msg;out.classList.remove('bad390')}
 const safe=()=>!dirty||confirm('Nicht gespeicherte Änderungen verwerfen?')
 const send=async(op,p)=>{
  const r=await rpc390(op,{...p,confirm:'yes'})
  if(!r.saved)throw Error('R390 changed')
  dirty=false;return r
 }
 async function run390(fn){
  if(working)return
  working=true;dlg.setAttribute('aria-busy','true');info('Bitte warten …')
  try{await fn();if(out.textContent==='Bitte warten …')info('')}catch(e){
   const pendingView=root.querySelector('[data-loading660]')
   if(pendingView)pendingView.textContent='Mit „Aktualisieren“ erneut versuchen.'
   warn(e.local220?e.message:gwFixes.get(e.message)?.join(' ')||'Kein Ergebnis bestätigt. Sitzung und Rechte prüfen, dann aktualisieren.')
  }finally{working=false;dlg.removeAttribute('aria-busy')}
 }
 const selected=()=>state.people.find(x=>x.uid===person)
 const route=()=>state.rules.find(x=>x.id===Number(rid))
 async function show(k=tab,msg=''){
  if(!dlg.isConnected||!tabs.some(([key])=>key===k))return
  tab=k;dirty=false;routePreview='';scan=null;current=null
  for(const b of dlg.querySelectorAll('nav button'))b.setAttribute('aria-pressed',String(b.dataset.val===k))
  root.innerHTML='<p class="empty390" data-loading660>Ansicht wird geladen …</p>'
  if(own)state=await rpc390('home')
  if(k==='team')team()
  if(k==='flows')flows()
  if(k==='inbox')await inbox()
  if(k==='partners'){firms=(await rpc390('partners')).rows;partners()}
  if(k==='files')await files()
  if(k==='finance')await finance()
  info(msg);dlg.scrollTop=0
 }
 const trace=(kind,ref)=>btn('versions','Verlauf',kind+'|'+ref,true)
 const soon400=day=>day&&Date.parse(day)-Date.parse(today())<=14*86400000
 const permitted400=m=>m?.ready&&m.permit?.active==='yes'&&m.permit.version===m.version&&m.permit.start<=today()&&m.permit.until>=today()
 function access400(m){
  if(!m.active)return 'Konto deaktiviert'
  if(!m.enabled)return 'Rollenprofil deaktiviert'
  if(!m.passed)return 'Einarbeitung offen'
  if(!m.released)return 'Rollenfreigabe offen'
  if(!m.ready)return 'Pflichtnachweis prüfen · '+(m.required||'Unterlagen')
  if(m.permit?.active!=='yes')return 'Workflow-Zugriff aus'
  if(m.version!==m.permit.version)return 'Profil geändert · neu prüfen'
  if(m.permit.start>today())return 'Beginn am '+m.permit.start
  if(m.permit.until<today())return 'Zugriff abgelaufen'
  return 'Zugriff bis '+m.permit.until
 }
 function team(){
  const m=selected()||state.people[0]
  if(!m){root.innerHTML=box('Mitarbeiter einrichten',empty('Noch kein Rollenprofil. Zuerst ein Testkonto anlegen, zuweisen und freigeben.')+btn('app','Mitarbeiter öffnen','r26_people'));return}
  person=m.uid
  const p=m.permit||{},effective=permitted400(m)
  const deputy=state.people.find(a=>a.uid===m.deputy)
  root.innerHTML=row(sel('selectPerson','Mitarbeiter',users(),person)+btn('app','Rollen und Vertretung','r26_people',true))+
  row(tag(m.ready?'Profil freigegeben':'Profil gesperrt',!m.ready)+tag(m.assigned.length+' Zuständigkeiten')+tag(access400(m),!effective||soon400(p.until)))+
  '<details><summary>Team prüfen · '+state.people.filter(permitted400).length+' von '+state.people.length+' mit gültiger Workflow-Freigabe</summary>'+
    state.people.map(t=>row(btn('person400',t.name,t.uid,true)+tag(access400(t),!permitted400(t)||soon400(t.permit?.until))+
    (t.proof_until?tag('Nachweis bis '+t.proof_until,soon400(t.proof_until)):'')+
    tag(t.finance?'Finanzmodul freigegeben':'Finanzmodul gesperrt')+tag(t.mail?'Postfach freigegeben':'Postfach gesperrt'))).join('')+'</details>'+
  (m.deputy&&m.start<=today()&&m.end>=today()&&!permitted400(deputy)?'<p class="tag390 warn390">Die aktuelle Vertretung kann keine Hinweise erhalten. Ersatz und Aktenrechte prüfen.</p>':'')+
  grid(box('Befristete Workflow-Rechte',form('permit',sel('active','Hinweise für berechtigte Akten',[['no','Aus'],['yes','Zulassen']],p.active)+
   grid(field('start','Beginn',p.start||today(),'date','required')+field('until','Ende',p.until||today(),'date','required'))+
   '<p>Neue Rollen oder ein abgelaufener Nachweis stoppen den Zugriff. Keine zusätzlichen Aktenrechte.</p>','Zugriff speichern')+trace('permit',person))+
   box('Effektive Rechte',form('rights',jobs(),'35 Prozessschritte prüfen')+'<p>Vertretung · '+h(deputy?deputy.name+' · '+m.start+' – '+m.end:'Keine hinterlegt')+'</p><div id="rights390"></div>'))+
  box('Übergabe und Austritt',m.assigned.length?form('handover',sel('target','Übernehmen durch',[['','Empfänger wählen'],...users().filter(([id])=>id!==person&&state.people.find(t=>t.uid===id).ready)])+
  '<details><summary>'+m.assigned.length+' Zuständigkeiten prüfen</summary>'+m.assigned.map(s=>'<p>'+h(state.jobs.find(q=>q.id===s.job)?.label||'Gesperrte Akte')+' · '+(s.phase?'Phase '+s.phase:'Gesamte Akte')+' · '+h(s.due||'Ohne Frist')+'</p>').join('')+'</details>'+
  field('reason','Grund','','text','minlength="4" required maxlength="250"')+check('leave','Bei erfolgreicher Übergabe den Mitarbeiterzugang deaktivieren')+
  '<small>Alle angezeigten Phasen wechseln gemeinsam. Aufgaben bleiben an der Akte. Keine Übernahme von Freigaberechten.</small>','Übergabe prüfen'):empty('Keine zugewiesenen Akten.'))+trace('handover',person)
 }
 const branches={yes:'Dann',no:'Sonst',escalation:'Eskalation',deputy:'Zeitliche Vertretung',fallback:'Ersatz',owner:'Beim Inhaber'}
 function flows(){
  const options=state.rules.filter(r=>!['certificate','daily','weekly','budget','marketing'].includes(r.trigger))
  if(!options.some(x=>x.id===Number(rid)))rid=options.find(t=>t.enabled)?.id||options[0]?.id
  const r=route()
  const title=row(btn('base','Grundregeln & Fehler öffnen','',true)+tag(state.stopped?'Zeitplan pausiert':'Zeitsteuerung freigegeben',state.stopped)+tag(state.minutes+' Min. geschätzte Ersparnis'))
  if(!r){root.innerHTML=title+empty('Keine Aktenregeln vorhanden.');return}
  const p=r.route||{}
  const active=t=>t.enabled&&t.route?.active==='yes'&&t.route.rule_version===t.rule_version&&!state.stopped
  const pending=options.filter(t=>t.enabled&&!active(t)&&t.unresolved)
  root.innerHTML=title+row(tag(options.filter(active).length+' aktive Verteilungen')+tag(state.people.filter(permitted400).length+' freigegebene Personen')+
    btn('page','Team prüfen','team',true))+
   (pending.length?'<details><summary>'+pending.length+' Regeln mit offenen Aktenhinweisen ohne aktive Verteilung</summary>'+
    pending.map(t=>row(btn('rule400',t.title,t.id,true)+tag(t.unresolved+' offen',true))).join('')+'</details>':'')+
   sel('selectRule','Bestehende Regel',options.map(t=>[t.id,t.title+(t.enabled?'':' · pausiert')]),r.id)+
   (p.active==='yes'&&p.rule_version!==r.rule_version?'<p class="tag390 warn390">Grundregel geändert. Verteilung gestoppt. Erst simulieren und erneut bestätigen.</p>':'')+
   form('route','<div class="flow390">'+box('1 · Wenn',sel('priority','Priorität',[['all','Alle'],['normal','Normal'],['high','Hoch'],['urgent','Dringend']],p.priority)+
   sel('timing','UND Fälligkeit',[['all','Unabhängig vom Datum'],['due','Heute oder überfällig']],p.timing))+
   '<span aria-hidden="true">→</span>'+box('2 · Dann',sel('target','Bearbeiter',[['','Phasenzuständigkeit'],...users()],p.target))+
   box('3 · Sonst / Eskalation',sel('fallback','Vertretung',[['','Beim Inhaber belassen'],...users()],p.fallback))+'</div>'+
   grid(sel('active','Verteilung',[['no','Pausiert'],['yes','Aktiv']],p.active)+field('minutes','Geschätzte Minuten je Erledigung',p.minutes??0,'number','min="0" max="180" required'))+
   '<p>Die Vorschau simuliert die aktive Verteilung offener Hinweise. Nur freigegebene Personen mit passendem Aktenzugriff erhalten einen Hinweis. Ohne Berechtigung bleibt er beim Inhaber.</p>'+
   row(btn('simulate','Verteilung simulieren')+trace('route',r.id))+'<div id="preview390"></div>','Version speichern')+
   '<small>Die geschätzte Ersparnis summiert die angegebenen Minuten bestätigter Hinweise. Die fachliche Freigabe erfolgt separat.</small>'
 }
 async function inbox(){
  const data=await rpc390('inbox')
  root.innerHTML='<h2>'+(own?'Verteilte Hinweise':'Meine Workflow-Hinweise')+'</h2>'+empty('Quittieren bestätigt die Bearbeitung des Hinweises. Der fachliche Vorgang bleibt separat.')+
  grid(data.rows.map(i=>box(i.label,row(tag(i.done?'Bearbeitet':i.due,i.due<berlinDate()&&!i.done)+tag('Schritt '+i.step))+
    '<p>'+h(steps390[i.step-1])+'</p>'+btn('case',i.code||'Akte öffnen',i.job,true)+
    (own?'<p>'+h(i.name||'Inhaber')+' · '+h(branches[i.path])+'</p>':btn('done','Bearbeitung bestätigen',[i.id,i.version,i.rev].join('|'))))).join('')||empty('Keine zugewiesenen Hinweise.'))+
    (own?btn('page','Verteilung einrichten','flows'):'')
 }

 const firm=()=>firms.find(z=>z.id===pid)
 const entry=(m,k,key=m.id)=>m.entries?.find(e=>e.kind===k&&e.ref===key)||{rev:0,data:{}}
 const master=m=>entry(m,'alias').data.canonical
 const create400=()=>'<details '+(!firms.length?'open':'')+'><summary>+ Fachbetrieb anlegen</summary>'+
   form('partner400',grid(field('name','Firmenname','','text','minlength="2" maxlength="160" required')+field('website','Website (optional)','','url','placeholder="https://…" maxlength="500"')+
    field('trade','Gewerk','','text','required minlength="2" maxlength="120"')+field('region','Region','','text','required minlength="2" maxlength="100"')+
    field('available','Freie Plätze',0,'number','min="0" max="999" required')+field('valid','Verfügbarkeit gültig bis',today(),'date','min="'+today()+'" required'))+
    field('source','Herkunft der Testdaten','Fiktiver Testbetrieb','text','minlength="3" maxlength="250" required')+
    check('rights','Fiktive Angaben und Nutzungsrechte geprüft')+'<small>Die Anlage löst keine Einladung oder Freigabe aus.</small>','Betrieb anlegen')+'</details>'
 let find400='',filter400='all'
 function candidates400(){
  const q=find400.trim().toLocaleLowerCase('de')
  const results=firms.filter(x=>!master(x)&&[x.name,x.trade,x.region,x.website].join(' ').toLocaleLowerCase('de').includes(q)).map(x=>{
   const cap=entry(x,'capacity',x.id+'/'+day).data
   const slots=cap.slots??(x.valid>=day?x.slots:null)
   const expired=(x.certs||[]).some(z=>z.expires&&z.expires<day)
   const warning=(x.certs||[]).some(z=>soon400(z.expires))||soon400(x.valid)
   const blocked=!!(x.blocked||x.held||!x.verified||!x.valid||x.valid<day||expired)
   return {x,slots,warning,blocked,available:!blocked&&slots>0}
  }).filter(a=>filter400==='all'||filter400==='free'&&a.available||filter400==='check'&&(a.warning||a.blocked))
  .sort((a,b)=>Number(b.available)-Number(a.available)||Number(a.blocked)-Number(b.blocked)||(b.slots||0)-(a.slots||0)||a.x.name.localeCompare(b.x.name,'de'))
  $('#matches400').innerHTML='<small>'+results.length+' Treffer am '+h(day)+' · bis zu 25 angezeigt</small>'+
   results.slice(0,25).map(({x,slots,blocked,warning})=>row(btn('firm400',x.name,x.id,true)+h([x.trade,x.region].filter(Boolean).join(' · '))+
   tag(blocked?'Freigabe prüfen':slots==null?'Kapazität offen':slots+' frei',blocked||!slots)+(warning?tag('Frist prüfen',true):''))).join('')
 }
 function partners(){
  const m=firm()||firms.find(x=>!master(x))||firms[0]
  if(!m){root.innerHTML=box('Fachbetriebe',empty('Noch keine Einträge im Betriebsverzeichnis.')+create400()+btn('app','Bieterportal & Verzeichnis','erp_tenders55',true));return}
  pid=m.id;day=day||today()
  const cap=entry(m,'capacity',pid+'/'+day).data,status=entry(m,'check').data
  const family=firms.filter(x=>x.id===m.id||master(x)===m.id)
  const related=firms.filter(x=>x.id!==pid&&!master(x)&&(x.name.trim().toLowerCase()===m.name.trim().toLowerCase()||x.web_key&&x.web_key===m.web_key||x.name_key&&x.name_key===m.name_key))
  const scores=family.flatMap(x=>x.entries||[]).filter(t=>t.kind==='score'),complaints=scores.filter(t=>t.data.complaint)
  const sum=k=>family.reduce((n,t)=>n+Number(t[k]||0),0),inv=sum('invites'),rate=(n,total)=>total?Math.round(n*100/total)+' %':'–'
  const addr=state.jobs.find(t=>t.id===dayJob)
  let distance='Für Luftlinie Akte und Standort mit Koordinaten wählen.'
  if([addr?.lat,addr?.lon,cap.lat,cap.lon].every(x=>x!=null&&Number.isFinite(+x))){
   const rad=x=>x*Math.PI/180
   const x=Math.sin(rad(addr.lat-cap.lat)/2)**2+Math.cos(rad(addr.lat))*Math.cos(rad(cap.lat))*Math.sin(rad(addr.lon-cap.lon)/2)**2
   const km=12742*Math.asin(Math.sqrt(Math.min(1,x)))
   distance=km.toFixed(1)+' km Luftlinie · '+(km<=cap.km?'im Radius':'außerhalb des Radius')
  }
  const slots=(m.entries||[]).filter(e=>e.kind==='capacity'&&e.data.day>=today()).sort((a,b)=>a.data.day.localeCompare(b.data.day))
  const prices=family.flatMap(t=>t.prices||[]).sort((a,b)=>b.answered.localeCompare(a.answered))
  const blocked=m.held||m.blocked||!m.verified||!m.valid||m.valid<today()
  root.innerHTML=create400()+'<details><summary>Verfügbarkeit und Fristen vergleichen · '+h(day)+'</summary>'+grid(
    field('find400','Firma, Gewerk oder Region',find400,'search')+sel('filter400','Vorauswahl',[['all','Alle Hauptakten'],['free','Freigegeben mit Kapazität'],['check','Frist oder Sperre prüfen']],filter400))+'<div id="matches400"></div></details>'+
   row(sel('selectFirm','Fachbetrieb',firms.map(t=>[t.id,t.name+(master(t)?' · gebündelt':'')+' · '+(t.region||t.id.slice(-5))]),pid)+btn('app','Bieterportal & Verzeichnis','erp_tenders55',true))+
   row(tag(blocked?'Zugang prüfen / gesperrt':'Verzeichnis freigegeben',blocked)+tag(m.trade||'Gewerk offen')+tag('Gültig bis '+(m.valid||'–'))+tag('Verbund · '+family.length))+
   grid(box('Angebotsverhalten','<p>'+inv+' Einladungen · '+rate(sum('answered'),inv)+' Antworten · '+rate(sum('bids'),inv)+' Angebote</p><p>Ø Antwortzeit des Betriebs · '+h(m.hours==null?'–':m.hours+' Std.')+'</p>'+
    '<details><summary>Preisentwicklung · Angebotssummen</summary><small>Projektumfang und Mengen können abweichen.</small>'+prices.map(v=>'<p>'+h(v.title)+' · '+h(format(v.answered))+' · '+h(f100Money(Number(v.total)))+'</p>').join('')+'</details>')+
   box('Qualität und Reklamationen','<p>'+scores.length+' bewertet · '+(scores.length?(scores.reduce((n,t)=>n+t.data.score,0)/scores.length).toFixed(1)+'/5':'–')+' · '+rate(complaints.length,scores.length)+' mit Reklamation</p>'+
    '<details><summary>Abgeschlossenen Testauftrag bewerten</summary>'+form('score',jobs()+field('score','Bewertung 1–5',5,'number','min="1" max="5" required')+check('complaint','Reklamation')+note(),'Bewertung speichern')+scores.map(v=>'<p>'+h(v.data.score+'/5 · '+v.data.note)+'</p>').join('')+'</details>'))+
   box('Tageskapazität und Einsatzgebiet',row(field('chooseDay','Planungstag',day,'date','min="'+today()+'"')+jobs('dayJob',dayJob))+
    row(slots.map(v=>btn('day',v.data.day+' · '+v.data.slots+' frei',v.data.day,true)).join(''))+'<p>'+h(distance)+'</p>'+
    form('capacity',grid(field('slots','Freie Plätze',cap.slots??m.slots??0,'number','min="0" max="999" required')+field('km','Radius in km',cap.km??50,'number','min="1" max="1500" required')+
    field('lat','Breitengrad',cap.lat??'','number','min="-90" max="90" step="any"')+field('lon','Längengrad',cap.lon??'','number','min="-180" max="180" step="any"')+note(cap.note)),'Tag speichern')+
    '<small>Planungswerte für die Auswahl. Die Bieterfreigabe im Verzeichnis bleibt separat.</small>')+
   grid(box('Nachweise und Sperre',row((m.certs||[]).map(t=>tag(t.name+' · '+(t.expires||'ohne Frist'),t.expires&&new Date(t.expires)-new Date(today())<=14*86400000)).join('')||'Keine hinterlegten Zertifikate')+
    form('check',sel('state','Interne Nachweisprüfung',[['pending','Offen'],['reviewed','Manuell geprüft'],['blocked','Sperren']],status.state)+note(status.note),'Prüfstatus speichern')+
    '<small>Die Sperre gilt im Bieterportal. Andere Sperrgründe und die Identitätsprüfung bleiben wirksam.</small>'+trace('check',pid))+
   box('Dublettenprüfung',master(m)?'<p>Gebündelt unter '+h(firms.find(x=>x.id===master(m))?.name)+'</p>'+form('alias',note(),'Bündelung aufheben'):
    '<p>'+h(family.slice(1).map(z=>z.name).join(', ')||'Kein zugeordneter Zweiteintrag')+'</p>'+
    (related.length?form('alias',sel('canonical','Diesen Betrieb bündeln unter',related.map(t=>[t.id,t.name+' · '+t.id.slice(-6)]))+note(),'Geprüfte Dublette bündeln'):empty('Keine weiteren Treffer für Name oder Domain.'))+
    '<small>Historien bleiben erhalten. Die Zweitakte wird für neue Gebote gesperrt.</small>'+trace('alias',pid)))
  candidates400()
 }
 async function files(){
  const r=await rpc390('files',{job,q:query,offset,archived});loaded=r.rows
  root.innerHTML=row(link430(job)+btn('scan','+ Scan / PDF einlesen')+tag((loaded[0]?.total||0)+' Treffer'))+
   form('search',grid(field('q','Volltext, Titel oder Dokumentart',query,'search','maxlength="120"')+jobs('job',job,'Alle Akten')+
   sel('archived','Ablage',[['active','Aktuell'],['archived','Archiv'],['all','Alle']],archived)),'Suchen')+
   '<p>Auftragsdokumente werden bei der Ausgabe aus ihren Versionsdaten erzeugt. Importierte Dateien bleiben separat. Bei Rechnungen werden die Kopfdaten durchsucht.</p>'+
   grid(loaded.map((f,i)=>box(f.title,row(tag(f.category)+tag(f.state)+
   (f.archive?tag(f.archive.hold==='yes'?'Gesperrt':'Prüfung '+f.archive.until,f.archive.until<=today()):''))+
   '<p>'+h(state.jobs.find(z=>z.id===f.job)?.label||'Aktenbezug')+'</p><small>'+h(format(f.changed))+(f.source_size?' · '+Math.ceil(f.bytes/1024)+' KB aus '+Math.ceil(f.source_size/1024)+' KB':'')+'</small>'+row(btn('file','Öffnen',i,true)+fileActions400(f,i)))).join('')||empty('Keine passenden Unterlagen.'))+
   row((offset?btn('prev','Zurück'):'')+(loaded[0]?.total>offset+60?btn('next','Weiter'):''))
 }
 function fileActions400(f,i){
  if(f.ref.startsWith('d:'))return btn('pdf400','PDF neu ausgeben',i)
  if(f.ref.startsWith('b:'))return invoiceAction400({state:f.state,job:f.job,id:f.ref.slice(2)})
  return ''
 }
 async function detail(f){
  current=f
  const r=await rpc390('file',{ref:f.ref}),doc=r.versions[0],prev=r.versions[1],a=f.archive||{}
  if(!doc||doc.stamp!==f.stamp)throw Error('R390 changed')
  root.innerHTML=row(btn('page','Zur Ablage','files',true)+(f.ref.startsWith('s:')?btn('revision','Neue Fassung'):'')+
   (f.ref.startsWith('b:')?f100Btn('record','Testbeleg öffnen',f.job+'|'+f.ref.slice(2)):'')+fileActions400(f,loaded.indexOf(f))+trace('archive',f.ref))+
   box(doc.title,grid((r.image?'<img alt="Vorschau der ersten Seite" src="data:image/jpeg;base64,'+h(r.image)+'">':'')+'<pre>'+h(doc.body)+'</pre>'))+
   (prev?box('Änderungen zur Vorversion','<pre>'+h(changes390(prev.body,doc.body))+'</pre>'):'')+
   r.versions.slice(1).map(d=>'<details><summary>'+h(format(d.changed)+' · '+d.title)+'</summary><pre>'+h(d.body)+'</pre></details>').join('')+
   box('Ablage und Aufbewahrung',form('archive',grid(sel('state','Ablage',[['active','Aktuell'],['archived','Archiv']],a.state)+field('until','Nächste Prüfung',a.until||today(),'date','required min="'+today()+'"')+note(a.note))+
   check('hold','Bearbeitungssperre für Scan-Kopien',a.hold==='yes'),'Ablage speichern')+'<small>Keine automatische Löschung. Die Ablage ändert keine Rechnungen oder freigegebenen Originaldokumente.</small>')
  dlg.scrollTop=0
 }
 function scanForm(f){
  current=f;scan=null
  root.innerHTML=btn('page','Zur Ablage','files',true)+box('Dokument einlesen',form('scan',
   '<p>Nur vertrauenswürdige Testdateien bis 12 MB und 12 Seiten. Kein Virenscanner. Der Browser speichert nach deiner Prüfung den erkannten Text und auf Wunsch eine komprimierte Vorschau der ersten Seite. Für Originale das Belegarchiv nutzen.</p>'+
   '<label>PDF, JPEG oder PNG<input name="upload390" type="file" accept=".pdf,.jpg,.jpeg,.png" required></label>'+
   '<div id="scanInfo390"></div>'+grid(f?'<p>'+h(f.title)+' · Neue Fassung</p>':jobs()+field('title','Titel','','text','maxlength="150" required')+sel('category','Dokumentart',['Angebot','Rechnung','Vertrag','Nachweis','Sonstiges'].map(x=>[x,x])))+
   '<label>Erkannter Text · vor dem Speichern korrigieren<textarea name="body" maxlength="48000" rows="10" required></textarea></label>'+
   check('checked','Text, Vollständigkeit und Zuordnung geprüft')+check('textOnly','Nur Text ohne Bild speichern',true),'Geprüfte Kopie speichern'))
  dlg.scrollTop=0
 }
 async function readScan(input){
  const f=input.files[0],form=input.form,n=form.elements
  scan=null;n.body.value='';n.checked.checked=false;$('#scanInfo390').replaceChildren()
  if(!f)return
  try{scan=await readFile390(f,info)}catch(e){scan=null;throw Object.assign(Error('Einlesen abgebrochen. '+String(e.message).slice(0,200)),{local220:true})}
  if(!dlg.isConnected||!form.isConnected)return
  n.body.value=scan.body
  const possible=state.jobs.filter(z=>z.code&&(scan.body+' '+f.name).toUpperCase().split(/[^A-Z0-9-]+/).includes(z.code.toUpperCase()))
  if(!current){n.title.value=f.name.slice(0,150);n.category.value=category390(f.name+' '+scan.body);n.job.value=possible.length===1?possible[0].id:''}
  $('#scanInfo390').innerHTML=row(tag(scan.pages+' Seiten')+tag(Math.ceil(scan.size/1024)+' KB → ca. '+Math.ceil((scan.image.length*.75+new TextEncoder().encode(scan.body).length)/1024)+' KB')+
    (scan.quality.length?tag('OCR · '+scan.quality.join(' / ')+' von 100',scan.quality.some(x=>x<80)):'')+tag(possible.length===1?'Aktennummer erkannt':'Akte manuell prüfen',possible.length!==1))+
    (scan.image?'<details><summary>Erste Seite anzeigen</summary><img alt="Erste Seite" src="data:image/jpeg;base64,'+h(scan.image)+'"></details>':'')
  dirty=true;info(scan.truncated?'Mehr als 48.000 Zeichen. Kopie gekürzt, bitte Datei aufteilen.':'Text und Zuordnung vor dem Speichern prüfen.')
 }
 async function finance(){
  const data=await rpc390('finance')
  const rows=data.rows.filter(f=>!job||f.job===job)
  const problem=f=>f.dispute?'Klärung nötig':f.state==='cancelled'&&!f.cancel_record?'Stornobeleg prüfen':f.state==='cancelled'&&f.paid?'Rückzahlung offen':
   !f.address_ok?'Anschrift prüfen':f.state==='review'?'Zur Freigabe':f.delivery280==='failed'?'Testversand prüfen':
   f.state==='sent'&&f.due<today()&&f100Due(f)>0?'Überfällig':f.state==='sent'&&f100Due(f)<0?'Überzahlung':''
  root.innerHTML=row(tag(data.company?'Steuerprofil hinterlegt':'Steuerprofil unvollständig',!data.company)+btn('company','Mein Unternehmen')+btn('money','Finanzübersicht','',true))+
   (data.company?'':box('Vor der ersten Freigabe','<p>„Mein Unternehmen“ öffnen, das fiktive Muster ausfüllen und speichern. Danach hier aktualisieren. Keine echten Bank- oder Steuerdaten verwenden.</p>'))+
   row(jobs('financeJob',job,'Alle Akten')+btn('app','Rechnungen & Freigaben','approval_review',true))+
   row(tag(rows.length+' Testbelege')+tag(rows.filter(problem).length+' zu prüfen',rows.some(problem)))+
   grid(rows.sort((a,b)=>Number(!!problem(b))-Number(!!problem(a))).map(f=>box(f.num||'Rechnungsentwurf',row(tag(f100Status(f))+(problem(f)?tag(problem(f),true):'')+
     (f.cancel_record?tag('Stornierung protokolliert'):''))+'<p>'+h(f.customer||'Empfänger offen')+' · '+h(f.cno||'ohne Nummer')+'</p><p>'+h(f100Money(f.gross))+' brutto · '+h(f100Money(f100Due(f)))+' Restbetrag</p>'+
     (f.replaces?'<p>Ersatz für '+h(f.replaces)+'</p>':'')+row(f100Btn('record',issued400(f)?'Vorgang öffnen':f.state==='review'?'Prüfung öffnen':'Entwurf bearbeiten',f.job+'|'+f.id)+invoiceAction400(f)))).join('')||empty('Noch kein Testbeleg. In der Auftragsakte unter „Rechnung & Zahlung“ beginnen.'))
 }

 async function submit(f){
  const k=f.dataset.op,p=clean(f),m=selected()
  if(k==='search'){query=p.q.trim();job=p.job;archived=p.archived;offset=0;return show('files')}
  if(k==='rights'){
   const r=await rpc390('rights',{person,job:p.job})
   const labels={direct:'Bearbeiten',approve:'Prüfen',submit:'Einreichen',read:'Lesen',none:'Gesperrt'}
   $('#rights390').innerHTML='<p>Workflow · separate Freigabe je Schritt</p>'+r.rights.map(t=>row('<span>'+h(t.n+' · '+steps390[t.n-1])+'</span>'+tag(labels[t.right]||'Gesperrt',t.right==='none')+h(t.assigned?who(t.assigned):'Unbesetzt')+(t.route?tag('Hinweise'):''))).join('')
   return
  }
  if(k==='partner400'){
   if(p.rights!=='yes')check220(false,'Bitte Datenquelle und Nutzungsrechte bestätigen.')
   const normalize=v=>v.trim().toLowerCase().replace(/\s+/g,' ')
   const host=v=>normalize(v||'').replace(/^https?:\/\/(www\.)?/,'').split('/')[0]
   if(firms.some(t=>normalize(t.name)===normalize(p.name)||p.website&&host(p.website)===host(t.website)))check220(false,'Name oder Website ist bereits vorhanden. Bestehende Akte prüfen.')
   if(p.website&&!/^https:\/\/[a-z0-9.-]+\.[a-z]{2,}(\/[^\s]*)?$/i.test(p.website))check220(false,'Eine gültige HTTPS-Adresse verwenden oder das Feld leer lassen.')
   await ownerSessionCheck()
   const saved=await ownerActionRpc('gw_tender55',{p_op:'import',p_data:{rows:[{name:p.name,trade:p.trade,region:p.region,slots:p.available,website:p.website,valid:p.valid,source:p.source}],rights:true}})
   if(saved?.count!==1)throw Error('R390 changed')
   dirty=false;firms=(await rpc390('partners')).rows;pid=firms.find(t=>normalize(t.name)===normalize(p.name))?.id||''
  }else if(k==='permit'){
   if(!confirm('Befristeten Workflow-Zugriff für '+m.name+' speichern?'))return
   await send(k,{...p,person,version:m.version,rev:m.rev})
  }else if(k==='handover'){
   if(!p.target)throw Error('R390 target')
   if(!confirm(m.assigned.length+' Zuständigkeiten von '+m.name+' an '+who(p.target)+' übertragen'+(p.leave?' und bisherigen Zugang sperren':'')+'?'))return
   await send(k,{...p,person,assigned:m.assigned,version:m.version})
  }else if(k==='route'){
   if(p.active==='yes'&&routePreview!==JSON.stringify(p)){await simulate(f);info('Vorschau prüfen. Erneut auf „Version speichern“ klicken, um zu aktivieren.');return}
   if(!confirm('Verteilung für diese Regel als neue Version speichern?'))return
   await send(k,{...p,rule:rid,rule_version:route().rule_version,rev:route().rev})
  }else if(k==='scan'){
   if(!scan||scan.truncated||p.checked!=='yes'||(!p.job&&!current))check220(false,'Bitte eine vollständige Datei einlesen, Akte wählen und Prüfung bestätigen.')
   const r=await send(k,{...scan,image:p.textOnly?'':scan.image,title:current?.title||p.title,category:current?.category||p.category,
    file:current?.ref.slice(2),rev:current?current.fileRev:0,job:current?.job||p.job,body:p.body})
   job=current?.job||p.job;offset=0;archived='active';query=''
  }else if(k==='archive'){
   await send(k,{...p,ref:current.ref,rev:current.rev,stamp:current.stamp})
  }else if(['capacity','check','alias','score'].includes(k)){
   const key=pid+(k==='capacity'?'/'+day:k==='score'?'/'+p.job:'')
   if(k==='score'&&!p.job)throw Error('R390 score')
   if((k==='alias'||k==='check')&&!confirm('Status im Fachbetriebsverzeichnis ändern? Das kann den Bieterzugriff sperren.'))return
   await send(k,{...p,partner:pid,rev:entry(firm(),k,key).rev,day})
  }else return
  await show(tab,'Gespeichert · '+(k==='scan'?'Geprüfte Kopie abgelegt':pages390[tab]))
 }
 async function simulate(f){
  const p=clean(f)
  const r=await rpc390('preview',{...p,rule:rid,rule_version:route().rule_version})
  routePreview=JSON.stringify(p)
  $('#preview390').innerHTML=box('Simulation · '+r.rows.length+' offene Hinweise',r.rows.map(t=>row(tag('Schritt '+t.stepno)+h(state.jobs.find(j=>j.id===t.jobid)?.label||'Akte')+tag(branches[t.branch]+' → '+who(t.person),!t.person))).join('')||empty('Keine passenden offenen Hinweise. Zeitplan und Grundregel prüfen.'))
 }
 dlg.addEventListener('input',e=>{
  if(e.target.name==='find400'){find400=e.target.value;candidates400()}
  if(e.target.closest('form[data-op]:not([data-op=rights],[data-op=search])'))dirty=true
  if(e.target.closest('form[data-op=route]')){routePreview='';$('#preview390').replaceChildren()}
  if(e.target.name==='body'||e.target.name==='job'&&tab==='files'&&scan)e.target.form.elements.checked.checked=false
 })
 dlg.addEventListener('change',e=>{
  const n=e.target.name,v=e.target.value
  if(n==='filter400'){filter400=v;candidates400();return}
  if(n==='upload390'){run390(()=>readScan(e.target));return}
  if(!['selectPerson','selectRule','selectFirm','chooseDay','dayJob','financeJob'].includes(n))return
  const old={selectPerson:person,selectRule:rid,selectFirm:pid,chooseDay:day,dayJob,financeJob:job}[n]
  if(working||!safe()){e.target.value=old;return}
  dirty=false
  if(n==='selectPerson'){person=v;team()}
  if(n==='selectRule'){rid=v;routePreview='';flows()}
  if(n==='selectFirm'){pid=v;partners()}
  if(n==='chooseDay'){day=v;partners()}
  if(n==='dayJob'){dayJob=v;partners()}
  if(n==='financeJob'){job=v;run390(finance)}
 })
 dlg.addEventListener('submit',e=>{e.preventDefault();run390(()=>submit(e.target))})
 dlg.oncancel=e=>{if(working||!safe())e.preventDefault()}
 dlg.onclose=()=>dlg.remove()
 dlg.onclick=e=>{
  const b=e.target.closest('button[data-do390]')
  if(!b||working)return
  const k=b.dataset.do390,v=b.dataset.val
  if(!['versions','simulate','pdf400'].includes(k)&&!safe())return
  run390(async()=>{
   if(k==='firm400'){pid=v;dirty=false;return partners()}
   if(k==='pdf400'){const f=loaded[Number(v)];return info(await output400(f.job,null,f.ref.slice(2),f.stamp))}
   if(k==='exit'){dlg.close();return}
   if(k==='person400'){person=v;return show('team')}
   if(k==='rule400'){rid=v;return show('flows')}
   if(k==='page'||k==='refresh'){if(v==='files')offset=0;return show(v||tab)}
   if(k==='simulate')return simulate(b.form)
   if(k==='done'){const [item,version,rev]=v.split('|');await send('done',{item,version,rev});notify390();return show(tab,'Hinweis bestätigt.')}
   if(k==='app'){dlg.close();return run(async()=>erpOpenApp(v))}
   if(k==='base'){dlg.close();const central=document.querySelector('#auto350 nav [data-wid=rules]');if(central)return central.click();return start350('rules')}
   if(k==='case'){
    dlg.close()
    if(own)return run(async()=>{opsTab='orders';opsCase=v;erpCaseTab='process'})
    await run(async()=>{erpStaffPage='r26_jobs'})
    const team=document.querySelector('#app gw-team[page=r26_jobs]')
    if(team&&profile?.staff_role){team.job=v;await team.load()}
    return
   }
   if(k==='company')return launch190('company')
   if(k==='money'){dlg.close();return start280()}
   if(k==='day'){day=v;dirty=false;return partners()}
   if(k==='prev'||k==='next'){offset=Math.max(0,offset+(k==='prev'?-60:60));return show('files')}
   if(k==='file')return detail(loaded[Number(v)])
   if(k==='scan'||k==='revision')return scanForm(k==='revision'?current:null)
   if(k==='versions'){
    const [kind,ref]=v.split('|'),r=await rpc390('changes',{kind,ref})
    $('#versions390')?.remove()
    const block=document.createElement('section')
    block.id='versions390'
    block.innerHTML=box('Änderungsverlauf',r.rows.map(t=>{
     const x=t.data
     const text=kind==='route'?[(x.active==='yes'?'Aktiv':'Pausiert'),({all:'Alle Prioritäten',normal:'Normal',high:'Hoch',urgent:'Dringend'})[x.priority],x.timing==='due'?'Nur fällig':'Alle Termine',x.target?who(x.target):'Phasenzuständigkeit',who(x.fallback),x.minutes+' Min.'].join(' · '):
     kind==='permit'?(x.active==='yes'?x.start+' bis '+x.until:'Deaktiviert'):kind==='handover'?x.reason+' · '+x.assignments.length+' an '+who(x.target):x.note
     return '<p>V'+h(t.rev)+' · '+h(format(t.at_time))+'<br>'+h(text)+'</p>'
    }).join('')||empty('Noch keine Änderungen dokumentiert.'))
    b.after(block);block.scrollIntoView({block:'nearest'})
   }
  })
 }
 run390(()=>show())
}
const steps390=["Anfrage erfasst", "Anfragenummer vergeben", "Kontaktdaten aufgenommen", "Kundendaten geprüft", "Leistungsumfang geklärt", "Budget und Termine geklärt", "Leistungsverzeichnis erstellt", "Leistungspositionen auf Vollständigkeit geprüft", "Kundenanforderungen bestätigt", "Leistungsverzeichnis intern freigegeben", "Geeignete Fachbetriebe erfasst", "Qualifikationen geprüft", "Verfügbarkeit bestätigt", "Kontaktaufnahme dokumentiert", "Rückmeldungen dokumentiert", "Angebot hinterlegt", "Angebote verglichen", "Kundenentscheidung dokumentiert", "Auftragsnummer vergeben", "Vertragsgrundlagen geprüft", "Vergütung geplant", "Termine abgestimmt", "Leistungsfortschritt dokumentiert", "Offene Supportfälle geklärt", "Vermittlungserfolg bestätigt", "Abschlussnachweise vorhanden", "Rechnung generiert", "Rechnung freigegeben", "Testversand dokumentiert", "Zahlung vollständig erfasst", "Provision kontrolliert", "Keine offenen Pflichtaufgaben", "Abschlussdokumentation erstellt", "Interne Bearbeitung beendet", "Abschlussprüfung bestätigt"]
