;/* R84–R90. Use the existing actions, session and authorisation checks. */
const r90Groups=[
 ['Tagesgeschäft','erp_dashboard erp_81 cases orders erp_sos tasks notifications erp_calendar erp_timeline erp_locations'],
 ['Kunden & Betriebe','customers companies erp_directory research quality_review erp_duplicates rge'],
 ['Ausschreibung & Vergabe','erp_tenders55 erp_pipeline erp_hub27'],
 ['Finanzen','finance_review approval_review finance erp_control erp_lab_journal erp_expenses erp_finance_plan'],
 ['Dokumente & Verträge','erp_documents erp_templates contracts_review erp_receipt_settings'],
 ['Kommunikation','erp_dm erp_chat erp_journal erp_support'],
 ['Marketing & Auswertung','erp_marketing erp_reports erp_cp erp_business'],
 ['Team & Rechte','r26_people r26_team r26_jobs team erp_hr erp_time erp_organisations'],
 ['KI & Automatisierung','erp_assistant erp_automation erp_workflows erp_ai_test'],
 ['Hilfe & Wissen','r26_help erp_knowledge'],
 ['Einstellungen','erp_studio erp_capacity erp_memberships erp_sources erp_incidents security_review privacy_review readiness erp_dev erp_search']
]
let r90User=null,r90Pins=new Set(),r90Last=[],r90Drafts=new Map(),r90Recent=[],r90Widgets=new Set(),r90Mode=false,r90Remember=new Map()
function r90Session(on){
 document.body.classList.toggle('g90-dark',on&&erpDark)
 if(on&&r90User===profile)return
 if(on&&!r90User){r90User=profile;gwSidebarKey='';return}
 r90User=on?profile:null;r90Pins.clear();r90Last=[];r90Drafts.clear();r90Recent=[];r90Widgets.clear();r90Remember.clear()
 gwSidebarKey='';gwSidebarMobileOpen=false;gwSidebarClosedGroups.clear()
 document.querySelectorAll('[data-g90-overlay]').forEach(x=>x.remove())
 document.body.classList.remove('g90-dense');r90Mode=false
}
function r90All(staff=false){
 const apps=staff?gwStaffApps:erpApps
 const used=new Set()
 const rows=(staff?[['Meine Arbeit','all due calendar review done r26_jobs'],['Team & Konto','r26_team r26_profile time chat hr dm'],['Hilfe & Einarbeitung','r26_help r26_learn']]:r90Groups).map(([name,ids])=>[name,ids.split(' ').map(id=>apps.find(a=>a[0]===id)).filter(a=>a&&!used.has(a[0])&&used.add(a[0]))])
 return [...rows,['Weitere Apps',apps.filter(a=>a[0]!=='home'&&!used.has(a[0]))]].filter(x=>x[1].length)
}
const r90Btn=(name,action,attrs='')=>'<button type="button" class="g90-btn" data-r90="'+action+'" '+attrs+'>'+esc(name)+'</button>'
const r90Fold=(name,inside,open=false)=>'<details class="g90-fold" '+(open?'open':'')+'><summary>'+esc(name)+'</summary>'+inside+'</details>'
function r90Side(staff,row,active){
 const act=staff?'erp_staff_app':'erp_app'
 const apps=staff?gwStaffApps:erpApps
 const link=a=>'<div class="g90-link">'+row(a,act)+r90Btn(r90Pins.has(a[0])?'★':'☆','pin','data-pin="'+esc(a[0])+'" aria-pressed="'+r90Pins.has(a[0])+'" aria-label="Favorit '+esc(a[1])+'"')+'</div>'
 const groups=r90All(staff).map(([n,items])=>[n,items.filter(a=>staff||!['erp_dashboard','erp_search','erp_home'].includes(a[0]))]).filter(x=>x[1].length).map(([name,items])=>'<details class="gw-side-group" data-gw-group="'+esc(name)+'" '+(items.some(x=>x[0]===active)||r90Remember.get(name)?'open':'')+'><summary><span class="gw-side-label">'+esc(name)+'</span></summary>'+items.map(link).join('')+'</details>').join('')
 const picks=[...r90Pins].map(id=>apps.find(x=>x[0]===id)).filter(Boolean)
 return '<div class="g90-finder"><input type="search" placeholder="App finden …" aria-label="Apps filtern"></div>'+row(staff?['home','Meine Apps','▦']:['erp_home','Meine Apps','▦'],act)+
 (!staff?row(erpApps.find(a=>a[0]==='erp_dashboard'))+row(erpApps.find(a=>a[0]==='erp_search')):'')+
 '<div class="g90-pins">'+(picks.length?'<small>Favoriten</small>'+picks.map(link).join(''):'')+'</div>'+groups
}
function r90BindSide(side){
 const field=side.querySelector('.g90-finder input')
 for(const d of side.querySelectorAll('[data-gw-group]'))d.addEventListener('toggle',()=>{if(d.isConnected&&!field.value)r90Remember.set(d.dataset.gwGroup,d.open)})
 field.oninput=()=>{
  const q=field.value.trim().toLowerCase()
  for(const d of side.querySelectorAll('[data-gw-group]')){
   if(!d.hasAttribute('data-before')&&q)d.dataset.before=String(d.open)
   for(const a of d.querySelectorAll('.g90-link'))a.hidden=!a.textContent.toLowerCase().includes(q)&&!d.dataset.gwGroup.toLowerCase().includes(q)
   d.hidden=!d.querySelector('.g90-link:not([hidden])')
   d.open=q?!d.hidden:d.dataset.before==='true'
   if(!q)delete d.dataset.before
  }
 }
 side.querySelector('.gw-side-bottom').insertAdjacentHTML('afterbegin','<div class="g90-modes">'+r90Btn(r90Mode?'Geführt anzeigen':'Kompakt anzeigen','mode')+(profile?.staff_role?opButton(erpDark?'Hell':'Dunkel','erp_dark','',true):'')+'</div>')
}
function r90Home(query){
 const tile=a=>erpAppTile(...a.slice(0,3))
 const strip=(name,items)=>items.length?'<section class="g90-strip"><h2>'+esc(name)+'</h2><div class="erp-app-grid">'+items.map(tile).join('')+'</div></section>':''
 const pick=ids=>ids.map(id=>erpApps.find(a=>a[0]===id)).filter(Boolean)
 const match=erpApps.filter(a=>a[1].toLowerCase().includes(query))
 return '<div class="g90-heading"><div><small>GEWERKORA &nbsp; / &nbsp; R100</small><h1>Meine Apps</h1></div>'+opButton('Dashboard öffnen','erp_app','erp_dashboard')+'</div>'+
 '<form data-form="erp_app_search" class="g90-appsearch"><input aria-label="Apps suchen" type="search" name="query" value="'+esc(query)+'" placeholder="Welche App suchst du?" maxlength="100"><button>Suchen</button></form>'+
 (query?(strip('Suchergebnisse',match)||'<p>Keine passende App.</p>')+r90Btn('Alle Apps','reset'):
 strip(r90Pins.size?'Favoriten':'Schnellzugriff',pick(r90Pins.size?[...r90Pins]:['cases','orders','customers','companies','erp_documents','approval_review','erp_81']))+
 strip('Zuletzt geöffnet',pick(r90Last))+
 (r90Recent.length?'<div class="g90-recent"><strong>Letzte Akten</strong>'+r90Recent.map(x=>opButton(x.name,'ops_case',x.id,true)).join('')+'</div>':'')+
 '<p class="g90-hint">Markiere Apps in der Seitenleiste mit ☆. Deine Auswahl bleibt für diese Sitzung erhalten.</p><div class="g90-catalog">'+r90All().map(([n,items])=>r90Fold(n+' · '+items.length,'<div class="erp-app-grid">'+items.map(tile).join('')+'</div>')).join('')+'</div>')
}
function r90Pop(name,body,keys=''){
 return '<details class="g90-pop" data-r90-keys="'+esc(keys)+'"><summary>'+esc(name)+'</summary><div class="g90-popbody">'+body+'</div></details>'
}
function r90Nav(count){
 const tab=(id,name)=>'<button type="button" data-erp-case-tab="'+esc(id)+'" aria-pressed="'+(erpCaseTab===id)+'">'+gwCaseIcon(id)+esc(name)+'</button>'
 const group=(title,keys,extra='')=>r90Pop(title,keys.map(k=>tab(k,(k==='finance'?'Finanzübersicht':erpCaseSections.find(x=>x[0]===k)?.[1])+(k==='documents'&&Number.isInteger(count)?' ('+count+')':''))).join('')+extra,keys.join(' '))
 return '<nav class="g90-tabs" aria-label="Bereiche der Auftragsakte">'+tab('overview','Übersicht')+group('Kunde',['customer'],r90Btn('Gesprächsleitfaden','call'))+group('Projekt',['scope','budget'])+group('Vermittlung',['partners','offers'])+group('Abwicklung',['contracts','documents'])+group('Finanzen',['finance'],r90Btn('Vergütung & Planung','fee')+r90Btn('Rechnung & Zahlung','invoice'))+group('Weitere',['communication','tasks','history','support','operations81','all'])+tab('process','Prozessleitfaden')+'</nav><div class="g90-location"></div>'
}
function r90Active(){
 const nav=document.querySelector('.g90-tabs')
 if(!nav)return
 nav.querySelectorAll('details').forEach(d=>{d.classList.toggle('g90-picked',d.dataset.r90Keys.split(' ').includes(erpCaseTab));d.open=false})
 const target=erpCaseSections.find(x=>x[0]===erpCaseTab)
 nav.nextElementSibling.textContent='Aktiver Bereich · '+(target?.[1]||'Übersicht')
}
function r90Summary(j,w,d,proc){
 const x=proc?.next
 if(proc?.ledger100?.finished)return '<p>Testlauf abgeschlossen · Echtauftrag unverändert</p>'
 return '<div class="g90-next"><div><small>'+(proc?.closed?'Abgeschlossen':x?'Nächster Schritt · Phase '+esc(x.phase_no):'Bearbeitungsstand')+'</small><strong>'+esc(x?.title|| (proc?.closed?'Auftrag abgeschlossen':'Prozessstand prüfen'))+'</strong><span class="g90-hint">'+esc(x?.guide||'')+'</span></div>'+(x?'<button type="button" data-gw-phase="'+Number(x.phase_no)+'">Schritt öffnen →</button>':'')+'</div>'+r90Fold('Bearbeitungsstand & alle Phasen',gwProcessWork(j,w,d)+gwProcessQuick(proc))
}
function r90Staff(rows,open,due){
 const list=due.length?due:open
 return '<section class="g90-heading"><div><small>MEIN ARBEITSBEREICH</small><h1>'+esc(teamRole[profile.staff_role]||'Team')+'</h1></div>'+opButton('Fällige Aufgaben · '+due.length,'erp_staff_app','due')+'</section>'+ (list.length?r90Fold('Als Nächstes',list.slice(0,4).map(x=>'<p>'+esc(x.title||x.brief||x.task_title||'Zugewiesene Aufgabe')+' · '+esc(x.due_on?gwCaseDate(x.due_on):'Ohne Frist')+'</p>').join(''),true):'')
}
async function r90Dashboard(cases,summary,d,rows,countsGrid){
 const [db,finance,pilot]=await Promise.all([rpc29('gw_cockpit',{p_op:'load',p_data:{}}).catch(()=>null),erpCommissionPanel(true).catch(()=>''),erpPilotIntakePanel().catch(()=>'')])
 const day=berlinDate(),money=n=>n==null?'–':cockpitMoney(String(n)),counts=cases?.traffic_counts||{}
 const ledger=await f100RPC(null,'list').catch(()=>null)
 const jobs=db?.hub?.cases,bills=ledger?.rows.filter(t=>!t.peer&&['approved','sent'].includes(t.state)).map(t=>({gross:t.gross-t.credit,paid:t.paid,issued:t.doc.date}))||db?.hub?.bills
 const metricsDb=ledger&&db?{...db,hub:{...db.hub,bills},cash:ledger.cash}:db
 let periods=[],ads=[],dates=[]
 try{
  if(db){
   const year=+day.slice(0,4),month=+day.slice(5,7)
   periods=Array.from({length:6},(_,i)=>gwMetrics(metricsDb,new Date(Date.UTC(year,month-6+i,1)).toISOString().slice(0,10),'Monat',false))
   ads=gwCampaigns(db)
   dates=gwDeadlines(db,day)
  }
 }catch{}
 const current=periods.at(-1),max=Math.max(1,...periods.map(x=>+x.invoiced))
 const metric=(label,value,id,hint)=>'<button type="button" class="g90-stat" data-action="erp_app" data-id="'+id+'">'+gwIcon(id,'▥')+'<span>'+esc(label)+'</span><b>'+esc(value??'–')+'</b><small>'+esc(hint)+'</small></button>'
 const line=(name,value,id='erp_cp')=>'<button type="button" class="g90-row" data-action="erp_app" data-id="'+id+'"><span>'+esc(name)+'</span><b>'+esc(value)+'</b></button>'
 const total=jobs?.length,orders=jobs?.filter(x=>x.ord).length
 const chart=periods.length?'<div class="g90-bars">'+periods.map(x=>'<button type="button" data-action="erp_app" data-id="finance" title="'+esc(money(x.invoiced))+'"><small>'+esc(money(x.invoiced))+'</small><i style="height:'+Math.max(1,Math.round(96*x.invoiced/max))+'px"></i>'+esc(new Date(x.from+'T12:00Z').toLocaleString('de-DE',{month:'short'}))+'</button>').join('')+'</div>':'Monatsdaten nicht verfügbar.'
 const label=day.slice(5,7)+' / '+day.slice(0,4)
 const modules=[
 ['Verlauf der Testrechnungen',chart+' <small>Bruttowerte · sechs Monate bis '+label+'</small>'],
 ['Heute im Blick',line('Dringend oder fällig',counts.red??'–','cases')+line('Offene Aufgaben',summary?.tasks??'–','tasks')+line('Wiedervorlagen',summary?.due??'–','erp_calendar')+line('Meldungen','Öffnen','notifications')],
 ['Vorgänge mit Handlungsbedarf',rows||(cases?'Keine offenen Einträge auf der ersten Seite.':'Liste nicht verfügbar.')],
 ['Fristen & Termine',dates.slice(0,6).map(x=>'<div class="g90-row"><span>'+esc(x.title)+' · '+esc(x.detail)+'</span>'+opButton(gwCaseDate(x.date),x.job?'ops_case':'erp_app',x.job||'erp_calendar',true)+'</div>').join('')||opButton('Kalender ansehen','erp_app','erp_calendar')],
 ['Vermittlung',line('Aufträge / erfasste Vorgänge',total?orders+' / '+total+' · '+Math.round(orders*100/total)+' %':'–','orders')+line('Fachbetriebe',d?.people?.company_accounts??'–','companies')+line('Kundenprofile',d?.people?.customer_profiles??'–','customers')+line('Phasen in Kanban','Öffnen','erp_pipeline')],
 ['Team · Phasenzuweisungen',(db?.members||[]).slice().sort((a,b)=>b.assigned-a.assigned).slice(0,6).map(x=>line(x.name,x.assigned??'–','r26_team')).join('')||opButton('Team öffnen','erp_app','r26_team')],
 ['Marketing · Kosten / Testzahlungen',ads.slice(0,6).map(x=>line(x.name||x.source||'Anzeige',money(x.cost)+' / '+money(x.paid),'erp_marketing')).join('')||opButton('Marketing öffnen','erp_app','erp_marketing')],
 ['Finanzen & Freigaben',line('Zur Prüfung',ledger?.rows.filter(t=>t.state==='review').length??'–','approval_review')+line('Korrektur nötig',ledger?.rows.filter(t=>t.state==='rejected').length??'–','approval_review')+line('Testzahlungen im Monat',money(current?.paid),'approval_review')+line('Offene Testrechnungen',bills?.filter(x=>+x.gross>+x.paid).length??'–','approval_review')+line('Ausgaben im Monat',money(current?.expenses),'erp_expenses')]
 ]
 return '<div class="g90-heading"><div><small>GESCHÄFTSFÜHRUNG · '+gwCaseDate(day)+'</small><h1>Unternehmensübersicht</h1></div>'+r90Pop('Ansicht anpassen',modules.map(([n],i)=>'<label><input type="checkbox" data-module90="'+i+'" '+(r90Widgets.has(i)?'':'checked')+'> '+esc(n)+'</label>').join(''))+'</div><p class="g90-hint">Testbetrieb · Finanzwerte sind Simulationen. Fehlende Daten erscheinen als Strich.</p><div class="g90-stats">'+metric('Anfragen',current?.requests,'cases','Dieser Monat')+metric('Aufträge',orders,'orders','Mit Auftragsnummer')+metric('Testrechnungen',money(current?.invoiced),'approval_review','Brutto im Monat')+metric('Heute fällig',summary?.due,'tasks','Wiedervorlagen')+'</div><div class="g90-panels">'+modules.map(([name,body],i)=>'<section data-panel90="'+i+'" '+(r90Widgets.has(i)?'hidden':'')+'><h2>'+esc(name)+'</h2>'+body+'</section>').join('')+'</div>'+r90Fold('Alle Kennzahlen',countsGrid)+r90Fold('Provisionen & Sicherheit',finance+opButton('Zugangssicherheit','ops_tab','security_review',true))+r90Fold('Anfrageeingang',pilot)
}
function r90Folders(select){
 if(!select||!select.value&&!select.options.length||select.closest('#gw-order-doc-archive')?.querySelector('.g90-files'))return
 const groups=new Map()
 for(const o of select.options){
  if(!o.value)continue
  const label=o.text
  const name=[[/rechnung|gutschrift|mahnung/i,'Rechnungen'],[/abnahme|abschluss|nachweis|leistungserbring/i,'Abnahmen & Nachweise'],[/vertrag|vereinbarung|widerruf|bestätigung/i,'Vertragsunterlagen'],[/angebot/i,'Angebote'],[/leistungsverzeichnis|\.x8[1-9]/i,'Leistungsverzeichnisse'],[/\.jpe?g|\.png|bauplan/i,'Fotos & Baupläne'],[/e-mail|\.eml/i,'E-Mail-Anhänge'],[/kund|kontakt/i,'Kundenunterlagen']].find(x=>x[0].test(label))?.[1]||o.parentElement.label||'Sonstige'
  if(!groups.has(name))groups.set(name,[])
  groups.get(name).push(o)
 }
 if(!groups.size)return
 select.closest('#gw-order-doc-archive').insertAdjacentHTML('beforeend','<div class="g90-files"><input type="search" aria-label="Dokument suchen" placeholder="Dokument suchen …">'+[...groups].map(([name,list])=>r90Fold(name+' · '+list.length,list.map(o=>r90Btn(o.text,'file','data-value="'+esc(o.value)+'"')).join(''))).join('')+'<small hidden>Keine Treffer</small></div>')
}
function r90Finish(root){
 if(!gwWorkspace())return
 if(!root.querySelector('[data-g90-bar]'))root.insertAdjacentHTML('afterbegin','<div data-g90-bar>'+r90Btn('☰ Apps','menu')+'<span>Gewerkora · R100</span>'+(profile.owner?opButton('Suche','erp_global_search','',true):'')+'</div>')
 const staff=!!profile.staff_role
 if(!staff&&!opsCase&&erpApps.some(x=>x[0]===opsTab))r90Last=[opsTab,...r90Last.filter(k=>k!==opsTab)].slice(0,5)
 if(!staff&&opsCase&&root.querySelector('.gw-case-window')){
  const name=root.querySelector('.gw-order-crumb strong')?.textContent||'Akte'
  r90Recent=[{name,id:opsCase},...r90Recent.filter(x=>x.id!==opsCase)].slice(0,4)
  r90Active()
  const call=root.querySelector('[data-r90=call]')
  if(call)call.hidden=!root.querySelector('.gw-order-title .gw-call-open')
  r90Folders(root.querySelector('#gw-doc-menu'))
  for(const a of root.querySelectorAll('[data-erp-case-section="finance"] article,[data-erp-case-section="documents"] article')){
   const h=a.querySelector(':scope > h3')
   if(!h||a.parentElement.closest('details')||a.querySelector('[role=alert],iframe')||a.closest('#gw-invoice-generate,#gw-order-doc-preview,#gw-proof-direct,#gw-payment-work,[data-gw-choice]')||a.querySelector('[data-gw-choice],#gw-doc-menu'))continue
   const wrap=document.createElement('details'),sum=document.createElement('summary')
   wrap.className='g90-fold';sum.textContent=h.textContent;wrap.append(sum);a.before(wrap);wrap.append(a)
  }
 }
 for(const card of root.querySelectorAll('.gw-list-card')){
  const btn=card.querySelector('[data-action=gw_list_open]')
  if(btn&& !card.querySelector('[data-r90=peek]'))card.querySelector('.gw-list-actions')?.prepend(Object.assign(document.createElement('span'),{innerHTML:r90Btn('Kurzansicht','peek','data-job="'+esc(btn.dataset.id.split('|')[0])+'"')}))
 }
 r90Enhance(root)
 for(const [key,f] of gwFormMap(root)){
  if(r90Drafts.has(opsCase+'|'+key)&&!f.querySelector('[data-r90=restore]'))f.insertAdjacentHTML('afterbegin',r90Btn('Entwurf aus Sitzung übernehmen','restore'))
 }
}
function r90OpenPanel(x){
 if(!x)return
 const dialog=document.createElement('dialog');dialog.dataset.g90Overlay='';dialog.className='g90-drawer'
 dialog.innerHTML='<div class="g90-heading"><b>Kurzübersicht</b>'+r90Btn('Schließen ×','close')+'</div><h2>'+esc(x.title)+'</h2><p>'+esc(x.customer_name||'Kein Kundenname')+' · '+esc(x.region)+'</p><p>'+esc(gwListStatus(x))+'</p><strong>'+esc(x.process?.next?.title||'Prozess prüfen')+'</strong><p>'+esc(x.process?.next?.guide||'')+'</p>'+opButton('Akte öffnen','ops_case',x.id)
 dialog.onclose=()=>dialog.remove()
 document.body.append(dialog);dialog.showModal()
}
function r90FindSelect(select){
 const dlg=document.createElement('dialog')
 dlg.dataset.g90Overlay='';dlg.className='g90-drawer'
 dlg.innerHTML='<div class="g90-heading"><strong>Auswahl durchsuchen</strong>'+r90Btn('Schließen ×','close')+'</div><input type="search" aria-label="Auswahl durchsuchen" placeholder="Stichwort eingeben …"><div class="g90-options"></div>'
 const input=dlg.querySelector('input'),options=dlg.querySelector('.g90-options')
 const render=()=>{
  const results=[...select.options].filter(o=>!o.disabled&&!o.hidden&&!o.parentElement.disabled&&o.text.toLowerCase().includes(input.value.toLowerCase().trim()))
  options.innerHTML=results.map(o=>'<button type="button" class="g90-row" data-choose="'+o.index+'">'+esc(o.text)+(o.selected?' ✓':'')+'</button>').join('')||'Keine Treffer'
 }
 input.oninput=render;render()
 options.onclick=e=>{
  const b=e.target.closest('button')
  if(!b||!select.isConnected||select.disabled)return
  select.selectedIndex=+b.dataset.choose;dlg.close()
  select.dispatchEvent(new Event('input',{bubbles:true}));select.dispatchEvent(new Event('change',{bubbles:true}))
 }
 dlg.onclose=()=>dlg.remove();document.body.append(dlg);dlg.showModal();input.focus()
}
function r90Tone(s){
 if(!s.matches('select:is([name*=status],[name*=stage],[name*=state],[data-stage])'))return
 const text=s.selectedOptions[0]?.text||''
 s.classList.add('g90-status')
 s.style.setProperty('--g-tone',/abgelehnt|gesperrt|überfällig|storniert/i.test(text)?'#cc4737':/bezahlt|erledigt|freigegeben|abgeschlossen/i.test(text)?'#14875d':/offen|wartet|prüf/i.test(text)?'#ce870f':'#397ab5')
}
function r90Reveal(el){
 for(let p=el;p;p=p.parentElement)if(p.tagName==='DETAILS')p.open=true
}
function r90Enhance(root){
 for(const s of root.querySelectorAll('select:not([multiple])')){
  r90Tone(s)
  if(s.options.length<8||s.closest('dialog,[data-gw-choice]')||s.id==='gw-doc-menu'||s.id==='gw-proof-menu'||s.disabled||s.nextElementSibling?.dataset.r90==='find')continue
  s.insertAdjacentHTML('afterend',r90Btn('⌕ Auswahl durchsuchen','find'))
 }
 const filters=root.querySelector('.gw-list-filters')
 if(filters&&!root.querySelector('[data-g90-filter]')){
  const unique=k=>[...new Set(Object.values(gwListRows).map(k).filter(Boolean))].sort().map(v=>'<option>'+esc(v)+'</option>').join('')
  const people=unique(r90Person)
  filters.insertAdjacentHTML('afterend',r90Fold('Weitere Filter · aktuelle Seite','<div data-g90-filter><label>Ort<select><option value="">Alle Orte</option>'+unique(x=>x.region)+'</select></label><label>Erstellt ab<input type="date"></label><label>Bis<input type="date"></label><label>Bearbeitung<select><option value="">Alle</option>'+people+'</select></label>'+r90Btn('Zurücksetzen','clear')+'<output aria-live="polite"></output></div>'))
 }
}
function r90Person(x){return x.assignee_name||x.process?.next?.task?.assignee||'Keine Angabe'}
function r90Filter(f){
 const [region,start,end,person]=[...f.querySelectorAll('input,select')].map(x=>x.value)
 let n=0
 for(const el of document.querySelectorAll('.gw-list-results .gw-list-card,.gw-list-results tbody tr')){
  const id=el.querySelector('[data-action=gw_list_open]')?.dataset.id.split('|')[0],x=gwListRows[id]
  if(!x)continue
  const day=x.created_at?.slice(0,10)
  el.hidden=!!((region&&x.region!==region)||(person&&r90Person(x)!==person)||(start&&(!day||day<start))||(end&&(!day||day>end)))
  if(!el.hidden)n++
 }
 f.querySelector('output').textContent=n+' sichtbar'
}
function r90DraftKey(f){
 if(!f?.matches('form[data-form]')||!opsCase||!f.closest('#app')||!profile?.owner)return
 const k=[...gwFormMap(document.querySelector('#app'))].find(x=>x[1]===f)?.[0]
 if(k)return opsCase+'|'+k
}
function r90Position(el){
 if(!el.open)return
 const panel=el.querySelector(':scope > .g90-popbody,:scope > .gw-list-menu-panel')
 if(!panel)return
 const rect=el.firstElementChild.getBoundingClientRect()
 const w=Math.min(320,innerWidth-24),top=rect.bottom+6
 const below=innerHeight-top-12,up=rect.top-16
 const down=below>=Math.min(panel.scrollHeight,290)||below>=up
 Object.assign(panel.style,{width:w+'px',left:Math.max(12,Math.min(innerWidth-w-12,rect.left))+'px',top:down?top+'px':'auto',bottom:down?'auto':innerHeight-rect.top+6+'px',maxHeight:Math.max(90,Math.min(down?below:up,480))+'px'})
}
function r90Close(except){
 document.querySelectorAll('.g90-pop[open],.gw-list-menu[open]').forEach(x=>{if(x!==except)x.open=false})
}
document.addEventListener('toggle',e=>{
 const el=e.target
 if(el.matches?.('.g90-pop,.gw-list-menu')&&el.open&&gwWorkspace()){r90Close(el);r90Position(el)}
},true)
window.addEventListener('resize',()=>r90Close())
document.addEventListener('scroll',e=>{if(e.target.closest?.('.g90-popbody,.gw-list-menu-panel'))return
 for(const menu of document.querySelectorAll('.g90-pop[open],.gw-list-menu[open]')){
  const rect=menu.firstElementChild.getBoundingClientRect()
  if(rect.bottom<0||rect.top>innerHeight)menu.open=false
  else r90Position(menu)
 }},true)
