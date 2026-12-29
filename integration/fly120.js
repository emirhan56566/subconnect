;/* R141. Inline artwork works without a font, CDN or third-party requests. */
const f141Marks={
 automation:['#007c75','M4 3h6v6H4zM14 15h6v6h-6zM10 6h7v6m-3-3 3 3 3-3M14 18H7v-6m-3 3 3-3 3 3'],
 home:['#087567','M3 11 12 3l9 8v10h-6v-7H9v7H3z'],
 search:['#3761b2','M17 10a7 7 0 1 1-14 0 7 7 0 1 1 14 0M15 15l6 6'],
 star:['#a86709','M12 2l3 6 7 1-5 5 1 7-6-3-6 3 1-7-5-5 7-1z'],
 clock:['#526799','M3 4v6h6M3 10a9 9 0 1 1 2 8M12 7v5l4 2'],
 bell:['#bc5143','M10 20q2 3 4 0M5 10a7 7 0 0 1 14 0v4l2 3H3l2-3zM12 2v1'],
 desk:['#3366d1','M4 4h16q1 0 1 1v11H3V5q0-1 1-1zM12 16v4m-5 0h10M8 10l3 3 5-6'],
 kit:['#078263','M8 7V4h8v3M4 7h16q2 0 2 2v10H2V9q0-2 2-2zM2 12h20M7 11v3m10-3v3'],
 sales:['#8048bc','M12 8a4 4 0 1 1-8 0 4 4 0 1 1 8 0M2 20v-1a6 5 0 0 1 12 0v1M14 13l7-7m-5 0h5v5'],
 partner:['#bb5921','M2 7l4-3 5 2m-9 1v7l3 2m17-9-4-3-6 1-5 5q2 3 5 0l1-1 7 7 2-2V7M5 16l5 5 3-1 2 1 5-5M9 15l4 5m0-6 4 4'],
 tender:['#98700a','M6 3h9l5 5v12H4V3zM14 3v6h6M8 13h8m-8 4h5'],
 wallet:['#067a59','M3 8l13-5 1 5M3 8h17v12H3zM21 12h-6v4h6z'],
 folder:['#b2750d','M2 19V5h7l3 3h8v3M2 19l3-8h17l-3 8z'],
 megaphone:['#b64277','M3 9h6l11-6v16L9 14H3zM9 9v5m-4 0 2 7h4l-2-7'],
 team:['#2669ac','M15 7a3 3 0 1 1-6 0 3 3 0 1 1 6 0M6 20v-2a6 5 0 0 1 12 0v2zM4 6a3 3 0 0 1 0 6m16-6a3 3 0 0 0 0 6M2 19v-3l2-1m18 4v-3l-2-1'],
 chart:['#078092','M3 3v18h18M7 17v-3m5 3v-6m5 6V9M6 10l5-5 3 2 6-5'],
 assist:['#7550bd','M10 3l2.5 7L19 12l-6.5 2L10 21l-2.5-7L1 12l6.5-2zM19 2v6m-3-3h6'],
 book:['#3775a8','M12 6Q7 3 2 5v14q5-2 10 1 5-3 10-1V5q-5-2-10 1v14'],
 support:['#098580','M3 14v-3a9 9 0 0 1 18 0v6q0 4-6 4h-3M3 12h4v6H3zm14 0h4v6h-4z'],
 settings:['#596686','M10 3h4l1 3 3-1 3 4-2 3 2 3-3 4-3-1-1 3h-4l-1-3-3 1-3-4 2-3-2-3 3-4 3 1zM15 12a3 3 0 1 1-6 0 3 3 0 1 1 6 0'],
 user:['#3c62a2','M16 7a4 4 0 1 1-8 0 4 4 0 1 1 8 0M4 21v-2a8 6 0 0 1 16 0v2z'],
 collapse:['#486676','M3 4h18v16H3zM9 4v16m8-11-3 3 3 3']
}
function f141Icon(key){
 const [color,path]=f141Marks[key]
 return '<span class="mark141" data-mark141="'+key+'" style="--tone:'+color+'" aria-hidden="true"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.85" stroke-linecap="round" stroke-linejoin="round"><path d="'+path+'"/></svg></span>'
}
;/* R111–120. Reuse the role-specific app buttons and counter sources. */
let openOps390=location.pathname==='/pruefzentrale.html'
function f120Bind(side,staff){
 const list=side.querySelector('.gw-side-list')
 let groups=[...list.querySelectorAll('details')]
 const links=[...list.querySelectorAll('details .g90-link')]
 const finder=list.querySelector('.g90-finder')
 const pins=list.querySelector('.g90-pins')
 const work=list.querySelector('[data-w110=work]').parentElement
 const byId=id=>links.find(row=>row.firstElementChild.dataset.id===id)

 let current,locked,timer
 function close(restore=false){
  clearTimeout(timer)
  const prev=current
  current=null;locked=false
  if(prev){prev.open=false;if(restore)prev.firstElementChild.focus()}
 }
 function place(){
  if(!current)return
  const panel=current.lastElementChild
  if(!panel)return
  panel.style.left=Math.round(side.getBoundingClientRect().right)+'px'
  panel.style.top=Math.max(8,Math.min(current.getBoundingClientRect().top,innerHeight-panel.offsetHeight-8))+'px'
 }
 function open(d,hold){
  if(!d.isConnected)return
  if(current!==d)close()
  clearTimeout(timer)
  current=d;locked=hold;d.open=true
  place()
 }
 function section(panel,title,rows){
  if(!rows.length)return
  const box=document.createElement('div')
  if(title){const h=document.createElement('strong');h.textContent=title;box.append(h)}
  box.append(...rows);panel.querySelector('.f120-grid').append(box)
 }
 function decorate(d,label,icon){
  d.open=false
  const summary=d.querySelector('summary')
  summary.title=label;summary.setAttribute('aria-label',label)
  summary.innerHTML=f141Icon(icon)+'<span class="gw-side-label">'+esc(label)+'</span>'

  const panel=document.createElement('div')
  panel.className='f120-panel'
  panel.innerHTML='<div class="f120-head"><b>'+esc(label)+'</b><button type="button" aria-label="Zurück zum Menü">← Zurück</button></div><div class="f120-grid"></div>'
  panel.querySelector('b').insertAdjacentHTML('afterbegin',f141Icon(icon))
  d.append(panel)
  panel.querySelector('button').onclick=()=>close(true)
  summary.onclick=e=>{
   e.preventDefault()
   if(current===d&&locked)return close(true)
   open(d,true)
   if(panel.querySelector('input'))panel.querySelector('input').focus()
   else if(innerWidth<=760||e.detail===0)panel.querySelector('button').focus({preventScroll:true})
  }
  d.onpointerenter=e=>{
   if(e.pointerType!=='mouse'||innerWidth<=760||locked)return
   clearTimeout(timer)
   if(current!==d)timer=setTimeout(()=>open(d,false),190)
  }
  d.onpointerleave=e=>{
   if(e.pointerType!=='mouse'||locked)return
   clearTimeout(timer)
   if(current&&!current.contains(document.activeElement))timer=setTimeout(()=>close(),290)
  }
  return panel
 }
 function shortcut(label,icon){
  const d=document.createElement('details')
  d.className='gw-side-group f120-short'
  d.innerHTML='<summary></summary>'
  return decorate(d,label,icon)
 }
 function workflowShortcut(){
  const b=document.createElement('button')
  b.type='button';b.className='gw-side-link';b.dataset.open350=''
  b.title='Workflow-Zentrale';b.setAttribute('aria-label','Workflows');b.setAttribute('aria-haspopup','dialog')
  b.innerHTML=f141Icon('automation')+'<span class="gw-side-label">Workflows</span>'
  return b
 }
 const areas390=staff?{inbox:'Meine Zentrale'}:{team:'Team & Organisation',flows:'Automatisierung',partners:'Partnernetzwerk',files:'Dokumente & Verträge',finance:'Finanzwesen',inbox:'Meine Zentrale'}
 function pageButton390(key,label){
  const b=document.createElement('button')
  b.type='button';b.className='gw-side-link';b.dataset.center390=key
  b.setAttribute('aria-haspopup','dialog');b.textContent=label||pages390[key]
  return b
 }
 const search=shortcut('Apps suchen','search')
 finder.replaceWith(search.parentElement)
 const input=finder.querySelector('input')
 search.firstChild.after(finder)
 const results=search.lastElementChild
 input.oninput=()=>{
  const q=input.value.trim().toLocaleLowerCase('de')
  const rows=links.filter(row=>((row.closest('details')?.dataset.gwGroup||'')+' '+(row.parentElement.querySelector('strong')?.textContent||'')+' '+row.firstElementChild.textContent).toLocaleLowerCase('de').includes(q))
  results.replaceChildren()
  if(!staff&&(!q||workflowMatch350(q)))section(search,'',[workflowShortcut()])
  if(q)section(search,'',Object.keys(areas390).filter(k=>(pages390[k]+' '+areas390[k]+' '+(k==='team'?'Prüfzentrale Vertretung Übergabe':k==='files'?'Scan OCR PDF Archiv':k==='partners'?'Dubletten Kapazitäten':'')).toLocaleLowerCase('de').includes(q)).map(k=>pageButton390(k)))
  if(owner350()&&(!q||'kundenzentrale kunden crm verlauf wiedervorlage dubletten'.includes(q)))section(search,'CRM',[side550()])
  if(owner350()&&(!q||'auftragszentrale 360 fristen massenbearbeitung'.includes(q)))section(search,'Aufträge',[side540()])
  if(owner350()&&(!q||'gewerkora live leitstand prozesslandschaft deutschlandkarte'.includes(q)))section(search,'Live',[side520()])
  if(!staff&&(!q||'vertriebszentrale postfach anzeigen werbeerfolg angebote'.includes(q)))section(search,'Vertrieb',[side480('home')])
  if(!staff&&(!q||'belegarchiv speicher stornobelege rechnungsarchiv sicherung'.includes(q)))section(search,'Archiv',[side430()])
  if(rows.length)section(search,'',rows.map(row=>row.cloneNode(true)))
  else if(!results.children.length)results.textContent='Keine passende App gefunden.'
  place()
 }
 input.onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();results.querySelector('.gw-side-link')?.click()}}
 search.parentElement.addEventListener('toggle',()=>{if(search.parentElement.open){input.value='';input.oninput()}else results.replaceChildren()})
 const fav=shortcut('Favoriten','star')
 pins.replaceWith(fav.parentElement)
 section(fav,'',Array.from(pins.querySelectorAll('.g90-link')))
 if(!fav.lastElementChild.children.length)fav.lastElementChild.textContent='Mit ☆ neben einer App legst du hier Favoriten ab.'
 const history=shortcut('Zuletzt geöffnet','clock')
 fav.parentElement.after(history.parentElement)
 history.parentElement.addEventListener('toggle',()=>{
  if(!history.parentElement.open)return
  history.lastElementChild.replaceChildren()
  const recent=(staff?[erpStaffPage,...r90Last.filter(id=>id!==erpStaffPage)]:r90Last).map(byId).filter(Boolean).map(row=>row.cloneNode(true))
  section(history,'Apps',recent)
  if(!staff)section(history,'Auftragsakten',r90Recent.map(x=>{
   const b=document.createElement('button')
   b.type='button';b.dataset.action='ops_case';b.dataset.id=x.id;b.className='gw-side-link'
   b.textContent=x.name;return b
  }))
  if(!history.lastElementChild.children.length)history.lastElementChild.textContent='Noch keine Apps geöffnet.'
  place()
 })
 const footer=side.querySelector('.gw-side-bottom')
 const controls=[...footer.children]
 footer.replaceChildren()
 const layout=staff?[
  ['Meine Zentrale','desk','Aufgaben','all due calendar dates late','Austausch','chat dm time'],
  ['Auftragssteuerung','kit','Akten','r26_jobs review staffbill done'],
  ['Team & Organisation','team','Team','r26_team hr'],
  ['Wissenszentrum','book','Lernen','r26_help r26_learn']
 ]:[
  ['Meine Zentrale','desk','Planung','tasks erp_calendar dates follow late erp_time','Kommunikation','erp_dm dm erp_mail erp_chat erp_journal'],
  ['Auftragssteuerung','kit','Auftragseingang','erp_sos cases orders erp_pipeline','Abwicklung','r26_jobs erp_hub27 erp_timeline erp_locations erp_81'],
  ['Kunden & Vertrieb','sales','Kunden','customers erp_directory','Datenqualität','erp_duplicates'],
  ['Partnernetzwerk','partner','Fachbetriebe','companies research registrations','Prüfungen','quality_review rge'],
  ['Ausschreibung & Vergabe','tender','Ausschreibungen','erp_tenders55','Angebote','bids'],
  ['Finanzwesen','wallet','Rechnungen','finance_review approval_review finance erp_control','Buchhaltung','erp_lab_journal erp_expenses erp_finance_plan'],
  ['Dokumente & Verträge','folder','Ablage','erp_documents contracts_review','Vorlagen','erp_templates erp_receipt_settings'],
  ['Marketing & Wachstum','megaphone','Kampagnen und Anzeigen','erp_marketing'],
  ['Team & Organisation','team','Mitarbeitende','r26_people r26_team team files','Organisation','erp_hr erp_organisations'],
  ['Analyse & Controlling','chart','Berichte','erp_reports erp_cp','Steuerung','erp_business overview'],
  ['Automatisierung','automation','Bisherige Abläufe','erp_automation erp_workflows'],
  ['Gewerkora Assist','assist','Assistenz','erp_assistant erp_ai_test'],
  ['Wissenszentrum','book','Nachschlagen','r26_help erp_knowledge'],
  ['Hilfe & Support','support','Unterstützung','erp_support erp_incidents'],
  ['Systemverwaltung','settings','Konfiguration','erp_studio erp_capacity erp_memberships erp_sources','Sicherheit und Betrieb','privacy_review readiness erp_dev']
 ]
 const label=(el,key,title)=>{
  el.querySelector('.gw-app-icon')?.remove()
  el.insertAdjacentHTML('afterbegin',f141Icon(key))
  el.querySelector('.gw-side-label').textContent=title
  el.title=title;el.setAttribute('aria-label',title)
 }
 const items=new Map(links.map(row=>[row.firstElementChild.dataset.id||row.firstElementChild.dataset.w110,row]))
 function take(ids){
  return ids.split(' ').map(id=>{const el=items.get(id);items.delete(id);return el}).filter(Boolean)
 }
 if(!staff){
  layout.splice(2,0,['Stammdaten','folder'])
  const dashboard=list.querySelector('[data-id=erp_dashboard]')
  label(dashboard,'home','Unternehmenscockpit')
  if(owner350()){
   dashboard.after(workflowShortcut())
   landing350()
   landing430()
   landing480()
   landing520()
   landing540()
   landing550()
   landing560()
   landing580()
   landing600()
   if(openOps390){openOps390=false;queueMicrotask(()=>{if(owner350())launch390()})}
  }
  const [alerts]=take('notifications')
  if(alerts){label(alerts.firstElementChild,'bell','Mitteilungen');history.parentElement.after(alerts)}
  items.set('apps',list.querySelector('[data-id=erp_home]'))
  items.set('global',list.querySelector('[data-id=erp_search]'))
  layout[0].push('Arbeitsbereich','apps global')
 }else label(list.querySelector('[data-id=home]'),'home','Meine Apps')
 layout.push(['Mein Konto','user','Konto',staff?'r26_profile':'security_review'])
 for(const d of groups)d.remove()
 const dock=new Set(['Gewerkora Assist','Wissenszentrum','Hilfe & Support','Systemverwaltung','Mein Konto'])
 groups=layout.map(([title,icon,...parts])=>{
  const d=document.createElement('details')
  d.className='gw-side-group'
  d.dataset.gwGroup=title
  d.innerHTML='<summary></summary>'
  d.sections=[];d.icon141=icon
  for(let i=0;i<parts.length;i+=2)d.sections.push([parts[i],take(parts[i+1])])
  if(title==='Mein Konto'){
   if(items.size)d.sections.push(['Weitere Apps',[...items.values()]])
   d.sections.push(['Darstellung & Sitzung',controls])
  }
  for(const [,rows] of d.sections)d.append(...rows)
  ;(dock.has(title)?footer:list).append(d)
  return d
 })
 groups.forEach((d,i)=>{
  const name=d.dataset.gwGroup,rows=[...d.querySelectorAll('.g90-link')]
  const panel=decorate(d,name,d.icon141)
  for(const [key,area] of Object.entries(areas390))if(area===name)section(panel,'Prüfzentrale',[pageButton390(key)])
  if(!staff&&['Dokumente & Verträge','Finanzwesen'].includes(name))section(panel,'Originale & Sicherung',[side430()])
  if(!staff&&name==='Automatisierung'){
   const entry=(id,label)=>{
    const b=document.createElement('button')
    b.type='button';b.className='gw-side-link';b.dataset.launch350=id;b.textContent=label
    b.onclick=()=>{close();if(gwSidebarMobileOpen){gwSidebarMobileOpen=false;gwSidebarSync()}start350(id)}
    return b
   }
   section(panel,'Workflow-Zentrale',[entry('home','Übersicht'),entry('rules','Aktive Workflows'),entry('edit','Workflow erstellen'),entry('templates','Vorlagen')])
   section(panel,'Überwachung',[entry('inbox','Freigaben & Hinweise'),entry('schedule','Zeitplan & Pausen'),entry('errors','Fehler'),entry('log','Protokoll')])
  }
  for(const [heading,items] of d.sections)section(panel,heading,items)
  if(!staff&&name==='Finanzwesen'){
   const hub=document.createElement('button')
   hub.className='gw-side-link';hub.type='button';hub.textContent='Finanzübersicht · R280'
   hub.onclick=()=>{close();if(gwSidebarMobileOpen){gwSidebarMobileOpen=false;gwSidebarSync()}start280()}
   section(panel,'Steuerung',[hub])
  }
  if(owner350()&&name==='Meine Zentrale')section(panel,'Leitstand',[side520()])
  const page480=({'Meine Zentrale':'mail','Marketing & Wachstum':'market','Ausschreibung & Vergabe':'lots'})[name]
  if(page480&&(!staff||page480==='mail'))section(panel,'Vertriebszentrale',[side480(page480,staff)])
  const view220=({'Meine Zentrale':'mail','Finanzwesen':'finance','Ausschreibung & Vergabe':'tender'})[name]
  if(!staff&&view220){
   const b=document.createElement('button')
   b.className='gw-side-link';b.type='button';b.textContent=D220[view220]
   b.onclick=()=>{close();if(gwSidebarMobileOpen){gwSidebarMobileOpen=false;gwSidebarSync()}start220(view220)}
   section(panel,'Testbetrieb', [b])
  }
  if(!staff&&name==='Stammdaten'){
   const entry=(kind,label,group=0)=>{
    const b=document.createElement('button')
    b.className='gw-side-link';b.type='button';b.textContent=label
    b.onclick=()=>{close();if(gwSidebarMobileOpen){gwSidebarMobileOpen=false;gwSidebarSync()}launch190(kind,null,group)}
    return b
   }
   section(panel,'Nur Inhaber',company190.map(([name],i)=>entry('company',i?name:'🏢 Mein Unternehmen',i)))
   section(panel,'Verzeichnis',[entry('buyer','👥 Kunden'),entry('supplier','🛠 Fachbetriebe')])
  }
  if(panel.querySelector('.active'))d.classList.add('f120-active')
  if(owner350()&&name==='Kunden & Vertrieb')section(panel,'Kundenverwaltung',[side550()])
  if(owner350()&&name==='Auftragssteuerung')section(panel,'Auftragsverwaltung',[side540()])
  if(!staff&&name==='Auftragssteuerung'){
   const box=document.createElement('div')
   box.className='quick141'
   box.innerHTML=opButton('+ Anfrage','gw_manual_open','inquiry',true)+opButton('+ Auftrag','gw_manual_open','order',true)
   panel.append(box)
  }
  if(rows.some(r=>r.querySelector('[data-w110=dates]'))){
   const add=document.createElement('button')
   add.type='button';add.className='f120-add';add.textContent='+ Termin anlegen'
   add.onclick=()=>{
    close();if(gwSidebarMobileOpen){gwSidebarMobileOpen=false;gwSidebarSync()}
    w110Show('dates')
    const form=document.querySelector('#work110 [data-create110]')
    if(form){form.open=true;form.querySelector('input').focus()}
   }
   panel.append(add)
  }
 })
 if(!staff)list.querySelector("[data-id=erp_search]").title="Globale Suche · Strg + K"
 side.querySelector(".gw-side-head button").title="Menü umschalten · Strg + B"
 work.classList.add('f120-work')
 if(staff)queueMicrotask(notify390)
 if(staff)r90Last=[erpStaffPage,...r90Last.filter(k=>k!==erpStaffPage)].slice(0,5)
 side.f120={close,place,search:()=>search.parentElement.firstChild.click(),active:()=>current}
 const reduce=document.createElement('button')
 reduce.type='button';reduce.className='gw-side-link reduce141';reduce.dataset.action='gw_sidebar_toggle'
 reduce.title=gwSidebarCollapsed&&!gwSidebarMobileOpen?'Navigation erweitern':'Navigation reduzieren'
 reduce.setAttribute('aria-label',reduce.title)
 reduce.innerHTML=f141Icon('collapse')+'<span class="gw-side-label">'+reduce.title+'</span>'
 footer.append(reduce)
 list.onscroll=footer.onscroll=place
 for(const area of [list,footer])area.addEventListener('click',e=>{
  if(e.target.closest('.gw-side-link,.w110-badge,.quick141 button'))close()
 },true)
 w110Paint()
}
function f120Side(){return document.getElementById('gw-sidebar')}
window.addEventListener('resize',()=>f120Side()?.f120?.place())
for(const event of ['pointerdown','focusin'])document.addEventListener(event,e=>{
 const api=f120Side()?.f120
 if(api&&!api.active()?.contains(e.target)&&!e.target.closest('#gw-sidebar summary'))api.close()
},true)
function f120Toggle(){
 if(innerWidth<=760)gwSidebarMobileOpen=!gwSidebarMobileOpen
 else gwSidebarCollapsed=!gwSidebarCollapsed
 gwSidebarSync()
}
window.addEventListener('click',e=>{
 if(e.target.closest('#gw-sidebar [data-action=gw_sidebar_toggle]')){
  e.preventDefault();e.stopPropagation();f120Toggle()
 }
},true)
window.addEventListener('keydown',e=>{
 const side=f120Side()
 if(!side?.f120||document.querySelector('dialog[open]'))return
 if(e.key==='Escape'&&side.f120.active()){
  e.stopPropagation();e.preventDefault();side.f120.close(true);return
 }
 if(!(e.ctrlKey||e.metaKey)||e.altKey||busy)return
 const k=e.key.toLowerCase()
 if(k==='b'&&!e.target.closest('input,textarea,[contenteditable=true]')){
  e.preventDefault();f120Toggle()
 }
 if(k==='k'&&!profile.owner){
  e.preventDefault()
  if(innerWidth<=760&&!gwSidebarMobileOpen){gwSidebarMobileOpen=true;gwSidebarSync()}
  side.f120.search()
 }
},true)
