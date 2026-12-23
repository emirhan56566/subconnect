;/* R111–120. Reuse the role-specific app buttons and counter sources. */
function f120Bind(side,staff){
 const list=side.querySelector('.gw-side-list')
 let groups=[...list.querySelectorAll('details')]
 const links=[...list.querySelectorAll('details .g90-link')]
 const finder=list.querySelector('.g90-finder')
 const pins=list.querySelector('.g90-pins')
 const work=list.querySelector('[data-w110=work]').parentElement
 const byId=id=>links.find(row=>row.firstElementChild.dataset.id===id)
 const colors=['#3375d8','#13836f','#9157bc','#b46425','#366699','#05839b','#c05479','#537e40']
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
 function decorate(d,label,icon,color){
  d.open=false
  const summary=d.querySelector('summary')
  summary.title=label;summary.setAttribute('aria-label',label)
  summary.innerHTML='<i aria-hidden="true">'+icon+'</i><span class="gw-side-label">'+esc(label)+'</span>'
  d.style.setProperty('--dot',color)
  const panel=document.createElement('div')
  panel.className='f120-panel'
  panel.innerHTML='<div class="f120-head"><b>'+esc(label)+'</b><button type="button" aria-label="Zurück zum Menü">← Zurück</button></div><div class="f120-grid"></div>'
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
  return decorate(d,label,icon,'#15776a')
 }
 const search=shortcut('Apps suchen','⌕')
 finder.replaceWith(search.parentElement)
 const input=finder.querySelector('input')
 search.firstChild.after(finder)
 const results=search.lastElementChild
 input.oninput=()=>{
  const q=input.value.trim().toLocaleLowerCase('de')
  const rows=links.filter(row=>(row.closest('details').dataset.gwGroup+' '+(row.parentElement.querySelector('strong')?.textContent||'')+' '+row.firstElementChild.textContent).toLocaleLowerCase('de').includes(q))
  results.replaceChildren()
  if(rows.length)section(search,'',rows.map(row=>row.cloneNode(true)))
  else results.textContent='Keine passende App gefunden.'
  place()
 }
 input.onkeydown=e=>{if(e.key==='Enter'){e.preventDefault();results.querySelector('.gw-side-link')?.click()}}
 search.parentElement.addEventListener('toggle',()=>{if(search.parentElement.open){input.value='';input.oninput()}else results.replaceChildren()})
 const fav=shortcut('Schnellzugriff','☆')
 pins.replaceWith(fav.parentElement)
 if(staff&&byId(erpStaffPage))r90Last=[erpStaffPage,...r90Last.filter(id=>id!==erpStaffPage)].slice(0,5)
 const recent=r90Last.map(byId).filter(Boolean).map(row=>row.cloneNode(true))
 section(fav,'Favoriten',Array.from(pins.querySelectorAll('.g90-link')))
 section(fav,'Zuletzt geöffnet',recent)
 if(!fav.lastElementChild.children.length)fav.lastElementChild.textContent='Mit ☆ neben einer App legst du hier Favoriten ab.'
 const split={
  'Tagesgeschäft':['Aufträge','Kalender & Aufgaben','tasks notifications erp_calendar dates follow late erp_timeline'],
  'Finanzen':['Rechnungen & Kontrolle','Planung & Ausgaben','erp_lab_journal erp_expenses erp_finance_plan'],
  'Kunden & Betriebe':['Kontakte','Prüfung','research quality_review erp_duplicates registrations'],
  'Meine Arbeit':['Aufträge','Planung','due calendar dates late'],
  'Team & Rechte':['Mitarbeiter','Organisation','team erp_hr erp_time erp_organisations']
 }
 // Consolidate only the already authorised owner links. Keep the staff list separate.
 if(!staff){
  const sections=new Map(groups.map(d=>[d.dataset.gwGroup,[...d.querySelectorAll('.g90-link')]]))
  const layout=[
   ['Mein Arbeitsplatz',['Kommunikation','Hilfe & Wissen']],
   ['Tagesgeschäft',['Tagesgeschäft','Ausschreibung & Vergabe']],
   ['Verwaltung',['Kunden & Betriebe','Dokumente & Verträge','Team & Rechte']],
   ['Auswertung',['Finanzen','Marketing & Auswertung']],
   ['System',['KI & Automatisierung','Einstellungen','Weitere Apps']]
  ]
  const dashboard=list.querySelector('[data-id=erp_dashboard]')
  dashboard.title='Unternehmensübersicht'
  dashboard.querySelector('.gw-side-label').textContent='Dashboard'
  const personal=[list.querySelector('[data-id=erp_home]'),list.querySelector('[data-id=erp_search]')]
  for(const d of groups)d.remove()
  groups=layout.map(([title,names],i)=>{
   const d=document.createElement('details')
   d.className='gw-side-group'
   d.dataset.gwGroup=title
   d.innerHTML='<summary></summary>'
   d.sections=[]
   if(!i)d.sections.push(['Meine Übersicht',personal])
   if(i===layout.length-1)names.push(...[...sections.keys()].filter(k=>!names.includes(k)))
   for(const name of names){
    const items=sections.get(name)||[]
    sections.delete(name)
    if(!items.length)continue
    if(name==='Tagesgeschäft'){
     const [a,b,ids]=split[name]
     const calendar=items.filter(row=>ids.split(' ').includes(row.firstElementChild.dataset.id||row.firstElementChild.dataset.w110))
     d.sections.push([a,items.filter(r=>!calendar.includes(r))],[b,calendar])
    }else d.sections.push([name,items])
   }
   for(const [,items] of d.sections)d.append(...items)
   list.append(d)
   return d
  })
 }
 groups.forEach((d,i)=>{
  const name=d.dataset.gwGroup,rows=[...d.querySelectorAll('.g90-link')]
  const panel=decorate(d,name,'',colors[i%colors.length])
  const [a,b,ids]=split[name]||[]
  const second=ids?rows.filter(r=>ids.split(' ').includes(r.firstElementChild.dataset.id||r.firstElementChild.dataset.w110)):rows.slice(Math.ceil(rows.length/2))
  if(d.sections){
   for(const [heading,items] of d.sections)section(panel,heading,items)
   if(panel.querySelector('.active'))d.classList.add('f120-active')
  }else{
   section(panel,a,rows.filter(r=>!second.includes(r)))
   section(panel,b,second)
  }
  if(rows.some(r=>r.querySelector('.active')))d.classList.add('f120-active')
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
 side.f120={close,place,search:()=>search.parentElement.firstChild.click(),active:()=>current}
 list.onscroll=place
 list.addEventListener('click',e=>{
  if(e.target.closest('.gw-side-link,.w110-badge'))close()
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