document.addEventListener('keydown',e=>{
 if(!gwWorkspace())return
 if(e.key==='Escape'){r90Close();if(gwSidebarMobileOpen){gwSidebarMobileOpen=false;gwSidebarSync()}}
 if((e.metaKey||e.ctrlKey)&&e.key.toLowerCase()==='k'&&profile.owner&&!busy&&!document.querySelector('dialog[open]')){e.preventDefault();document.querySelector('[data-action=erp_global_search],#gw-sidebar [data-id=erp_search]')?.click()}
})
document.addEventListener('click',e=>{
 if(!gwWorkspace())return
 const t=e.target,menu=t.closest('.g90-pop,.gw-list-menu')
 r90Close(menu)
 if(gwSidebarMobileOpen&&(!t.closest('#gw-sidebar')||t.closest('[data-action=erp_staff_app]'))){
  gwSidebarMobileOpen=false;gwSidebarSync()
  if(!t.closest('#gw-sidebar')){e.stopPropagation();e.preventDefault();return}
 }
 const btn=t.closest('[data-r90]')
 if(!btn){
  if(t.closest('[data-action=ops_case]'))t.closest('.g90-drawer')?.close()
  if(menu&&t.closest('button'))menu.open=false
  return
 }
 e.preventDefault();e.stopPropagation()
 const a=btn.dataset.r90
 if(menu)menu.open=false
 if(a==='close')return btn.closest('dialog').close()
 if(a==='menu'){gwSidebarMobileOpen=!gwSidebarMobileOpen;gwSidebarSync()}
 if(a==='mode'){r90Mode=!r90Mode;document.body.classList.toggle('g90-dense',r90Mode);gwSidebarKey='';gwSidebarSync()}
 if(a==='pin'){
  const id=btn.dataset.pin
  if(r90Pins.has(id))r90Pins.delete(id);else r90Pins.add(id)
  gwSidebarKey='';gwSidebarSync()
  if(!profile.staff_role&&opsTab==='erp_home'&&!opsCase)run(async()=>'')
 }
 if(a==='reset')run(async()=>{erpAppQuery='';return ''})
 if(a==='find')r90FindSelect(btn.previousElementSibling)
 if(a==='peek')r90OpenPanel(gwListRows[btn.dataset.job])
 if(a==='clear'){const f=btn.closest('[data-g90-filter]');f.querySelectorAll('input,select').forEach(x=>x.value='');r90Filter(f)}
 if(a==='file'){
  const s=document.getElementById('gw-doc-menu');s.value=btn.dataset.value;s.dispatchEvent(new Event('change',{bubbles:true}))
 }
 if(a==='call')document.querySelector('.gw-order-title .gw-call-open')?.click()
 if(a==='fee'||a==='invoice'){
  erpSwitchCaseTab(a==='fee'?'contracts':'finance')
  const target=document.getElementById(a==='fee'?'gw-fee-work':'gw-invoice-generate')
  r90Reveal(target)
  target?.scrollIntoView({block:'start'})
 }
 if(a==='restore'){
  const f=btn.closest('form'),key=r90DraftKey(f),draft=r90Drafts.get(key)
  if(draft)for(const x of f.querySelectorAll('textarea[name]'))if(draft.has(x.name))x.value=draft.get(x.name)
  btn.remove()
 }
},true)
document.addEventListener('input',e=>{
 if(!gwWorkspace())return
 const t=e.target
 if(t.closest('.g90-files')&&t.type==='search'){
  const box=t.closest('.g90-files'),q=t.value.trim().toLowerCase()
  for(const d of box.querySelectorAll('details')){
   for(const b of d.querySelectorAll('button'))b.hidden=!b.textContent.toLowerCase().includes(q)
   d.hidden=!d.querySelector('button:not([hidden])');d.open=!!q&&!d.hidden
  }
  box.querySelector('small').hidden=!!box.querySelector('details:not([hidden])')
 }
 if(t.matches('[data-g90-partners]')){
  for(const row of t.closest('details').querySelectorAll('[data-match] label'))row.hidden=!row.textContent.toLowerCase().includes(t.value.toLowerCase())
 }
 if(t.matches('textarea[name]')&&!/pass|secret|iban|token|key|code/i.test(t.name)){
  const key=r90DraftKey(t.form)
  if(key){
   const fields=r90Drafts.get(key)||new Map();fields.set(t.name,t.value);r90Drafts.set(key,fields)
   if(r90Drafts.size>40)r90Drafts.delete(r90Drafts.keys().next().value)
   if(!t.form.querySelector('[data-g90-saving]'))t.form.insertAdjacentHTML('beforeend','<small data-g90-saving>Textentwurf in dieser Sitzung gesichert</small>')
  }
 }
},true)
document.addEventListener('change',e=>{
 if(!gwWorkspace())return
 const t=e.target
 r90Tone(t)
 if(t.matches('[data-module90]')){
  const i=+t.dataset.module90
  if(t.checked)r90Widgets.delete(i);else r90Widgets.add(i)
  document.querySelector('[data-panel90="'+i+'"]').hidden=!t.checked
 }
 if(t.closest('[data-g90-filter]'))r90Filter(t.closest('[data-g90-filter]'))
 if(t.matches('.g90-match [name=partners]')){
  const p=t.closest('.g90-match')
  p.querySelector('summary').textContent='Fachbetriebe wählen · '+p.querySelectorAll(':checked').length+' ausgewählt'
 }
},true)
document.addEventListener('click',e=>{
 if(!gwWorkspace()||busy||!e.target.closest('[data-gw-phase],[data-erp-case-tab=process]'))return
 const row=document.querySelector('#gw-process-panel .gw-phase-row.selected')
 if(row&&row.offsetHeight){
  const list=row.parentElement
  list.scrollTop+=row.getBoundingClientRect().top-list.getBoundingClientRect().top
  if(e.target.closest('[data-gw-phase]'))document.getElementById('gw-process-phase-detail')?.scrollIntoView({block:'start'})
 }
})
