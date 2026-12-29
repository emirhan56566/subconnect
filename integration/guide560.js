// R551–560. Keep the 35 canonical checkpoints. "settle" is a second action of commission.
const phases560=[
 'request inquiry_number contact','customer_review scope_review budget_review lv_created lv_review lv_customer lv_approved',
 'candidates qualification_review capacity','contacted response offers','compare decision',
 'order_number contract_review fee','schedule monitor support','success proof','invoice approval sent paid commission',
 'tasks report internal_stage closed'
].map(s=>s.split(' '))
const keys560=phases560.flat()
const depends560={
 customer_review:'contact',scope_review:'lv_created',lv_review:'lv_created',lv_customer:'lv_created',
 lv_approved:'lv_created lv_review lv_customer',qualification_review:'candidates',capacity:'candidates',
 contacted:'candidates',response:'contacted',offers:'candidates',compare:'offers',decision:'offers compare',
 contract_review:'order_number',schedule:'order_number',monitor:'order_number',success:'fee',proof:'schedule',
 invoice:'fee success proof',approval:'invoice',sent:'approval',paid:'sent',commission:'paid',settle:'commission',
 internal_stage:'tasks support report commission settle',closed:'internal_stage'
}
// Trade name, questionnaire, additional check, next destination after the scope is in place.
const trades560=[
 ['Rohbau','Allgemein','Pläne und Bauabschnitte abgleichen','scope_review'],
 ['Trockenbau','Trockenbau','Aufbau, Beplankung und Brandschutz klären','lv_review'],
 ['Malerarbeiten','Malerarbeiten','Flächen und Untergrund je Raum aufnehmen','lv_review'],
 ['Fliesen & Boden','Bodenbelag','Belag, Verlegemuster und Untergrund klären','lv_review'],
 ['Elektro','Elektroinstallation','Fachliche Eignung und Prüfnachweis prüfen','qualification_review'],
 ['Sanitär & Heizung','Sanitär_Heizung_Klima','Zugänglichkeit und Abschaltzeiten abstimmen','budget_review'],
 ['Klima & Lüftung','Sanitär_Heizung_Klima','Gerätestandort, Luftführung und Schallschutz festhalten','scope_review'],
 ['Tiefbau & Glasfaser','Tiefbau','Leitungspläne und erforderliche Freigaben klären','scope_review'],
 ['Photovoltaik','Elektroinstallation','Dach, Zählerplatz und Fachbetrieb abgleichen','qualification_review'],
 ['Dach & Fassade','Dach','Schadstellen und Zugang dokumentieren','scope_review'],
 ['Gerüstbau','Allgemein','Standzeit und Nutzung öffentlicher Flächen klären','budget_review'],
 ['Gebäudereinigung','Gebäudereinigung','Turnus, Zutritt und Schlüsselübergabe abstimmen','budget_review'],
 ['Hausmeisterservice','Allgemein','Intervalle, Bereitschaft und Saisonleistungen klären','budget_review'],
 ['Leckageortung & Trocknung','Allgemein','Schaden, Messprotokoll und Soforttermine abgleichen','budget_review'],
 ['Sanierung','Allgemein','Bestand und Bauabschnitte mit dem Kunden abstimmen','lv_customer'],
 ['Abbruch & Entsorgung','Abriss','Entsorgungsweg und nötige Fachnachweise prüfen','qualification_review'],
 ['Garten & Landschaft','Garten_Landschaftsbau','Zufahrt, Erdarbeiten und Abfuhr dokumentieren','lv_review'],
 ['Sonstige','Allgemein','Ziel, Leistungsgrenzen und Anforderungen dokumentieren','scope_review']
]
function trade560(d){
 const g=d.guide560||{},w=d.workbench||{}
 const vals=[g.trade,d.trade560,...(w.lv?.positions||[]).map(x=>x.trade),w.intake?.sector,g.sector]
 for(const v of vals){
  const found=trades560.find(t=>t[0].toLowerCase()===String(v||'').trim().toLowerCase())
  if(found&&found[0]!=='Sonstige')return found
 }
 return trades560[({cleaning:11,electrical:4,landscaping:16,plumbing:5,painting:2})[g.sector]??17]
}
function catalog560(d,config){
 const k=trade560(d)[1]
 return Array.isArray(config?.extras?.[k])?k:'Allgemein'
}
function steps560(d){
 const all=d.steps||[],idx=new Map(all.map(x=>[x.key,x]))
 const complete=phases560.every((phase,i)=>phase.every(k=>idx.get(k)?.phase_no===i+1))&&idx.size===all.length&&all.length===35+Number(idx.has('settle'))&&(!idx.has('settle')||idx.get('settle').phase_no===9)
 const rows=keys560.map((k,i)=>{
  const raw=idx.get(k),sub=k==='commission'?idx.get('settle'):null
  const x=sub&&raw?.done?sub:raw
  return {key:k,n:i+1,raw,x,sub,done:raw?.done===true&&!raw.stale&&(!sub||sub.done===true&&!sub.stale)}
 })
 const count=rows.filter(r=>r.done).length
 const finished=complete&&count===35&&!!(d.closed||d.finished170)
 return {complete,rows,count,finished,pct:finished?100:Math.min(99,Math.round(count*100/35))}
}
const jump560=(x,label)=>`<button type="button" class="alt" data-go560="${esc(x.key)}">${esc(label)}</button>`
const day560=x=>x?.split('-').reverse().join('.')||''
const late560=(x,today)=>x&&x<today?Math.round((Date.parse(today)-Date.parse(x))/86400000):0
function callKey560(k){
 if(k==='contact'||k==='request')return 'contact'
 if(k==='budget_review')return 'budget'
 if(k==='schedule')return 'schedule'
 if(k==='lv_created'||k==='lv_review')return 'lv'
 return Object.hasOwn(gwCallReviews,k)?'review:'+k:''
}
function sources560(d,k){
 const s=d.guide560?.sections||{},names=new Set([callKey560(k)])
 if(k==='schedule')names.add('review:schedule')
 if(k==='scope_review'||k==='lv_created')names.add('extra')
 return [...names].filter(key=>key&&s[key]).map(key=>({key,...s[key]}))
}
function issues560(d,x){
 const k=x.key,g=d.guide560,ledger=d.ledger100||d.ledger170,b=ledger?.bill
 const docs=d.documents||[],isReviewed=(...kinds)=>docs.some(t=>t.state==='reviewed'&&kinds.includes(t.kind))
 const byKey=key=>d.steps.find(s=>s.key===key)
 const tasks=(g?.tasks||[]).filter(t=>t.step===k||k==='tasks')
 const deps=(depends560[k]||'').split(' ').map(byKey).filter(v=>v&&!v.done)
 const inputs=sources560(d,k)
 const reasons=[],checks=[]
 if(x.stale)reasons.push('Grundlage geändert. Früheren Nachweis erneut prüfen.')
 if(x.pilot_block)reasons.push('Im Pilotbetrieb gesperrt.')
 const waiting=x.waiting&&!x.done?(g?.waiting?.[k]||x.due_on):null
 if(x.waiting&&!x.done)reasons.push('Rückmeldung ausstehend'+(waiting?' bis '+day560(waiting):'')+'.')
 if(inputs.some(v=>v.status==='conflict'||v.status==='pending'))reasons.push('Gesprächsentwurf offen. Angaben abgleichen, bevor du sie übernimmst.')
 for(const t of tasks)if(t.before?.length)reasons.push(t.title+' wartet auf '+t.before.join(', ')+'.')
 if(!x.done){
  if(k==='contract_review'&&!isReviewed('mediation_agreement','commission_agreement','order_confirmation'))reasons.push('Intern geprüfte Vertragsunterlage fehlt.')
  if(k==='support'&&(ledger?.blocked||!x.eligible))reasons.push('Offene Supportfälle prüfen und abschließen.')
  if(k==='proof'){
   if(!d.accepted)reasons.push('Abnahme prüfen. Offene Mängel klären.')
   if(!isReviewed('mediation_evidence','service_evidence','completion_report'))reasons.push('Geprüfter Vermittlungs-, Leistungsnachweis oder Abschlussbericht fehlt.')
  }
  if(k==='report'){
   if(!isReviewed('completion_report'))reasons.push('Geprüfter Abschlussbericht fehlt.')
   if(!d.quality?.final)reasons.push('Abschlusskontrolle in diesem Schritt ausfüllen.')
   const n=docs.filter(t=>t.state==='draft').length
   if(n)reasons.push('Noch ungeprüfte Dokumententwürfe · '+n)
  }
  if(k==='tasks'&&d.open_tasks>0)reasons.push('Offene Aufgaben · '+d.open_tasks)
  if(k==='budget_review'&&d.budget?.checks){
   const names={budget:'Budget',start:'Beginn',end:'Ende',timing:'Terminbindung',customer:'Kundenabstimmung'}
   for(const [key,v] of Object.entries(d.budget.checks))if(!v)checks.push(names[key]||key)
  }
  if(ledger&&x.phase_no>=9&&!['tasks','report'].includes(k)){
   if(ledger.error)reasons.push('Testabrechnung nicht geladen. Akte aktualisieren.')
   if(ledger.blocked)reasons.push('Offener Supportfall sperrt den Abschluss.')
   if(b?.dispute)reasons.push('Strittigen Testbeleg klären.')
   if(b?.state==='cancelled')reasons.push('Testbeleg storniert. Ersatzbeleg prüfen.')
   if(k==='paid'&&b&&b.gross-b.credit!==b.paid)reasons.push('Zahlungsdifferenz · '+f100Money(b.gross-b.credit-b.paid))
   if(k==='commission'&&b&&ledger.plan!==b.gross-b.credit)reasons.push('Belegsumme und Vergütungsplanung weichen ab.')
   if(['failed','queued','sent'].includes(b?.delivery280))reasons.push('Testzustellung noch nicht bestätigt.')
  }else if(d.workbench&&k!=='closed'&&k!=='contact'){
   for(const v of gwWorkChecks(d,x))if(!v.ok&&!/optional|falls erfasst/i.test(v.l))checks.push(v.l)
  }
  if(k==='contact'&&d.workbench){
   const c=d.workbench.contact||{}
   if(!c.name)checks.push('Auftraggeber')
   if(!c.email_present&&!c.phone_present)checks.push('E-Mail oder Telefon')
  }
  if(k==='closed'&&d.reason170)reasons.push(d.reason170)
  if(!x.eligible&&x.mode==='manual'&&!deps.length&&!reasons.length)reasons.push('Die Grundlage für die fachliche Freigabe fehlt. '+x.guide)
 }
 const due=[waiting,x.task?.due_on,...tasks.map(t=>t.due),k==='paid'&&!x.done&&b?.state==='sent'&&b.gross>b.credit+b.paid?b.due:null].filter(Boolean).sort()[0]
 const late=late560(due,g?.today||berlinDate())
 return {inputs,reasons,checks:[...new Set(checks)],deps:x.done?[]:deps,late,due}
}
function action560(d,x){
 const ledger=d.ledger100&&x.phase_no>=9&&!['tasks','report'].includes(x.key)
 if(ledger||x.key==='closed')return `<button type="button" class="alt" data-focus560="${esc(x.key)}">Zur Aktion</button>`
 return gwStepLink(x,gwWorkActions[x.key]||'Arbeitsbereich öffnen')
}
function advice560(d,x){
 if(!owner350()||d.pilot||!keys560.includes(x.key)&&x.key!=='settle')return ''
 const {reasons,deps,checks,inputs,late,due}=issues560(d,x)
 const call=callKey560(x.key)
 const proof=x.done?(x.exempt?'Begründete Ausnahme':x.mode==='auto'?'Automatisch nachgewiesen':'Bestätigung erfasst'):''
 const marker=inputs.map(i=>`<span>${esc(gwCallSectionName(i.key))} · ${esc(gwCallStatus[i.status]||'Entwurf')}</span>`).join('')
 return `<aside class="advice560">${proof?'<b>✓ '+esc(proof)+'</b>':''}
 ${late?'<strong class="late560">Überfällig · '+late+(late===1?' Tag':' Tage')+' · '+day560(due)+'</strong>':''}
 ${reasons.map(m=>'<p>'+esc(m)+'</p>').join('')}
 ${checks.length?'<details><summary>Prüfhinweise · '+checks.length+'</summary><ul>'+checks.map(t=>'<li>'+esc(t)+'</li>').join('')+'</ul></details>':''}
 ${marker?'<div class="sources560">'+marker+'</div>':''}
 <div class="bar560">${deps.map(s=>jump560(s,'Zuerst · '+s.title)).join('')}
 ${d.ledger100&&x.phase_no>=9&&!['tasks','report'].includes(x.key)?gwStepLink(x,'Bereich öffnen'):''}
 ${call&&!x.done?gwCallButton('Im Gespräch klären',call):''}</div></aside>`
}

