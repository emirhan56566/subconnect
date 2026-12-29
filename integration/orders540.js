// R531–R540. Data is kept inside the owner dialog. No local cache of orders or contact details.
const orderLink540=(job='')=>owner350()?`<button type="button" class="alt" data-order540="${esc(job)}" aria-haspopup="dialog">${job?'360°-Ansicht':'Auftragszentrale'}</button>`:''
function side540(){
 const b=document.createElement('button')
 b.type='button';b.className='gw-side-link';b.dataset.order540=''
 b.innerHTML=f141Icon('home')+'<span class="gw-side-label">Auftragszentrale</span>'
 return b
}
let route540=['/auftraege.html','/r540-online.html'].includes(location.pathname)
function landing540(){if(route540&&owner350()){route540=false;queueMicrotask(()=>orders540())}}
document.addEventListener('click',e=>{
 const b=e.target.closest('[data-order540]')
 if(!b||!owner350())return
 if(gwSidebarMobileOpen){gwSidebarMobileOpen=false;gwSidebarSync()}
 b.closest('details')?.removeAttribute('open')
 orders540(b.dataset.order540)
})
function orders540(initial=''){
 if(!owner350()||document.getElementById('orders540'))return
 const dlg=document.createElement('dialog'),user=profile
 dlg.id='orders540';dlg.setAttribute('aria-labelledby','orderTitle540')
 dlg.innerHTML=`<header><div><small>GEWERKORA · R600 · TESTBETRIEB</small><h2 id="orderTitle540">Auftragszentrale</h2></div>
 <div class="tools540"><button type="button" data-do="refresh">Aktualisieren</button><button type="button" data-do="exit">Schließen</button></div></header>
 <output role="status" aria-live="polite"></output><div class="body540"></div>`
 document.body.append(dlg);dlg.showModal()
 const $=s=>dlg.querySelector(s),body=$('.body540'),info=$('output')
 const active=()=>dlg.isConnected&&dlg.open&&owner350()&&profile===user&&!ownerIdleExpired()
 const rpc=(op,p={})=>ownerActionRpc('gw_orders540',{op,p})
 const e=x=>esc(String(x??'')),dash=x=>e(x||'–')
 const date=s=>s?s.slice(0,10).split('-').reverse().join('.'):'–'
 const time=s=>new Date(s).toLocaleString('de-DE',{timeZone:'Europe/Berlin',dateStyle:'short',timeStyle:'short'})
 const price=x=>x==null?'–':(Number(x)/100).toLocaleString('de-DE',{style:'currency',currency:'EUR'})
 const priority={urgent:'Dringend',high:'Hoch',normal:'Normal',low:'Niedrig'}
 const filter={'':'Alle Aufträge',open:'Offen',late:'Überfällig',due:'Heute fällig',week:'Bis in 7 Tagen',blocked:'Blockiert',armed:'Automatik aktiv',done:'Abgeschlossen',reopened:'Wiedereröffnet'}
 const button=(key,title,id='',primary=false)=>`<button type="button" data-do="${key}" data-key="${e(id)}" class="${primary?'primary540':''}">${e(title)}</button>`
 const options=(rows,value)=>rows.map(([k,t])=>`<option value="${e(k)}" ${value===k?'selected':''}>${e(t)}</option>`).join('')
 const select=(name,label,rows,value='')=>`<label>${label}<select name="${name}">${options(rows,value)}</select></label>`
 const pager=(prefix,n,total,size)=>`<div class="tools540">${n?button(prefix+'prev','← Zurück'):''}<span>Seite ${n+1} von ${Math.max(1,Math.ceil(total/size))}</span>${(n+1)*size<total?button(prefix+'next','Weiter →'):''}</div>`
 const chosen=()=>[...dlg.querySelectorAll('[data-pick]:checked')].map(x=>list.rows.find(r=>r.id===x.value)).filter(Boolean)
 let page=0,filters={},list=null,detail=null,logPage=0,locked=false,changes=false,dirty=false
 let timer
 function exit(){
  clearInterval(timer);dlg.remove();list=null;detail=null
 }
 dlg.onclose=exit
 const session=new MutationObserver(()=>{if(!dlg.isConnected){clearInterval(timer);session.disconnect()}})
 session.observe(document.body,{childList:true})
 function note(s,bad=false){info.textContent=s;info.classList.toggle('bad540',bad)}
 function due(s,today){
  if(!s)return 'Keine Frist'
  const days=Math.round((Date.parse(s)-Date.parse(today))/86400000)
  return `<span class="${days<0?'late540':days<=1?'soon540':''}">${days<0?(-days)+' T. überfällig':days===0?'Heute':days===1?'Morgen':date(s)}</span>`
 }
 function stage(x){return x.done?'Abgeschlossen':({cancelled:'Storniert',disputed:'Strittig',rejected:'Abgelehnt',expired:'Abgelaufen'})[x.status]||(x.blocked||x.flag==='blocked'?'Blockiert':x.flag==='reopened'?'Wiedereröffnet':x.stage==='done'?'Abschluss prüfen':opsStages[x.stage]||'Neu')}
 function table(){
  const {rows,views,sectors,total,late,today}=list
  body.innerHTML=`<div class="stats540">
   ${[['','Treffer',total],['late','Überfällig',late],['due','Heute fällig',list.due]].map(([k,t,n])=>`<button type="button" data-do="filter" data-key="${k}"><strong>${n}</strong>${t}</button>`).join('')}
   ${button('new','+ Neuer Auftrag','',true)}</div>
   <form data-form540="find" class="filters540">
   <label>Suche<input type="search" name="query" maxlength="100" placeholder="Nummer, Kunde, Ort, Kontakt, Projekt …" value="${e(filters.query)}"></label>
   ${select('filter','Status und Fristen',Object.entries(filter),filters.filter)}
   ${select('priority','Priorität',Object.entries({'':'Alle',...priority}),filters.priority)}
   ${select('sector','Bereich',[['','Alle'],...sectors.filter(Boolean).map(s=>[s,s])],filters.sector)}
   <button class="primary540">Suchen</button>${button('reset','Zurücksetzen')}</form>
   <div class="tools540 views540">${button('save','Ansicht speichern')}
   ${views.map((v,i)=>`<div>${button('load',v.name,i)}<button type="button" data-do="drop" data-key="${i}" aria-label="Ansicht ${e(v.name)} löschen">×</button></div>`).join('')}</div>
   <p class="meta540">Aktive interne Auftragsakten · früheste offene Aufgabe, Wiedervorlage oder Projektende · Berlin · Aktualisierung alle 60 Sekunden</p>
   <form data-form540="bulk" hidden><div class="tools540">
   <strong data-selection></strong>${select('priority','Neue Priorität',Object.entries({'':'Unverändert',...priority}))}
   <label>Wiedervorlage<input name="followup" type="date" min="${today}"></label>
   <label>Grund<input name="reason" minlength="3" maxlength="300" required></label>
   <button class="primary540">Änderung prüfen</button>${button('clear','Auswahl aufheben')}</div></form>
   <div class="rows540">
   <div class="row540 labels540"><input type="checkbox" aria-label="Bearbeitbare Seite auswählen" data-all><span>Auftrag und Kunde</span><span>Status</span><span>Priorität</span><span>Nächste Frist</span><span>Aktionen</span></div>
   ${rows.map(x=>`<article class="row540">
    <input type="checkbox" aria-label="${e(x.code)} auswählen" value="${e(x.id)}" data-pick ${x.done||['expired','rejected','disputed','cancelled'].includes(x.status)?'disabled':''}>
    <div><small>${e(x.code)} · ${dash(x.region)}</small><b>${e(x.title)}</b>${dash(x.customer)}</div>
    <div>${e(stage(x))}<small>${x.tasks} offen${x.armed?' · Automatik':''}</small></div>
    <div>${e(priority[x.priority]||x.priority)}</div><div>${x.done?'–':due(x.due,today)}${x.due&&!x.done?'<small>'+date(x.due)+'</small>':''}</div>
    ${button('case','360°-Ansicht',x.id,true)}</article>`).join('')||'<p>Keine passenden Aufträge. Suchbegriff oder Filter ändern.</p>'}
   </div>${pager('',page,total,30)}`
  dirty=false
 }
 function selection(){
  const n=chosen().length
  $('[data-form540=bulk]').hidden=!n
  $('[data-selection]').textContent=n+' ausgewählt'
  $('[data-all]').checked=n>0&&n===dlg.querySelectorAll('[data-pick]:enabled').length
  $('[data-all]').indeterminate=n>0&&!$('[data-all]').checked
 }
 const events={number:'Nummer vergeben',process:'Prozess',task:'Aufgabe angelegt',done:'Aufgabe erledigt',note:'Notiz erstellt',document:'Dokument',file:'Datei',link:'Voraussetzung gesetzt',unlink:'Voraussetzung gelöst',workflow:'Workflow',mail:'Post',team:'Team',support:'Support',audit:'Protokoll',bulk:'Sammeländerung',automatic:'Automatisch abgeschlossen',arm:'Automatik aktiviert',off:'Automatik deaktiviert',retry:'Erneut prüfen',case_work:'Bearbeitung',case_tasks:'Aufgabe',request_contacts:'Kontakt',process_schedules:'Zeitplan',case_list_disposition:'Ablage',jobs:'Auftrag'}
 function history(rows){
  const line=x=>{
   const [key,op]=x.event.split('.')
   return key==='bill'?(cash520[op]||f100Labels[op]||op):[events[key]||key,({UPDATE:'geändert',INSERT:'angelegt',DELETE:'entfernt',confirm:'bestätigt',reopen:'erneut geöffnet'})[op]||op].filter(Boolean).join(' · ')
  }
  return `<div class="timeline540">${rows.map(x=>`<div><time>${time(x.at)}</time><div><b>${e(line(x))}</b> ${e(x.note)}</div><small title="${e(x.actor)}">${x.actor?'Konto '+e(x.actor.slice(0,8)):'Ohne Kontozuordnung'}</small></div>`).join('')||'Keine Einträge'}</div>${pager('hist',logPage,rows[0]?.total||0,40)}`
 }
 function drawCase(){
  const d=detail,s=d.process,ledger=s.ledger170,b=ledger?.bill
  const completed=s.finished170||s.closed
  const open=d.tasks.filter(t=>!t.done)
  const links=d.links.filter(x=>x.active)
  const taskName=id=>d.tasks.find(t=>t.id===id)?.title||'Aufgabe'
  const taskOptions=open.map(t=>[t.id,t.title])
  const action=(id,label)=>button('goto',label,id)
  const summary=(name,value)=>`<div><small>${name}</small><b>${dash(value)}</b></div>`
  const basis=s.reason170||(completed?'Abschluss bestätigt':open.length?open.length+' offene Aufgaben':ledger?.ready?'Bereit zum Abschluss':s.next?.title||'Prozess prüfen')
  body.innerHTML=`<div class="tools540">${button('back','← Aufträge')}${action('overview','Akte öffnen')}${action('process','Prozessleitfaden')}${button('copy','Als Entwurf duplizieren')}</div>
  <div class="title540"><div><small>${e(d.numbers.order_number)} · ${e(d.numbers.inquiry_number)}</small><h2>${e(d.title)}</h2>${dash(d.sector)} · ${dash(d.region)}</div>
   <div><b>${pct170(s)} % · ${completed?'Abgeschlossen':'Prozessfortschritt'}</b><progress max="100" value="${pct170(s)}"></progress></div></div>
  <div class="panels540">
   <section><h3>Kunde und Auftrag</h3><b>${dash(d.customer)}</b><p>${dash(d.email)}<br>${dash(d.phone)}</p><details><summary>Beschreibung und Budget</summary><p>${dash(d.description)}</p>Budget · ${price(d.budget)}</details>
    <div class="tools540">${button('crm','Kundenakte im CRM')}${action('customer','Kunde')}${action('scope','Leistungen')}${action('budget','Termine')}</div></section>
   <section><h3>Termine und Bearbeitung</h3>
    ${summary('Wiedervorlage',date(d.followup))}${summary('Ausführung',date(s.schedule?.start_on)+' bis '+date(s.schedule?.end_on))}
    ${summary('Nächste Aktion',d.next||s.next?.title)}<div class="tools540">${action('tasks','Aufgaben bearbeiten')}</div></section>
   <section><h3>Unterlagen und Kontakte</h3><div class="tools540">
   ${action('partners',d.candidates+' Fachbetriebe')}${action('offers','Angebote')}${action('contracts','Verträge')}
   ${action('documents',(s.documents?.length||0)+' Dokumente')}${action('communication',d.messages+' Posteinträge')}${action('support','Support')}</div></section>
   <section><h3>Testabschluss</h3>${summary('Testbeleg',b?.num)}${summary('Stand',basis)}
    <p>${d.armed?'Automatik aktiv. Sie prüft bei Änderungen durch den Inhaber.':'Automatik aus.'} Keine echte Zahlung oder Zustellung.</p>
    <div class="tools540">${action('finance','Finanzübersicht')}
    ${!completed&&!s.invoice?button('arm',d.armed?'Jetzt erneut prüfen':'Automatik aktivieren'):''}
    ${d.armed?button('off','Automatik stoppen'):''}${s.finished170&&b?button('reopen','Wiedereröffnen'):''}</div></section>
  </div>
  <section><h3>Aufgaben und Abhängigkeiten</h3>
  ${d.tasks.map(t=>{
   const before=links.filter(l=>l.task_id===t.id).map(l=>d.tasks.find(x=>x.id===l.prerequisite_id)).filter(x=>x&&!x.done)
   return `<div class="task540"><b>${e(t.title)}</b><span>${t.done?'Erledigt':due(t.due,d.today)}</span><span>${before.length?'Wartet auf '+e(before.map(t=>t.title).join(', ')):t.done?'':'Keine offenen Vorgänger'}</span></div>`
  }).join('')||'Keine Aufgaben.'}
  ${links.map(x=>`<p>${e(taskName(x.prerequisite_id))} → ${e(taskName(x.task_id))} ${completed?'':button('unlink','Verknüpfung lösen',d.links.indexOf(x))}</p>`).join('')}
  ${open.length>1&&!completed?`<form data-form540="link" class="tools540">
   ${select('before','Zuerst erledigen',taskOptions)}${select('after','Danach freigeben',taskOptions,open[1].id)}
   <label>Begründung<input name="reason" minlength="3" maxlength="500" required></label><button>Verknüpfen</button></form>`:''}</section>
  <section><h3>Änderungsverlauf · Berlin</h3><div data-trail>${history(d.history)}</div></section>`
 }


 async function refresh(id='',quiet=false){
  if(id){
   const data=await rpc('case',{id})
   if(!active())return exit()
   if(data?.id!==id||data.process?.job_id!==id||data.process?.pilot||!data.numbers?.order_number)throw Error('case')
   if(data.process.ledger170)f100Project(data.process,data.process.ledger170)
   detail=data;logPage=0;drawCase()
  }else{
   const data=await rpc('list',{...filters,page})
   if(!active())return exit()
   if(!Array.isArray(data?.rows)||!Array.isArray(data.views))throw Error('data')
   if(quiet&&(dirty||chosen().length||dlg.querySelector('input:focus,select:focus')))return
   if(page&&!data.rows.length){page=0;return refresh()}
   if(quiet&&JSON.stringify(data)===JSON.stringify(list))return
   detail=null;list=data;table()
  }
  if(!quiet)body.scrollTop=0
 }
 async function request(fn,quiet=false){
  if(!active())return exit()
  if(locked)return
  locked=true;dlg.setAttribute('aria-busy','true')
  if(!quiet)note('Wird geprüft …')
  try{
   if(!quiet&&ownerSessionReady)await ownerSessionCheck()
   if(!active())return exit()
   const status=await fn()
   if(active()&&!quiet)note(status||'Aktuell · '+time(Date.now())+' Uhr')
  }catch(err){
   if(!dlg.isConnected)return
   if([401,403].includes(err.httpStatus)||!token){
    exit()
    if(!token||profile===user){
     ownerClearSession();profile=null;token='';view='login';opsCase='';opsTab='overview'
     await render()
     gwShowIssue(Error('sessionExpired'))
    }
    return
   }
   if(!active())return exit()
   note(quiet?'Aktualisierung fehlgeschlagen. Die angezeigten Daten können veraltet sein.':chosen().length?'Änderung nicht bestätigt. Bitte aktualisieren und die Auswahl erneut prüfen.':'Nicht bestätigt. Bitte aktualisieren und Voraussetzungen für die Aktion prüfen.',true)
  }finally{locked=false;dlg.removeAttribute('aria-busy')}
 }
 async function edge(task,before,add,reason){
  if(task===before||!reason||reason.trim().length<3)return 'Zwei verschiedene Aufgaben und einen Grund mit mindestens drei Zeichen wählen.'
  const link=detail.links.find(x=>x.task_id===task&&x.prerequisite_id===before)
  if(Boolean(link?.active)===add)return 'Diese Verbindung ist bereits so gespeichert.'
  const r=await ownerActionRpc('gw_erp_task_dependency_write',{p_job:detail.id,p_task:task,p_prerequisite:before,p_expected:link?.revision||'0',p_active:add,p_reason:reason.trim()})
  if(r?.recorded!==true||r.external_action!==false)throw Error('dependency')
  await refresh(detail.id);changes=true
  return add?'Voraussetzung gespeichert.':'Verknüpfung gelöst.'
 }
 function jump(dest){
  const x=detail
  exit()
  run(async()=>{
   erpOpenApp('orders');gwManualKind=''
   if(dest==='new'){gwManualKind='order';gwManualId=crypto.randomUUID();gwDuplicateDraft=null;return ''}
   const row={id:x.id,numbers:x.numbers,title:x.title,disposition:'active',pilot:false}
   gwListRows[x.id]=row
   if(dest==='copy')await gwListDuplicate(x.id)
   else await gwListOpen(x.id,dest)
   return ''
  })
 }
 function current(){return Object.fromEntries(new FormData($('[data-form540=find]')))}
 dlg.addEventListener('input',()=>{dirty=true})
 dlg.onchange=ev=>{
  if(ev.target.hasAttribute('data-all')){
   for(const c of dlg.querySelectorAll('[data-pick]:enabled'))c.checked=ev.target.checked
   selection()
  }else if(ev.target.hasAttribute('data-pick'))selection()
 }
 dlg.onsubmit=ev=>{
  ev.preventDefault();ev.stopPropagation()
  const f=ev.target,v=Object.fromEntries(new FormData(f))
  request(async()=>{
   if(f.dataset.form540==='find'){filters=v;page=0;return refresh()}
   if(f.dataset.form540==='link')return edge(v.after,v.before,true,v.reason)
   if(f.dataset.form540==='bulk'){
    const rows=chosen()
    if(!rows.length||(!v.followup&&!v.priority)||v.reason.trim().length<3)return 'Priorität oder Wiedervorlage und einen Grund auswählen.'
    const lines=[rows.map(x=>x.code).join(', '),v.priority?'Priorität · '+priority[v.priority]:'',v.followup?'Wiedervorlage · '+date(v.followup):'',v.reason].filter(Boolean)
    if(!confirm(rows.length+' Testaufträge gemeinsam ändern?\n'+lines.join('\n')))return 'Keine Änderung.'
    const result=await rpc('bulk',{...v,items:rows.map(({id,stamp})=>({id,stamp}))})
    if(result.saved!==rows.length)throw Error('conflict')
    changes=true;await refresh()
    return result.saved===1?'1 Testauftrag aktualisiert.':result.saved+' Testaufträge aktualisiert.'
   }
  })
 }
 function close(){
  exit()
  if(changes&&owner350()&&!busy)run(async()=>'')
 }
 dlg.oncancel=ev=>{ev.preventDefault();if(!locked)close()}
 dlg.onclick=ev=>{
  const b=ev.target.closest('[data-do]')
  if(!b)return
  const {do:act,key}=b.dataset
  if(act==='exit')return close()
  if(act==='crm'&&!locked){const id=detail.id;exit();crm550(id);return}
  if(locked)return
  request(async()=>{
   if(act==='case')return refresh(key)
   if(act==='refresh')return refresh(detail?.id)
   if(act==='back')return refresh()
   if(act==='new'||act==='copy'||act==='goto')return jump(act==='goto'?key:act)
   if(act==='clear'){table();return 'Auswahl aufgehoben.'}
   if(act==='reset'||act==='load'||act==='filter'){
    filters=act==='reset'?{}:act==='load'?{...list.views[Number(key)].config}:{...filters,filter:key}
    page=0;return refresh()
   }
   if(act==='save'){
    const name=prompt('Ansicht benennen. Suchbegriff und Filter werden im Inhaberkonto gespeichert. Keine persönlichen Angaben verwenden.')?.trim()
    if(!name||name.length>60)return 'Bitte 1 bis 60 Zeichen verwenden.'
    if(list.views.some(x=>x.name===name)&&!confirm('Ansicht überschreiben?'))return 'Unverändert.'
    filters=current();page=0;await rpc('save',{...filters,name});await refresh();return 'Ansicht gespeichert.'
   }
   if(act==='drop'){
    const name=list.views[Number(key)].name
    if(!confirm('Ansicht „'+name+'“ entfernen? Aufträge bleiben erhalten.'))return 'Unverändert.'
    await rpc('drop',{name});return refresh()
   }
   if(act==='next'||act==='prev'){page=Math.max(0,page+(act==='next'?1:-1));return refresh()}
   if(act==='histprev'||act==='histnext'){
    const n=Math.max(0,logPage+(act==='histnext'?1:-1))
    const rows=await rpc('history',{id:detail.id,page:n})
    if(!active())return
    logPage=n;$('[data-trail]').innerHTML=history(rows);$('[data-trail]').scrollIntoView();return
   }
   if(act==='unlink'){
    const l=detail.links[Number(key)],reason=prompt('Warum wird die Voraussetzung entfernt?')
    if(reason)return edge(l.task_id,l.prerequisite_id,false,reason)
    return 'Unverändert.'
   }
   if(act==='reopen'){
    const reason=prompt('Testauftrag wiedereröffnen? Rechnung und Zahlung bleiben erhalten. Grund mit 4 bis 500 Zeichen angeben.')?.trim()
    if(!reason||reason.length<4||reason.length>500)return 'Kein gültiger Grund. Auftrag bleibt geschlossen.'
    const b=detail.process.ledger170.bill
    await f100RPC(detail.id,'reopen170',b.id,b.rev,{confirm:'yes',reason})
    changes=true;await refresh(detail.id);return 'Testauftrag wiedereröffnet. Die Automatik bleibt aus.'
   }
   if(act==='arm'||act==='off'){
    if(act==='arm'&&!confirm('Einmaligen automatischen Testabschluss aktivieren? Bei erfüllten Voraussetzungen schließt dieser Auftrag sofort ab.'))return 'Unverändert.'
    const result=await rpc(act,{id:detail.id,confirm:'yes'})
    changes=true;await refresh(detail.id)
    return ({done:'Testauftrag abgeschlossen.',waiting:'Automatik aktiv. Voraussetzungen sind noch offen.',off:'Automatik aus.',blocked:'Abschluss gesperrt.'})[result.state]
   }
  })
 }
 timer=setInterval(()=>{
  if(!active())return exit()
  if(!detail&&!document.hidden&&list&&!dirty&&!locked&&!chosen().length&&!dlg.querySelector('input:focus,select:focus'))request(()=>refresh('',true),true)
 },60000)
 request(()=>refresh(initial))
}

