// R561–580. No persistent client cache of personnel, coordinates or case data.
function link580(page,job=''){
 if(!owner350()&&!(page==='mine'&&profile?.staff_role&&gwWorkspace()))return ''
 return '<button type="button" class="alt" aria-haspopup="dialog" data-network580="'+page+'" data-job580="'+esc(job)+'">'+
  ({firms:job?'Passende Fachbetriebe':'Fachbetriebsnetz',roster:'Personal & Einsatzplanung',mine:'Meine Arbeitsübersicht'})[page]+'</button>'
}
let start580=({'/fachbetriebe.html':'firms','/personalplanung.html':'roster','/r580-online.html':'firms'})[location.pathname]
function landing580(){if(start580&&owner350()){const name=start580;start580='';queueMicrotask(()=>open580(name))}}
document.addEventListener('click',e=>{
 const b=e.target.closest('[data-network580]')
 if(b&&!busy)open580(b.dataset.network580,b.dataset.job580)
})
function nextDay580(day,n){return new Date(Date.parse(day)+n*86400000).toISOString().slice(0,10)}
function match580(m,job,trade,day,skill=''){
 const entries=m.entries||[],get=k=>entries.find(e=>e.kind===k)?.data||{}
 const cap=entries.find(e=>e.kind==='capacity'&&e.data.day===day)?.data||{}
 const slots=cap.slots??(m.valid>=day?m.slots:null)
 const lat=cap.lat??m.lat,lon=cap.lon??m.lon,km=cap.km??m.km
 const known=(...a)=>a.every(x=>x!=null&&x!==''&&Number.isFinite(+x))
 const rad=x=>Math.PI*x/180
 let distance=null
 if(known(lat,lon,job?.lat,job?.lon)){
  const a=Math.sin(rad(lat-job.lat)/2)**2+Math.cos(rad(lat))*Math.cos(rad(job.lat))*Math.sin(rad(lon-job.lon)/2)**2
  distance=12742*Math.asin(Math.sqrt(Math.min(1,a)))
 }
 const lower=x=>String(x||'').trim().toLocaleLowerCase('de')
 const trades=[...new Set([m.trade,...m.trades||[]].filter(Boolean))]
 const reasons=[],warnings=[],check=get('check')
 if(m.blocked||m.held||check.state==='blocked')reasons.push(check.note&&check.state==='blocked'?'Sperre · '+check.note:'Verzeichnis oder Nachweis gesperrt')
 if(get('alias').canonical)reasons.push('Gebündelter Datensatz')
 if(!m.verified||!m.valid||m.valid<day)reasons.push('Verzeichnisfreigabe fehlt oder abgelaufen')
 if(!trade)reasons.push('Gewerk wählen')
 else if(!trades.some(t=>lower(t)===lower(trade)))reasons.push('Anderes Gewerk')
 if(skill&&!lower(m.skills).includes(lower(skill)))reasons.push('Spezialisierung fehlt')
 if(!(slots>0))reasons.push('Keine freie Kapazität')
 if(!job)reasons.push('Akte wählen')
 else if(distance==null||!km)reasons.push('Standort oder Radius fehlt')
 else if(distance>km)reasons.push('Außerhalb des Radius')
 for(const c of m.certs||[]){
  if(c.status==='withdrawn'||c.expires_on&&c.expires_on<day)reasons.push(c.name+' · '+(c.status==='withdrawn'?'zurückgezogen':'abgelaufen'))
  else if(c.status!=='verified')reasons.push(c.name+' · Prüfung ausstehend')
  else if(c.expires_on&&c.expires_on<=nextDay580(day,30))warnings.push(c.name+' · bis '+day560(c.expires_on))
 }
 if(!m.certs?.length)warnings.push('Keine Zertifikate hinterlegt')
 const r=m.response||{},onTime=r.due?Math.round(100*r.onTime/r.due):null
 const scores=entries.filter(e=>e.kind==='score').map(e=>e.data)
 const avg=list=>list?.length?list.reduce((a,x)=>a+Number(x),0)/list.length:null
 const stars=avg(scores.map(e=>e.score)),portal=avg(m.stars),internal=avg(m.grades)
 const complaints=scores.filter(e=>e.complaint).length
 if(complaints)warnings.push(complaints+' Bewertungen mit Reklamation')
 // Missing observations give no bonus. Show underlying samples alongside the ranking.
 const score=(stars||0)*6+(onTime||0)*.25+(r.hours==null?0:15/(1+r.hours/24))+
  (distance==null||!km?0:20*Math.max(0,1-distance/km))+Math.min(10,Number(slots||0)*2)
 return {m,trades,lat,lon,km,slots,distance,reasons,warnings,stars,portal,internal,complaints,count:scores.length,onTime,score,eligible:!reasons.length}
}
function open580(page,jobId=''){
 const own=owner350(),identity=profile
 if(!gwWorkspace()||document.getElementById('network580')||(!own&&(!profile?.staff_role||page!=='mine')))return
 const dlg=document.createElement('dialog'),h=v=>esc(String(v??''))
 const btn=(k,label,v='',primary=false)=>`<button type="button" data-do580="${k}" data-val="${h(v)}" class="${primary?'main580':''}">${h(label)}</button>`
 const tag=(label,bad=false)=>`<span class="pill580${bad?' warn580':''}">${h(label)}</span>`
 const bar=body=>'<div class="bar580">'+body+'</div>'
 const grid=body=>'<div class="grid580">'+body+'</div>'
 const card=(title,body)=>'<article><h3>'+h(title)+'</h3>'+body+'</article>'
 const fold=(title,body,open=false)=>'<details '+(open?'open':'')+'><summary>'+h(title)+'</summary>'+body+'</details>'
 const field=(k,l,v='',type='text',extra='')=>`<label>${h(l)}<input name="${k}" type="${type}" value="${h(v)}" ${extra}></label>`
 const select=(k,l,rows,v)=>`<label>${h(l)}<select name="${k}">${rows.map(([id,text])=>'<option value="'+h(id)+'" '+(String(id)===String(v)?'selected':'')+'>'+h(text)+'</option>').join('')}</select></label>`
 const form=(k,body,save)=>`<form data-edit580="${k}">${body}<button class="main580" type="submit">${h(save)}</button></form>`
 const empty=t=>'<p class="empty580">'+h(t)+'</p>'
 const date=day=>day560(day)||'offen'
 const steps=customElements.get('gw-team').catalog580()
 const titles=steps.map(s=>s[4])
 const options=(xs,k,l,all)=>[[all?'':'',all||'Bitte wählen'],...xs.map(t=>[t[k],t[l]])]
 const levels={none:'Gesperrt',read:'Lesen',submit:'Einreichen',approve:'Prüfen',direct:'Bearbeiten'}
 const valid=()=>dlg.isConnected&&identity===profile&&gwWorkspace()&&!!owner350()===own&&(!own||!ownerIdleExpired())
 let data,day='',trade='',skill='',q='',filter='',focus='',waiting=false,dirty=false,dept='',rights=null,edit='',history=null,cert=''
 const get=s=>dlg.querySelector(s)
 dlg.id='network580';dlg.setAttribute('aria-labelledby','title580')
 dlg.innerHTML='<header><div><small>GEWERKORA · R670 · TESTBETRIEB</small><h2 id="title580"></h2></div>'+bar((own?btn('switch',page==='firms'?'Personalplanung':'Fachbetriebe'):'')+btn('reload','Neu laden')+btn('close','Schließen'))+'</header><output role="status"></output><main></main>'
 document.body.append(dlg);dlg.showModal()
 const root=get('main'),note=t=>{get('output').textContent=t}
 const safe=()=>!dirty||confirm('Nicht gespeicherte Eingaben verwerfen?')
 const timer=setInterval(()=>{if(!valid()){clearInterval(timer);dlg.remove()}},1300)
 dlg.onclose=()=>{clearInterval(timer);dlg.remove()}
 dlg.oncancel=e=>{if(waiting||!safe())e.preventDefault()}
 async function rpc(op,p={}){
  if(!valid())throw Error('session')
  if(own)await ownerSessionCheck()
  if(!valid())throw Error('session')
  const result=await http('/rest/v1/rpc/gw_network580',{op,p})
  if(!valid()||!result)throw Error('session')
  return result
 }
 async function act(fn){
  if(waiting||!valid())return
  waiting=true;note('Wird geprüft …');dlg.setAttribute('aria-busy','true');root.inert=true
  try{const msg=await fn();if(valid())note(msg||'')}
  catch(e){if(!valid())return dlg.remove()
   note(({absent:'Am Fälligkeitstag liegt eine genehmigte Abwesenheit vor.',rights:'Für diesen Schritt fehlt die passende Berechtigung. Zuweisung und Freigabe prüfen.',changed:'Der Datensatz wurde geändert. Bitte neu laden.',profile:'Gewerke, Koordinaten und Radius prüfen.',task:'Aufgabe, Aufwand und Fälligkeit prüfen.'})[e.message.replace('R580 ','')]||'Vorgang nicht bestätigt. Bitte Eingaben, Sitzung und Rechte prüfen und neu laden.')}
  finally{waiting=false;root.inert=false;dlg.removeAttribute('aria-busy')}
 }
 const job=()=>data.jobs.find(b=>b.id===jobId)
 const firm=()=>data.rows.find(m=>m.id===focus)
 const person=()=>data.people.find(m=>m.uid===focus)
 const render=()=>page==='firms'?firms():roster()
 async function load(){
  const result=await rpc(page==='firms'?'firms':'roster')
  if(page!=='firms'&&result.owner!==own)throw Error('session')
  data=result;dirty=false;edit='';rights=null;history=null;cert=''
  if(!job())jobId=''
  if(!day||day<data.today)day=data.today
  if(page==='firms'&&!trade)trade=job()?.trade||''
  get('h2').textContent=page==='firms'?'Fachbetriebsnetz':own?'Personal & Einsatzplanung':'Meine Arbeitsübersicht'
  if(own)get('[data-do580=switch]').textContent=page==='firms'?'Personalplanung':'Fachbetriebe'
  render()
 }
 const list=()=>data.rows.map(x=>match580(x,job(),trade,day,skill)).sort((a,b)=>Number(b.eligible)-Number(a.eligible)||b.score-a.score||a.m.name.localeCompare(b.m.name,'de'))
 const distance=x=>x.distance==null?'Entfernung offen':x.distance.toFixed(1)+' km Luftlinie'
 const rating=x=>x==null?'offen':x.toFixed(1)+' / 5'
 function map(rows){
  const pos=(lat,lon)=>[(lon-5.5)*32,(55.4-lat)*50],show=(lat,lon)=>lat!=null&&lon!=null&&lat>46.8&&lat<55.4&&lon>5.5&&lon<15.5
  const pins=rows.filter(x=>show(x.lat,x.lon)),c=job(),r=rows.find(x=>x.m.id===focus)
  let ring=''
  if(r?.km&&show(r.lat,r.lon)){
   const [x,y]=pos(r.lat,r.lon)
   ring=`<ellipse cx="${x}" cy="${y}" rx="${32*r.km/(111*Math.cos(r.lat*Math.PI/180))}" ry="${50*r.km/111}" fill="#08786b20" stroke="#08786b" stroke-dasharray="4 3"/>`
  }
  const dot=(lat,lon,id,name,css)=>{const [x,y]=pos(lat,lon);return `<button type="button" class="pin580 ${css}" style="left:${x/3.2}%;top:${y/4.3}%" ${id?'data-do580="firm" data-val="'+h(id)+'"':'disabled'} title="${h(name)}" aria-label="${h(name)}"></button>`}
  return '<div class="map580"><svg viewBox="0 0 320 430" aria-label="Deutschland"><path fill="#d9e7ea" stroke="#9ab6be" d="'+germany520+'"/>'+ring+
   [['Hamburg',10,53.55],['Berlin',13.4,52.52],['Köln',6.96,50.94],['Frankfurt',8.68,50.11],['München',11.58,48.14]].map(([l,x,y])=>`<text x="${pos(y,x)[0]}" y="${pos(y,x)[1]}" font-size="10" text-anchor="middle" fill="#466575">${l}</text>`).join('')+'</svg>'+
   pins.map(x=>dot(x.lat,x.lon,x.m.id,x.m.name,x.eligible?'ok':'off')).join('')+(show(c?.lat,c?.lon)?dot(c.lat,c.lon,'',c.title,'job'):'')+'</div>'+
   '<small>Grün · passend &nbsp; Grau · prüfen &nbsp; Orange · Einsatzort. Radius der Auswahl näherungsweise. '+pins.length+' von '+rows.length+' im Kartenausschnitt. Natural Earth.</small>'
 }
 function firms(){
  const names=[...new Set([...oldTrades(),...data.rows.flatMap(x=>[x.trade,...x.trades||[]]),trade].filter(Boolean))]
  root.innerHTML=bar(btn('manage','Betrieb anlegen','',true)+btn('directory','Bieterfreigaben')+btn('blocked','Sperrliste'))+
   '<div class="search580">'+select('job','Anfrage oder Auftrag',options(data.jobs,'id','title','Ohne Akte'),jobId)+select('trade','Gewerk',[['','Alle'],...names.map(n=>[n,n])],trade)+
   field('day','Einsatztag',day,'date','min="'+data.today+'"')+field('skill','Spezialisierung',skill)+field('search','Firma oder Ort',q)+
   select('filter','Ansicht',[['','Alle Betriebe'],['fit','Empfohlen'],['expiry','Zertifikate prüfen'],['held','Gesperrt']],filter)+'</div><div id="results580"></div>'
  results()
 }
 function results(){
  const all=list(),fit=all.filter(x=>x.eligible)
  const expires=x=>(x.m.certs||[]).some(c=>c.status!=='verified'||c.expires_on&&c.expires_on<=nextDay580(day,30))
  const rows=all.filter(x=>(!q||[x.m.name,x.m.region,x.m.skills,...x.trades].join(' ').toLowerCase().includes(q.toLowerCase()))&&
   (!filter||filter==='fit'&&x.eligible||filter==='held'&&(x.m.held||x.m.blocked)||filter==='expiry'&&expires(x)))
  const current=rows.find(x=>x.m.id===focus)||rows[0]
  if(current?.m.id!==focus){focus=current?.m.id||'';history=null;cert=''}
  get('#results580').innerHTML=bar(tag(all.length+' Betriebe')+tag(fit.length+(fit.length===1?' Empfehlung':' Empfehlungen'))+tag(all.filter(x=>x.m.held||x.m.blocked).length+' gesperrt',all.some(x=>x.m.held||x.m.blocked))+btn('expires','Zertifikate prüfen · '+all.filter(expires).length))+
   fold('Wie wird empfohlen?', '<p>Wähle Akte, Gewerk und Tag. Standort, Radius, freie Plätze, Freigabe, gewünschte Spezialisierung und bekannte Zertifikate müssen passen. Rangfolge bis 100 Punkte aus Auftragsbewertung (30), termingerechten Antworten (25), Nähe (20), Antwortzeit (15) und Kapazität (10). Fehlende Messwerte erhalten keinen Bonus. Die Eignung und erforderliche Nachweise selbst prüfen.</p>')+
   '<div class="layout580"><aside>'+card('Deutschland',map(rows))+'</aside><section>'+card(rows.length+' Treffer','<div class="list580">'+(rows.map(x=>`<button type="button" data-do580="firm" data-val="${h(x.m.id)}" aria-pressed="${x===current}"><b>${h(x.m.name)}</b><small>${h(x.m.region)} · ${h(distance(x))} · ${h(x.slots??'–')} frei</small>${x.eligible?tag('Empfohlen · '+Math.round(x.score)+'/100'):tag(x.reasons[0],true)}</button>`).join('')||empty('Keine Treffer. Filter ändern oder Betrieb anlegen.'))+'</div>')+'</section><section id="file580">'+(current?firmFile(current):'')+'</section></div>'
 }
 function firmFile(x){
  const m=x.m,r=m.response||{},c=(m.certs||[]).find(t=>t.entry_id===cert)||{}
  const controls=bar(btn('manage','Kapazität, Bewertung & Sperre',m.id,true)+btn('history','Zusammenarbeit',m.id)+btn('master','Ansprechpartner & Akten',m.id))
  const profile=form('special',field('trades','Weitere Gewerke · durch Komma trennen',(m.trades||[m.trade]).join(', '),'text','required maxlength="1800"')+field('skills','Spezialisierungen',m.skills,'text','maxlength="500"')+
   grid(field('lat','Breitengrad',m.lat,'number','step="any" min="-90" max="90"')+field('lon','Längengrad',m.lon,'number','step="any" min="-180" max="180"')+field('km','Radius in km',m.km??50,'number','required min="1" max="1500"'))+'<small>Das Hauptgewerk bleibt im Verzeichnis. Tageswerte haben Vorrang.</small>','Profil speichern')
  const certForm=form('certificate',field('name','Zertifikat',c.name,'text','required maxlength="160"')+grid(field('checked_on','Geprüft am',c.checked_on||data.today,'date','required max="'+data.today+'"')+field('expires_on','Gültig bis',c.expires_on,'date'))+
   select('status','Prüfstatus',[['recorded','Erfasst'],['verified','Geprüft'],['withdrawn','Zurückgezogen']],c.status)+field('evidence','Nachweis / Quelle',c.evidence,'text','required minlength="3" maxlength="1500"'),'Nachweis speichern')
  return card(m.name,bar(x.trades.map(t=>tag(t)).join(''))+'<p>'+h(m.skills||'Keine Spezialisierung hinterlegt')+'</p>'+
   bar(tag((x.km??'–')+' km Radius')+tag((x.slots??'–')+' frei')+tag(distance(x)))+
   bar([...x.reasons,...x.warnings].map(t=>tag(t,true)).join(''))+controls+
   (history?fold('Verlauf · '+history.length,history.map(t=>'<p><b>'+h(gwProcessDate(t.at))+' · '+h(t.case||'Stammdaten')+'</b><br>'+h(({note:'Notiz',incoming:'Rückmeldung',outgoing:'Ausgang dokumentiert',phone:'Telefonat',draft:'Entwurf',status:'Status',document:'Dokument',followup:'Wiedervorlage',task:'Aufgabe',availability:'Verfügbarkeit',read:'Gelesen',score:'Bewertung',check:'Prüfung',capacity:'Kapazität',certificate:'Zertifikat',rating:'Beurteilung',contact:'Ansprechpartner',alias:'Bündelung'})[t.kind]||t.kind)+' · '+h(t.detail)+'</p>').join(''),true):'')+
   '<h4>Zusammenarbeit</h4><p>'+h(r.answered??0)+' von '+h(r.total??0)+' beantwortet · Ø '+h(r.hours??'–')+' Std.<br>Fristgerecht · '+h(x.onTime==null?'noch ohne Daten':x.onTime+' % ('+r.onTime+'/'+r.due+')')+'</p><p>Auftragsbewertung · '+rating(x.stars)+' ('+x.count+')<br>Portal · '+rating(x.portal)+' · Interne Bewertung · '+rating(x.internal)+'</p>'+
   fold('Gewerke & Einsatzradius',profile)+
   fold('Zertifikate · '+(m.certs?.length||0),bar((m.certs||[]).map(t=>btn('cert',t.name+' · '+(t.expires_on?date(t.expires_on):'unbefristet'),t.entry_id)).join('')+btn('cert','Neuer Eintrag'))+certForm,!!cert))
 }

 function roster(){
  const people=data.people.filter(t=>!dept||t.department===dept)
  const t=people.find(t=>t.uid===focus)||people[0]
  focus=t?.uid||''
  const departments=[...new Set(data.people.map(t=>t.department).filter(Boolean))]
  const tools=own?bar(btn('app','Rollen & Vertretung','r26_people')+btn('app','Abteilungen, Schichten & Urlaub','erp_hr')+btn('app','Akten verteilen','r26_team')+btn('rights','Workflow-Rechte')):bar(btn('app','Mein Konto','r26_profile')+btn('app','Schulung & Wissenstest','r26_learn')+btn('app','Personal & Urlaub','hr')+btn('app','Meine Aufgaben','all')+btn('app','Auftragsakten','r26_jobs'))
  const workload=p=>{
   const due=data.tasks.filter(w=>w.person===p.uid&&w.state==='open'&&w.due<=nextDay580(data.monday,6))
   const effort=due.reduce((s,w)=>s+w.minutes,0)
   const target=p.target==null?null:Math.round(p.target*(5-p.absence_days)/5)
   const pct=target?Math.round((p.worked+effort)*100/target):null
   return {effort,target,pct,late:due.filter(w=>w.due<data.today).length}
  }
  root.innerHTML=tools+(own?bar(select('dept','Abteilung',[['','Alle'],...departments.map(d=>[d,d])],dept)+tag(people.length+' Personen')+tag(people.filter(p=>p.away).length+' heute abwesend')+tag(people.filter(p=>workload(p).pct>100).length+' überplant',true)):'')+
   (t?'':'<p>Keine Mitarbeiterakte vorhanden. Unter Rollen &amp; Vertretung kannst du ein Testkonto einrichten.</p>')
  if(!t)return
  const p=workload(t),rep=data.people.find(g=>g.uid===t.deputy)
  const hrs=n=>n==null?'–':(n/60).toLocaleString('de-DE',{maximumFractionDigits:2})+' h'
  const tasks=data.tasks.filter(w=>w.person===t.uid)
  const plan=edit&&tasks.find(w=>w.id===edit)
  const list=own?'<aside class="list580">'+people.map(m=>{
   const s=workload(m)
   return `<button type="button" aria-pressed="${m===t}" data-do580="person" data-val="${h(m.uid)}"><b>${h(m.name)}</b><small>${h(m.position||'Rolle offen')} · ${h(m.department||'Ohne Abteilung')}</small>${tag(m.away?'Abwesend':!m.ready?'Freigabe offen':s.pct==null?'Soll prüfen':s.pct+' %',m.away||!m.ready||s.pct>100)}</button>`
  }).join('')+'</aside>':''
  const facts=card(t.name,bar(tag(t.position||'Ohne Profil')+tag(t.ready?'Arbeitszugang frei':'Zugang prüfen',!t.ready)+tag(t.away?'Heute abwesend':'Keine genehmigte Abwesenheit heute',t.away))+
   '<p>'+h([t.department,t.title,t.employment,t.team].filter(Boolean).join(' · '))+'</p>'+
   (own?'<p>Vertretung · '+h(rep?rep.name+' · '+date(t.start_on)+' – '+date(t.end_on):'Keine')+'</p>'+
    (rep&&(!rep.ready||rep.away)?tag('Vertretung heute nicht verfügbar',true):'')+
    (t.scope_department!==t.department?'<p>Rechteabteilung · '+h(t.scope_department||'offen')+'. Organisationsabteilung und Zugriffsbereich getrennt prüfen.</p>':''):'')+
   fold('Abwesenheiten · '+(t.absences||[]).length,(t.absences||[]).map(r=>'<p>'+h(r.kind==='leave'?'Urlaub':'Abwesenheit')+' · '+date(r.start)+' – '+date(r.end)+' · '+h(({approved:'Genehmigt',rejected:'Abgelehnt',withdrawn:'Zurückgezogen'})[r.state]||'Offen')+'</p>').join('')||empty('Keine Einträge ab dieser Woche.'))+
   fold('Einarbeitung & Nachweise',bar([[t.active,'Konto'],[t.enabled,'Profil'],[t.intro,'Stammdaten'],[t.passed,'Wissenstest'],[t.released,'Freigabe']].map(([ok,label])=>tag(label+' · '+(ok?'✓':'offen'),!ok)).join(''))+
    '<p>Pflichtnachweis · '+h(t.required||'Keiner')+'</p>'+bar((t.files||[]).map(f=>tag(f.kind+' · '+f.state+' · '+(f.expires?date(f.expires):'ohne Frist'),f.state!=='geprüft'||f.expires&&f.expires<data.today)).join(''))+
    btn('app',own?'Profil & Nachweise öffnen':'Zur Einarbeitung',own?'r26_people':'r26_learn'),!t.ready))
  const time=card('Woche ab '+date(data.monday),bar(tag('Soll · '+hrs(t.target))+tag('Schichten · '+hrs(t.planned))+tag('Erfasst · '+hrs(t.worked))+tag('Offene Planung · '+hrs(p.effort)))+
    '<h3>'+h(p.pct==null?'Keine berechenbare Quote':p.pct+' % verplant')+'</h3>'+(p.pct==null?'':'<progress max="100" value="'+Math.min(100,p.pct)+'"></progress>')+
    '<p>'+hrs(p.target)+' verfügbar · '+p.late+' überfällig · '+t.assigned+' weitere Aktenaufgaben</p><small>Erfasste Zeit plus offene Planaufgaben bis Sonntag, einschließlich Rückstand. Genehmigte Abwesenheiten mindern das Soll anteilig von Montag bis Freitag. Schichten und Aktenaufgaben ohne Aufwand werden separat angezeigt.</small>')
  const audit=own?card('Zugriff je Arbeitsschritt',bar(tag('Bereich · '+(t.reach||'offen'))+tag('Leitung · '+(t.leader==='true'?'ja':'nein'))+tag('Testfinanzen · '+(t.finance==='true'?'ja':'nein'))+tag('Testpost · '+(t.mail==='true'?'ja':'nein')))+
    select('auditJob','Akte',options(data.jobs,'id','title'),jobId)+bar(btn('audit','35 Schritte prüfen','',true))+
    (rights?bar(tag('Post & Dokumente · '+(rights[0].mail?'ja':'nein'),!rights[0].mail)+tag('Testfinanzen · '+rights.filter(r=>r.simulation).length+'/4')+tag('Aktenaufgaben · '+(rights[31].case_task?'ja':'nein'))+tag('Prüfrecht · '+rights.filter(r=>r.review).length+'/35'))+'<small>Profil → effektives Aktenrecht. Planung und Workflow-Hinweise haben zusätzliche Bedingungen. Einzelaktionen prüfen weiterhin die fachlichen Voraussetzungen.</small><div class="rights580">'+rights.map(r=>`<div><b>${r.step} · ${h(titles[r.step-1])}</b><br>${h(levels[r.profile])} → ${h(levels[r.effective])}<br>${h(r.assigned?data.people.find(m=>m.uid===r.assigned)?.name||'Zugeordnet':'Keine Zuweisung')} ${tag('Planung '+(r.plan?'ja':'nein'),!r.plan)} ${tag('Hinweis '+(r.route?'ja':'nein'),!r.route)}${r.review?tag('Prüfen'):''}${r.simulation?tag('Simulation'):''}</div>`).join('')+'</div>':'<p>Die Auswahl ändert keine Berechtigungen.</p>')):''
  const planForm=own?fold(plan?'Aufgabe neu verteilen':'Planaufgabe verteilen',form('plan',
    (plan?select('person','Zielperson',data.people.map(m=>[m.uid,m.name]),plan.person):select('job','Akte',options(data.jobs,'id','title'),jobId)+select('step','Schritt',titles.map((v,i)=>[i+1,(i+1)+' · '+v]),rights?.find(r=>r.plan)?.step||1))+
    field('title','Aufgabe',plan?.title,'text','required minlength="3" maxlength="160"')+grid(field('due','Fällig',plan?.due>=data.today?plan.due:data.today,'date','required min="'+data.today+'"')+field('minutes','Minuten',plan?.minutes??30,'number','required min="1" max="1440"'))+
    '<small>Nur mit passender Aktenberechtigung. Eine Vertretung erhält keine zusätzlichen Rechte.</small>','Verbindlich im Testplan speichern'),!!plan):''
  const work=card('Arbeitsübersicht',planForm+(tasks.map(w=>'<div class="task580"><b>'+h(w.title)+'</b><p>'+h(w.project)+' · '+h(titles[w.step-1])+'</p>'+
   bar(tag(date(w.due)+' · '+hrs(w.minutes),w.state==='open'&&w.due<data.today)+tag(w.state==='done'?'Erledigt':w.state==='cancelled'?'Storniert':'Offen')+
    (w.state==='open'&&(!w.eligible||w.absent)?tag(!w.eligible?'Rechte prüfen':'Abwesenheit',true):''))+
   (w.state==='open'?bar(btn('complete','Erledigt',w.id)+(own?btn('edit','Neu verteilen',w.id)+btn('cancel','Stornieren',w.id):'')):'')+'</div>').join('')||empty('Keine Planaufgaben.'))+
   fold('Akten & Phasen · '+(t.cases||[]).length,(t.cases||[]).map(c=>'<p>'+h(c.title)+' · '+h(c.phase?'Phase '+c.phase:'Ganze Akte')+' · '+date(c.due)+'</p>').join('')+btn('app','Auftragsakten','r26_jobs')))
  root.insertAdjacentHTML('beforeend','<div class="'+(own?'layout580':'grid580')+'">'+list+'<section>'+facts+time+'</section><section>'+work+audit+'</section></div>')
 }
 dlg.oninput=e=>{
  const k=e.target.name
  if(e.target.form?.dataset.edit580){dirty=true;return}
  if(k==='search'||k==='skill'){
   if(!safe()){e.target.value=k==='search'?q:skill;return}
   dirty=false
   if(k==='search')q=e.target.value;else skill=e.target.value
   results()
  }
 }
 dlg.onchange=e=>{
  const t=e.target,k=t.name,v=t.value
  if(t.form||!['trade','job','day','filter','dept','auditJob'].includes(k))return
  if(!safe()){t.value=({trade,job:jobId,day,filter,dept,auditJob:jobId})[k];return}
  dirty=false;edit='';rights=null;history=null;cert=''
  if(k==='trade')trade=v
  if(k==='job'||k==='auditJob'){jobId=v;trade=job()?.trade||''}
  if(k==='day')day=v>=data.today?v:data.today
  if(k==='filter')filter=v
  if(k==='dept')dept=v
  render()
 }
 dlg.onsubmit=e=>{
  e.preventDefault()
  const f=e.target,k=f.dataset.edit580,p=Object.fromEntries(new FormData(f))
  act(async()=>{
   if(!own||!confirm('Änderung im geschützten Testbetrieb speichern?'))return
   if(k==='special')await rpc(k,{partner:focus,...p,trades:p.trades.split(',').map(t=>t.trim()).filter(Boolean),rev:firm().rev||0,confirm:'yes'})
   else if(k==='certificate'){
    await ownerSessionCheck()
    const c=firm().certs?.find(c=>c.entry_id===cert)
    const result=await ownerActionRpc('gw_erp_partner_master_write',{p_job:null,p_master:focus,p_action:k,p_data:{...p,entry_id:cert,expected:c?.expected||'0',confirmed:true}})
    if(!result?.recorded||result.external_action!==false)throw Error('certificate')
   }else if(k==='plan'){
    const task=data.tasks.find(t=>t.id===edit)
    if(!task&&(!p.job||!focus))return 'Bitte eine Akte und Person auswählen.'
    const person=task?p.person:focus
    await rpc('plan',{...p,person,job:task?.job||p.job,step:task?.step||p.step,id:edit,rev:task?.rev||0,confirm:'yes'})
    focus=person;dept=''
   }else throw Error('operation')
   await load();return 'Gespeichert.'
  })
 }
 dlg.onclick=e=>{
  const b=e.target.closest('[data-do580]')
  if(!b||waiting||!valid()||!safe())return
  const k=b.dataset.do580,v=b.dataset.val
  dirty=false
  act(async()=>{
   if(k==='close')return dlg.close()
   if(k==='switch'){trade='';page=page==='firms'?'roster':'firms';focus='';root.innerHTML='';return load()}
   if(k==='reload')return load()
   if(k==='firm'||k==='person'){focus=v;edit='';cert='';history=null;rights=null;render();get(k==='firm'?'#file580':'.layout580 section')?.scrollIntoView({block:'nearest'});return}
   if(k==='blocked'||k==='expires'){filter=k==='blocked'?'held':'expiry';q='';return firms()}
   if(k==='history'){history=(await rpc('timeline',{partner:focus})).rows;return results()}
   if(k==='cert'){cert=v;results();const panel=get('form[data-edit580=certificate]').closest('details');panel.open=true;panel.scrollIntoView({block:'nearest'});return}
   if(k==='audit'){
    if(!jobId)return 'Bitte eine Akte auswählen.'
    rights=(await rpc('audit',{job:jobId,person:focus})).rows;roster();get('.rights580').scrollIntoView({block:'nearest'});return
   }
   if(k==='edit'){edit=v;roster();get('[data-edit580=plan]').scrollIntoView({block:'nearest'});return}
   if(k==='cancel'||k==='complete'){
    const w=data.tasks.find(w=>w.id===v)
    if(!w||!confirm((k==='complete'?'Planaufgabe abschließen?':'Planaufgabe stornieren?')+' Der Prozessschritt bleibt unverändert.'))return
    await rpc(k,{id:v,rev:w.rev,confirm:'yes'});await load();return 'Aufgabe aktualisiert.'
   }
   if(k==='master'&&own&&firm()?.id===v){
    if(opsCase&&!confirm('Stammdaten öffnen? Ungespeicherte Eingaben in der Akte können verloren gehen.'))return
    dlg.close()
    await run(async()=>{erpOpenApp('companies');gwMasterScope='directory';gwMasterQuery='';gwMasterId=v})
    document.querySelector('#gw-master-panel')?.scrollIntoView({block:'start'})
    return
   }
   if(k==='manage'||k==='rights'){dlg.close();return launch390(k==='manage'?'partners':'team',jobId,k==='manage'?v:focus,day)}
   if(k==='app'||k==='directory'){
    const dest=k==='directory'?'erp_tenders55':v
    dlg.close()
    await run(async()=>{if(own)erpOpenApp(dest);else erpStaffPage=dest})
    const t=document.querySelector('#app gw-team[page=r26_people]')
    if(t&&own&&dest==='r26_people'&&focus){t.uid=focus;if(t.o)t.draw()}
   }
  })
 }
 act(load)
}