function guide560(d){
 if(!owner350()||d.pilot)return ''
 const m=steps560(d)
 if(!m.complete)return '<div class="guide560" role="alert">Schrittliste unvollständig. Akte neu laden und die Daten vor dem Abschluss prüfen.</div>'
 const g=d.guide560,trade=trade560(d),q=trades27[trades560.indexOf(trade)]
 const extra=g?.sections?.extra?.data,answers=extra?.answers?.[extra.catalog]
 const text=answers?gwCallExtraNotes(extra,extra.catalog):''
 const pending=Object.values(answers||{}).filter(x=>x.status==='later'||x.status==='estimated').length
 const todo=m.rows.filter(r=>!r.done)
 const lines=m.rows.map(r=>({...r,...issues560(d,r.x)}))
 const overdue=lines.filter(t=>t.late).sort((a,b)=>b.late-a.late)
 const blocked=lines.filter(r=>!r.done&&(r.reasons.length||r.deps.length||r.x.mode==='manual'&&!r.x.eligible))
 const find=k=>lines.find(r=>r.key===k&&!r.done)
 const focus=find(trade[3])
 const next=overdue[0]||find('request')||find('inquiry_number')||find('contact')||find('customer_review')||find('lv_created')||
  (focus&&!focus.deps.length&&(focus.x.mode!=='manual'||focus.x.eligible)?focus:null)||lines.find(r=>!r.done&&!r.deps.length&&(r.x.mode!=='manual'||r.x.eligible))||lines.find(r=>!r.done)
 const summary=(key,label,n)=>`<button type="button" data-filter560="${key}" aria-pressed="false"><strong>${n}</strong>${label}</button>`
 const row=r=>{
  const x=r.x,block=blocked.includes(r)
  const status=r.done?'Erledigt':x.stale?'Nachweis veraltet':x.waiting?'Wartet':block?'Klärung nötig':x.mode==='manual'?'Prüfung offen':'Offen'
  const why=r.reasons[0]||(r.deps.length?'Zuerst · '+r.deps[0].title:r.done?'':x.guide)
  return `<article data-line560="${[!r.done?'open':'done',block?'issue':'',r.late?'late':''].join(' ')}">
   <div><small>${r.n} · ${esc(status)}${r.due?' · '+day560(r.due):''}</small><b>${esc(r.raw.title)}</b>${r.sub?'<small>Inklusive Finanzabschluss</small>':''}
   ${r.late?'<strong class="late560">'+r.late+(r.late===1?' Tag':' Tage')+' überfällig</strong>':''}
   ${why?'<span>'+esc(why)+'</span>':''}</div>
   <div class="bar560">${jump560(x,'Schritt '+r.n)}${action560(d,x)}</div></article>`
 }
 return `<div class="guide560">
  <div class="bar560"><b>Prozessprüfung · ${m.count} von 35</b>${queueButton560()}
   <button type="button" class="alt" data-refresh560>Neu prüfen</button></div>
  ${!g?'<p role="alert">Gesprächs- und Fristdaten unvollständig. Akte neu laden.</p>':''}
  <div class="stats560">${summary('all','Prüfpunkte',35)}${summary('open','Offen',todo.length)}${summary('issue','Klärung',blocked.length)}${summary('late','Überfällig',overdue.length)}</div>
  <div class="next560"><div><small>${esc(trade[0])} · ${next?.late?'Eskalation':'Nächster Schritt'}</small><b>${esc(next?.x.title||(m.finished?'Abschluss bestätigt':'Abschlussstand prüfen'))}</b>
  ${next?'<span>'+esc(next.reasons[0]||next.x.guide)+'</span>':''}</div><div class="bar560">${next?jump560(next.x,'Jetzt bearbeiten'):'<button type="button" data-progress170="'+esc(d.job_id)+'">Abschlussprotokoll</button>'}</div></div>
  <details class="trade560"><summary>${esc(trade[0])} · ${esc(trade[2])}</summary>
   <p>${esc(q[0])} ${esc(q[1])}</p><p>${esc(q[2])} ${esc(q[3])}</p>
   ${text?'<div class="answers560"><b>Aus dem Gespräch · '+esc(extra.catalog)+'</b><p>'+esc(text)+'</p>'+(pending?'<strong>Zu klären · '+pending+' geschätzte oder ausstehende Angaben</strong>':'')+'</div>':''}
   <div class="bar560">${gwCallButton('Gewerksfragen öffnen','extra') }${jump560(m.rows.find(r=>r.key===trade[3]).x,'Schwerpunkt prüfen')}</div></details>
  <div data-results560 hidden>${phases560.map((keys,i)=>`<section><h4>${i+1} · ${esc(lines.find(r=>r.raw.phase_no===i+1).raw.phase_title)}</h4>${lines.filter(r=>r.raw.phase_no===i+1).map(row).join('')}</section>`).join('')}<p hidden data-empty560>Keine passenden Schritte.</p></div>
 </div>`
}
const queueButton560=()=>owner350()?'<button type="button" class="alt" data-queue560>Prozessfristen</button>':''
async function load560(d,j){
 if(!owner350()||j.pilot||d.pilot)return
 d.trade560=j.trade
 try{
  const result=await ownerActionRpc('gw_guide560',{p_job:j.id})
  if(owner350()&&result?.job===j.id&&Array.isArray(result.tasks)&&result.sections)d.guide560=result
 }catch{/* Existing guide remains usable if the extension is unavailable. */}
}
async function queue560(){
 if(!owner350()||document.getElementById('queue560'))return
 const dlg=document.createElement('dialog'),owner=profile
 dlg.id='queue560';dlg.setAttribute('aria-label','Prozessfristen')
 dlg.innerHTML='<header><div><small>GEWERKORA · R560 · TESTBETRIEB</small><h2>Prozessfristen</h2></div><button type="button" data-close>Schließen</button></header><div class="body540"><p>Fristen werden geprüft …</p></div>'
 document.body.append(dlg);dlg.showModal();dlg.onclose=()=>dlg.remove()
 dlg.onclick=e=>{if(e.target.closest('[data-close]'))dlg.close()}
 const body=dlg.querySelector('.body540')
 try{
  await ownerSessionCheck()
  const data=await ownerActionRpc('gw_guide560',{p_job:null})
  if(!dlg.isConnected||!owner350()||owner!==profile||ownerIdleExpired())return dlg.remove()
  const rows=data.rows
  body.innerHTML=`<h3>${rows.length} fällige Einträge · ${day560(data.today)}</h3>
   <p>Interne Anfragen und Aufträge. Überfällige SOS-Fälle und Fristen ab drei Tagen Verzug erscheinen zuerst. Keine externe Benachrichtigung.</p>
   ${[2,1,0].map(level=>{
    const group=rows.filter(x=>x.level===level)
    return group.length?`<section><h3>${['Heute fällig','Überfällig','Sofort klären'][level]} · ${group.length}</h3>
     ${group.map(r=>`<div class="task540"><div><b>${esc(r.numbers.order_number||r.numbers.inquiry_number||'Vorgang')}</b><br>${esc(r.title)}</div>
     <div><small>${esc(r.source)} · ${day560(r.due)}</small>${esc(r.label)}</div>
     <div><button type="button" class="primary540" data-pick560="${rows.indexOf(r)}">Schritt öffnen</button></div></div>`).join('')}</section>`:''
   }).join('')}`
  body.onclick=e=>{
   const b=e.target.closest('[data-pick560]')
   if(!b||busy||!owner350()||owner!==profile)return
   const r=rows[Number(b.dataset.pick560)],key=keys560.includes(r.step)?r.step:'tasks'
   if(!ownerUuid(r.id))return
   if(opsCase===r.id&&gwProcessCurrent?.job_id===r.id){
    const x=gwProcessCurrent.steps.find(v=>v.key===key)
    if(x){dlg.close();gwWorkBack(x);return}
   }
   if(opsCase&&opsCase!==r.id&&!confirm('Andere Akte öffnen? Nicht gespeicherte Eingaben können verloren gehen.'))return
   dlg.close()
   run(async()=>{
    erpOpenApp(r.numbers.order_number?'orders':'cases')
    gwListRows[r.id]={id:r.id,title:r.title,numbers:r.numbers,pilot:false,disposition:'active'}
    await gwListOpen(r.id,'process')
    gwProcessSelectedJob=r.id;gwProcessSelectedPhase=phases560.findIndex(a=>a.includes(key))+1
    orderDocFocus='gw-work-step-'+key;return ''
   })
  }
 }catch{body.textContent='Prozessfristen nicht verfügbar. Sitzung prüfen und erneut öffnen.'}
}
document.addEventListener('click',ev=>{
 const b=ev.target.closest('[data-go560],[data-focus560],[data-filter560],[data-refresh560],[data-queue560]')
 if(!b||busy||!owner350())return
 if(b.hasAttribute('data-queue560'))return void queue560()
 const d=gwProcessCurrent,box=b.closest('.guide560')
 if(!box||!d||d.job_id!==opsCase||d.pilot)return
 if(b.hasAttribute('data-refresh560')){
  if(confirm('Die Akte neu laden und alle Schritte prüfen? Nicht gespeicherte Eingaben gehen verloren.'))run(async()=>'')
  return
 }
 const filter=b.dataset.filter560
 if(filter){
  const area=box.querySelector('[data-results560]')
  const close=b.getAttribute('aria-pressed')==='true'
  area.hidden=close
  for(const v of box.querySelectorAll('[data-filter560]'))v.setAttribute('aria-pressed',String(v===b&&!close))
  for(const row of area.querySelectorAll('article'))row.hidden=filter!=='all'&&!row.dataset.line560.split(' ').includes(filter)
  for(const section of area.querySelectorAll('section'))section.hidden=!section.querySelector('article:not([hidden])')
  area.querySelector('[data-empty560]').hidden=!!area.querySelector('article:not([hidden])')
  return
 }
 const x=d.steps.find(s=>s.key===(b.dataset.go560||b.dataset.focus560))
 if(x){
  const current=document.getElementById('gw-work-step-'+x.key)
  if(current)current.scrollIntoView({block:'start'})
  else gwWorkBack(x)
  if(b.dataset.focus560)requestAnimationFrame(()=>{
   const root=document.getElementById('gw-work-step-'+x.key)
   root?.querySelector('[data-f100],button[type=submit]')?.focus({preventScroll:true})
  })
 }
})

// Client guidance supplements the existing server checks. No implicit acknowledgements.
function validate560(f,d){
 const get=k=>f.elements.namedItem(k),val=k=>String(get(k)?.value||'').trim(),key=val('step'),act=val('work_action')
 const issue=(name,message)=>{
  const field=get(name)
  if(!field)return
  field.closest('details')?.setAttribute('open','')
  field.setAttribute('aria-invalid','true')
  field.setCustomValidity(message);field.reportValidity()
  field.setCustomValidity('')
  return true
 }
 const min=(k,n)=>val(k).length<n&&issue(k,'Bitte mindestens '+n+' Zeichen eingeben.')
 if(act==='note')return min('note',3)
 if(act==='request_edit')return min('w_title',3)||min('w_region',2)||min('w_description',3)
 if(['offer','contact'].includes(act)){
  if(!val('w_candidate'))return issue('w_candidate','Bitte einen Fachbetrieb auswählen.')
  if(act==='contact')return (!val('w_channel')&&issue('w_channel','Kontaktweg auswählen.'))||min('w_result',3)||
   (val('w_due')&&val('w_due')<val('w_date')&&issue('w_due','Frist liegt vor der Kontaktaufnahme.'))
  return min('w_reference',1)||min('w_description',3)||min('w_source_note',3)||
   (!val('w_basis')&&issue('w_basis','Preisbasis auswählen.'))||
   (val('w_valid_until')&&val('w_valid_until')<val('w_date')&&issue('w_valid_until','Angebot war bei Eingang bereits abgelaufen.'))||
   (val('w_end_on')&&val('w_start_on')>val('w_end_on')&&issue('w_end_on','Ende liegt vor dem Beginn.'))
 }
 if(act==='review'){
  for(const [k,,type] of d.workbench?.fields?.[key]||[]){
   const name='w_'+k
   if(['candidate','offer','choice'].includes(type)&&!val(name))return issue(name,'Bitte eine Auswahl treffen.')
   const n=k==='result'&&['decision','success','monitor'].includes(key)?15:key==='support'&&k==='reason'&&val('w_resolution')==='Nicht erforderlich'?10:3
   if(['text','area'].includes(type)&&min(name,n))return true
  }
 }
 return false
}
document.addEventListener('submit',ev=>{
 const f=ev.target,d=gwProcessCurrent
 if(f.dataset?.form!=='gw_work_write'||!owner350()||d?.pilot||!d||d.job_id!==opsCase||f.dataset.id!==opsCase)return
 if(validate560(f,d)){ev.preventDefault();ev.stopImmediatePropagation()}
},true)
function summary560(d){
 const m=steps560(d)
 if(!m.complete||d.pilot)return ''
 return m.count+' von 35 Prüfpunkten'
}
function trail560(d){
 const m=steps560(d)
 if(!m.finished||d.pilot)return []
 const docs=(d.documents||[]).filter(t=>t.state==='reviewed')
 return ['Prüfpunkte · 35 von 35',...m.rows.map(r=>[
  r.n+'. '+r.raw.title+(r.sub?' inkl. Finanzabschluss':''),
  r.raw.exempt?'begründete Ausnahme':r.raw.mode==='auto'?'Systemprüfung':'bestätigt',
  r.raw.recorded_at?gwProcessDate(r.raw.recorded_at):''
 ].filter(Boolean).join(' · ')),'Geprüfte Dokumente · '+docs.length,...docs.map(x=>[x.kind,x.document_id,'Version '+x.id].join(' · '))]
}

let route560=['/prozessfristen.html','/r560-online.html'].includes(location.pathname)
function landing560(){if(route560&&owner350()){route560=false;queueMicrotask(()=>queue560())}}
function phase560(steps){
 const extra=steps.find(x=>x.key==='settle')
 const combined=extra&&steps.some(s=>s.key==='commission')
 const done=steps.filter(x=>x.done&&!x.stale&&(!combined||x.key!=='settle'&&(x.key!=='commission'||extra.done&&!extra.stale))).length
 const total=steps.length-Number(!!combined)
 return {done,total,complete:total>0&&done===total}
}
