// Counters and drill-down always use the same session-scoped rows.
const w110Names={
 registrations:'Neue Registrierungen',bids:'Gültige Angebote',staffbill:'Rechnungen zur Prüfung',work:'Meine Arbeit',cases:'Offene Anfragen',orders:'Offene Aufträge',erp_sos:'Offene SOS-Aufträge',tasks:'Offene Aufgaben',notifications:'Ungelesene Meldungen',
 dates:'Termine',follow:'Wiedervorlagen',late:'Überfällig',due:'Heute und überfällig',all:'Meine Aufgaben',review:'Zur Prüfung',done:'Abgenommen',
 approval_review:'Rechnungen mit Handlungsbedarf',erp_documents:'Dokumententwürfe',erp_support:'Offene Supportfälle',erp_mail:'Nicht zugeordnete Testmails',dm:'Ungelesene Direktnachrichten',
 erp_hr:'Offene Personalanträge',r26_people:'Offenes Onboarding',files:'Personalunterlagen · Ablauf in 30 Tagen oder früher',
 erp_directory:'Prüfung oder Ablauf in 30 Tagen',erp_tenders55:'Laufende Ausschreibungen',erp_marketing:'Online-Anzeigen',completed:'Heute erledigt',
 urgent:'Sofort',today:'Heute fällig',fresh:'Neu / ungelesen',waiting:'Wartet auf Bestätigung',team:'Teamauslastung',prefs:'Zähler einstellen'
}
const w110Flags={queued280:'Versand vorgemerkt',failed280:'Versand fehlgeschlagen',delivery280:'Zustellung offen',shared:'Teamtermin',draft:'Entwurf',review:'Zur Prüfung',rejected:'Korrektur',approved:'Versandbereit',sent:'Offene Forderung',commission:'Provision offen',dispute:'Strittig',refund:'Rückzahlung',urgent:'Dringend',new:'Neu',fixed:'Projekt / Akte',active:'Online',check:'Zur Prüfung',confirmed:'Bestätigt',pending:'Unbestätigt',done:'Erledigt',cancelled:'Abgesagt',assigned:'Zugewiesen',returned:'Zurückgegeben',in_progress:'In Arbeit',submitted:'Eingereicht',accepted:'Abgenommen'}
const w110Custom={registrations:['Registrierungen','♙'],bids:['Angebote','▤'],staffbill:['Rechnungsprüfung','▤'],work:['Meine Arbeit','✓'],dates:['Termine','◷'],follow:['Wiedervorlagen','↻'],late:['Überfällig','!'],erp_mail:['Mailzuordnung','✉'],files:['Ablaufende Unterlagen','▧']}
const w110={user:null,data:null,generation:0,stamp:0,pending:false,again:false,failed:false,scope:'mine',hide:new Set(),key:'work',filter:'',date:'',mode:'list',dirty:false}
const w110Day=(d,n=0)=>new Date(Date.parse(d+'T12:00Z')+n*86400000).toISOString().slice(0,10)
const w110Key=k=>k==='erp_dm'?'dm':k
const w110Open=x=>!['done','completed'].includes(x.k)&&!['done','cancelled'].includes(x.state)
const w110Id=x=>(['orders','cases','erp_sos'].includes(x.k)?'job':x.k)+':'+x.id
function w110Rank(x){
 const day=w110.data.today
 if(!w110Open(x))return 5
 if(x.flag==='urgent'||['dispute','refund'].includes(x.flag)||x.day&&x.day<day)return 0
 if(x.day===day||['tasks','all','follow','erp_support','erp_hr','erp_documents','r26_people','files','erp_directory'].includes(x.k)||['review','rejected','check','commission'].includes(x.flag))return 1
 if(x.flag==='new'||x.k==='dm')return 2
 if(x.state==='pending'||x.k==='review'||x.flag==='sent')return 3
 return 4
}
function w110Unique(rows){
 const seen=new Set()
 return rows.slice().sort((x,y)=>w110Rank(x)-w110Rank(y)||(x.day||'9999').localeCompare(y.day||'9999')||(x.time||'').localeCompare(y.time||'')||Number(y.k==='erp_sos')-Number(x.k==='erp_sos')).filter(x=>{const key=w110Id(x);if(seen.has(key))return false;seen.add(key);return true})
}
function w110Rows(k,all=false){
 const d=w110.data;if(!d)return []
 const day=d.today
 return w110Unique(d.rows.filter(x=>{
 if(d.owner&&w110.scope!=='company'&&(w110.scope==='mine'?!x.mine:x.mine))return false
 if(k==='completed')return x.k==='completed'||x.completed===day
 if(k==='done')return x.k==='done'
 if(k==='dates'&&all)return x.k==='dates'
 if(!w110Open(x))return false
 if(k==='work')return true
 if(k==='late')return x.day&&x.day<day
 if(k==='today')return x.day===day
 if(k==='urgent')return w110Rank(x)===0
 if(k==='fresh')return w110Rank(x)===2
 if(k==='waiting')return w110Rank(x)===3
 if(k==='due')return x.k==='all'&&x.day&&x.day<=day
 return x.k===k
 }))
}
function w110Button(k,label,cls=''){
 return '<button type="button" class="'+cls+'" data-w110="'+esc(k)+'">'+esc(label)+'</button>'
}
function w110Link(k){
 const [title,symbol]=w110Custom[k]
 return '<div class="g90-link"><button type="button" class="gw-side-link" data-w110="'+k+'" title="'+title+'" aria-label="'+title+'">'+gwIcon(k,symbol)+'<span class="gw-side-label">'+title+'</span></button></div>'
}
function w110Bind(side){
 const staff=!!profile?.staff_role
 const after=(id,html)=>side.querySelector('.gw-side-group [data-id="'+id+'"]')?.closest('.g90-link')?.insertAdjacentHTML('afterend',html)
 after(staff?'calendar':'erp_calendar',w110Link('dates')+(staff?'':w110Link('follow'))+w110Link('late'))
 if(staff)after('review',w110Link('staffbill'))
 if(!staff){after('erp_directory',w110Link('registrations'));after('erp_tenders55',w110Link('bids'));after('erp_dm',w110Link('erp_mail'));after('r26_people',w110Link('files'))}
 side.querySelector('[data-id="'+(staff?'home':'erp_dashboard')+'"]')?.insertAdjacentHTML('afterend',w110Link('work'))
 for(const el of side.querySelectorAll('.g90-link>.gw-side-link')){
 const k=w110Key(el.dataset.id||el.dataset.w110)
 if(!Object.hasOwn(w110Names,k)||k==='done')continue
 el.parentElement.dataset.count110=k
 }
 w110Paint()
}
function w110Paint(){
 const side=document.querySelector('#gw-sidebar')
 if(!side)return
 for(const el of side.querySelectorAll('.w110-badge'))el.remove()
 const groups=new Map()
 for(const host of side.querySelectorAll('[data-count110]')){
 const k=host.dataset.count110
 if(w110.hide.has(k))continue
 const rows=w110Rows(k)
 const group=host.closest('[data-gw-group]')
 if(group){if(!groups.has(group))groups.set(group,[]);groups.get(group).push(...rows)}
 if(w110.data&&!rows.length)continue
 const n=w110.data?rows.length:w110.failed?'–':'…'
 const info=w110Names[k]+' · '+(w110.data?n:'Zähler nicht verfügbar')
 const badge=document.createElement('button')
 badge.type='button';badge.className='w110-badge w110-r'+(rows.length?w110Rank(rows[0]):5)
 badge.dataset.w110=k;badge.title=info;badge.setAttribute('aria-label',info);badge.textContent=n>99?'99+':n
 host.firstElementChild.after(badge)
 }
 for(const [g,list] of groups){
 const rows=w110Unique(list);if(!rows.length)continue
 const n=rows.filter(x=>w110Rank(x)===w110Rank(rows[0])).length
 const mark=document.createElement('span');mark.className='w110-badge w110-r'+w110Rank(rows[0]);mark.textContent=n>99?'99+':n
 mark.title=n+' Vorgänge der höchsten Priorität';g.querySelector('summary').append(mark)
 }
}
function w110Reset(){
 w110.generation++;w110.saving=false;w110.data=null;w110.user=null;w110.failed=false;w110.pending=false;w110.again=false;w110.hide.clear();w110.scope='mine';w110.stamp=0
 document.getElementById('work110')?.remove()
}
function w110Session(on){
 if(!on||w110.user!==profile){
 w110Reset()
 if(on){w110.user=profile;w110.scope=profile?.owner?'company':'mine';queueMicrotask(()=>w110Fetch())}
 }
}
async function w110Fetch(op='read',p={}){
 if(!gwWorkspace()||w110.user!==profile||!profile||document.hidden&&op==='read')return
 if(w110.pending&&op==='read'){w110.again=true;return}
 const gen=++w110.generation;w110.saving=op!=='read'
 w110.pending=true
 try{
 const d=await http('/rest/v1/rpc/gw_work110',{p_op:op,p_data:p})
 if(gen!==w110.generation||w110.user!==profile||!gwWorkspace())return
 if(typeof d?.owner!=='boolean'||d.owner!==!!profile.owner||!Array.isArray(d.rows)||!Array.isArray(d.team)||!d.today)throw Error('unknownSave')
 w110.data=d;w110.stamp=Date.now();w110.failed=false
 }catch(e){
 if(gen!==w110.generation)return
 if(op!=='read'){
 const warning=document.querySelector('#work110 [role=alert]')
 if(warning)warning.textContent='Termin nicht bestätigt. Titel, Datum und Sitzung prüfen oder den Stand aktualisieren.'
 return
 }
 w110.data=null;w110.failed=true
 }finally{
 if(gen===w110.generation){w110.pending=false;w110.saving=false;w110Paint();if(w110.again){w110.again=false;queueMicrotask(()=>w110Fetch())}}
 }
 const dlg=document.getElementById('work110')
 if(dlg&&(!w110.data||op!=='read'||!dlg.querySelector('[data-create110][open]')&&!dlg.contains(document.activeElement?.closest('input,select'))))w110Render()
}
let w110Timer
function w110Updated(){
 clearTimeout(w110Timer)
 if(gwWorkspace())w110Timer=setTimeout(()=>w110Fetch(),400)
}
setInterval(()=>{if(!document.hidden&&!busy&&gwWorkspace()&&Date.now()-w110.stamp>55000)w110Fetch()},60000)
document.addEventListener('visibilitychange',()=>{if(!document.hidden&&Date.now()-w110.stamp>15000)w110Updated()})
function w110Calendar(rows){
 const day=w110.date||w110.data.today
 const dt=new Date(day+'T12:00Z'),start=w110Day(day,-((dt.getUTCDay()+6)%7))
 const month=day.slice(0,7)+'-01',base=w110Day(month,-((new Date(month+'T12:00Z').getUTCDay()+6)%7))
 const times=new Map()
 rows.forEach(x=>{if(x.day)times.set(x.day,(times.get(x.day)||0)+1)})
 const nav='<div class="w110-bar">'+w110Button('prev','‹ Zurück')+'<b>'+esc(gwCaseDate(day))+'</b>'+w110Button('next','Weiter ›')+w110Button('now','Heute')+'</div>'
 const cell=d=>'<button type="button" data-day110="'+d+'" aria-pressed="'+(day===d)+'"><span>'+d.slice(-2)+'</span><b>'+(times.get(d)||'')+'</b></button>'
 if(w110.mode==='year')return nav+'<div class="w110-year">'+Array.from({length:12},(_,i)=>{
 const prefix=day.slice(0,4)+'-'+String(i+1).padStart(2,'0')
 return '<button type="button" data-month110="'+prefix+'">'+new Date(prefix+'-01T12:00Z').toLocaleString('de-DE',{month:'short'})+' · '+rows.filter(x=>x.day?.startsWith(prefix)).length+'</button>'
 }).join('')+'</div>'
 const n=w110.mode==='week'?7:w110.mode==='month'?42:0
 return nav+(n?'<div class="w110-week">'+['Mo','Di','Mi','Do','Fr','Sa','So'].map(v=>'<span>'+v+'</span>').join('')+Array.from({length:n},(_,i)=>cell(w110Day(n===7?start:base,i))).join('')+'</div>':'')
}
function w110Item(x,i){
 const title=x.title||w110Names[x.k]
 const status=w110Flags[x.flag]||w110Flags[x.state]||['Dringend','Offen','Neu','Warten','Aktiv','Erledigt'][w110Rank(x)]
 const day=x.day?gwCaseDate(x.day)+(x.time?' · '+x.time:''):''
 const action=x.flag==='shared'?'':x.rev?(w110Open(x)?(x.state==='pending'?w110Button('confirmed:'+i,'Bestätigen'):'')+w110Button('done:'+i,'Erledigt')+w110Button('cancelled:'+i,'Absagen'):''):w110Button('go:'+i,'Öffnen →')
 return '<article><div><small>'+esc([w110Names[x.k],status,day].filter(Boolean).join(' · '))+'</small><strong>'+esc(title)+'</strong></div><div class="w110-bar">'+action+'</div></article>'
}
function w110Render(){
 const el=document.getElementById('work110')
 if(!el)return
 const d=w110.data,key=w110.key
 const scroll=el.scrollTop
 const top='<header><div><small>GEWERKORA · R280</small><h2>'+esc(w110Names[key]||'Meine Arbeit')+'</h2></div>'+w110Button('close','Schließen')+'</header>'
 if(!d){el.innerHTML=top+'<p>'+(w110.failed?'Arbeitsdaten nicht verfügbar. Sitzung prüfen und erneut laden.':'Arbeitsdaten werden geladen …')+'</p>'+w110Button('refresh','Aktualisieren');return}
 const scope=d.owner?'<label>Ansicht<select data-scope110>'+[['company','Gesamtunternehmen'],['mine','Mein Bereich'],['team','Mitarbeiterzuweisungen']].map(([k,n])=>'<option value="'+k+'" '+(k===w110.scope?'selected':'')+'>'+n+'</option>').join('')+'</select></label>':''
 const bar='<div class="w110-bar">'+scope+w110Button('work','Meine Arbeit')+w110Button('dates','Termine')+((d.owner||d.leader)?w110Button('team','Team'):'')+w110Button('prefs','Zähler')+w110Button('refresh','Aktualisieren')+'</div><small>Stand '+new Date(w110.stamp).toLocaleTimeString('de-DE')+' · '+(d.owner?'Unzugewiesenes zählt zum Inhaber. ':'')+'Aktualisierung jede Minute bei sichtbarer Seite.</small>'
 let html=''
 if(key==='prefs'){
 const keys=[...new Set(Array.from(document.querySelectorAll('[data-count110]'),e=>e.dataset.count110))]
 html='<p>Für diese Sitzung anzeigen</p>'+keys.map(k=>'<label class="w110-check"><input type="checkbox" data-show110="'+k+'" '+(w110.hide.has(k)?'':'checked')+'> '+esc(w110Names[k])+'</label>').join('')
 }else if(key==='team'){
 html='<p>Offene Mitarbeiteraufgaben nach Zuweisung. Teamleitungen sehen die für sie freigegebenen Summen.</p>'+d.team.map(t=>'<article><strong>'+esc(t.name)+'</strong><span>'+t.n+' offen · '+t.due+' heute · '+t.late+' überfällig</span></article>').join('')+(d.team.length?'':'Keine sichtbaren Mitarbeiter.')
 }else{
 const dates=key==='dates',fin=key==='approval_review'
 let rows=w110Rows(key,dates)
 if(key==='work'){
 html+='<div class="w110-tiles">'+['urgent','today','fresh','waiting','dates','follow','completed'].filter(k=>d.owner||k!=='follow').map(k=>'<button type="button" data-w110="'+k+'"><b>'+w110Rows(k).length+'</b>'+w110Names[k]+'</button>').join('')+'</div>'
 }
 if(dates){
 html+='<details data-create110><summary>+ Persönlichen Termin anlegen</summary><form id="w110-create"><label>Betreff<input name="title" maxlength="150" required></label><div class="w110-bar"><label>Datum<input name="day" type="date" required value="'+(w110.date||d.today)+'"></label><label>Uhrzeit<input type="time" name="time"></label><button>Speichern</button></div>'+(!d.owner?'<label class="w110-check"><input type="checkbox" name="shared"> Termin mit Inhaber und berechtigter Teamleitung teilen</label>':'')+'</form></details>'
 const weekEnd=w110Day(d.today,6-((new Date(d.today+'T12:00Z').getUTCDay()+6)%7))
 const rules={personal:['Persönlich',x=>w110Open(x)&&!!x.rev],shared:['Team',x=>x.flag==='shared'],open:['Offen',w110Open],today:['Heute',x=>w110Open(x)&&x.day===d.today],tomorrow:['Morgen',x=>w110Open(x)&&x.day===w110Day(d.today,1)],week:['Diese Woche',x=>w110Open(x)&&x.day>=w110Day(weekEnd,-6)&&x.day<=weekEnd],pending:['Unbestätigt',x=>x.state==='pending'],late:['Überfällig',x=>w110Open(x)&&x.day<d.today],done:['Erledigt',x=>x.state==='done'],cancelled:['Abgesagt',x=>x.state==='cancelled']}
 html+='<div class="w110-bar">'+Object.entries(rules).map(([k,[n,fn]])=>w110Button('filter:'+k,n+' '+rows.filter(fn).length,(w110.filter||'open')===k?'chosen':'')).join('')+'</div>'
 rows=rows.filter(rules[w110.filter||'open'][1])
 html+='<div class="w110-bar">'+Object.entries({list:'Liste',day:'Tag',week:'Woche',month:'Monat',year:'Jahr'}).map(([k,n])=>w110Button('mode:'+k,n,w110.mode===k?'chosen':'')).join('')+'</div>'
 if(w110.mode!=='list'){
 html+=w110Calendar(rows)
 const day=w110.date||d.today
 rows=rows.filter(x=>w110.mode==='year'?x.day?.slice(0,4)===day.slice(0,4):x.day===day)
 }
 html+='<small>Persönliche Termine und feste Projekttermine. Erledigte und abgesagte persönliche Termine der letzten 90 Tage.</small>'
 }
 if(fin){
 const tags=[...new Set(rows.map(x=>x.flag))]
 html+='<div class="w110-bar">'+w110Button('filter:','Alle')+tags.map(k=>w110Button('filter:'+k,w110Flags[k],w110.filter===k?'chosen':'')).join('')+'</div>'
 if(w110.filter)rows=rows.filter(x=>x.flag===w110.filter)
 }
 el.items=rows
 html+='<h3>'+rows.length+' '+(rows.length===1?'Eintrag':'Einträge')+'</h3>'+rows.map(w110Item).join('')
 }
 el.innerHTML=top+bar+'<div role="alert"></div>'+html
 el.scrollTop=scroll
}
function w110Show(key){
 let el=document.querySelector('#work110')
 if(!el){
 el=document.createElement('dialog');el.id='work110';el.setAttribute('aria-label','Arbeitsübersicht')
 el.addEventListener('close',()=>el.remove(),{once:true})
 document.body.append(el)
 }
 w110.key=key;w110.filter='';w110.mode='list';w110.date='';w110Render()
 if(!el.open)el.showModal()
 el.scrollTop=0
 if(!w110.pending&&Date.now()-w110.stamp>15000)w110Fetch()
}
function w110Go(x){
 const staff=!!profile?.staff_role
 let id=({staffbill:'all',registrations:'erp_directory',bids:'erp_tenders55',files:'r26_people',erp_mail:'erp_dm',dm:staff?'dm':'erp_dm',completed:'tasks'})[x.k]||x.k
 let action=staff?'erp_staff_app':'erp_app'
 if(!staff&&x.job&&!['erp_tenders55','notifications','bids'].includes(x.k)){
 erpNextCaseTab=x.tab||'process';id=x.job;action='ops_case'
 }else if(!staff&&x.k==='dm')id='erp_dm'
 if(staff&&!gwStaffApps.some(a=>a[0]===id))return
 const proxy=document.createElement('button')
 proxy.type='button';proxy.hidden=true;proxy.dataset.action=action;proxy.dataset.id=id
 document.body.append(proxy);proxy.click();proxy.remove()
}
document.addEventListener('click',ev=>{
 const btn=ev.target.closest?.('[data-w110],[data-day110],[data-month110]')
 if(!btn||!gwWorkspace()||busy)return
 ev.preventDefault()
 const el=document.getElementById('work110')
 if(btn.dataset.day110||btn.dataset.month110){
 w110.date=btn.dataset.day110||btn.dataset.month110+'-01'
 if(btn.dataset.month110)w110.mode='month'
 w110Render();return
 }
 const [act,arg]=btn.dataset.w110.split(':')
 if(gwSidebarMobileOpen){gwSidebarMobileOpen=false;gwSidebarSync()}
 if(act==='close'){el.close();return}
 if(act==='refresh'){w110Fetch();return}
 if(act==='go'){const row=el.items[+arg];el.close();w110Go(row);return}
 if(['confirmed','done','cancelled'].includes(act)){
 if(w110.saving)return
 const x=el.items[+arg]
 if(act==='cancelled'&&!confirm('Termin wirklich absagen?'))return
 w110Fetch(act,{id:x.id,rev:x.rev});return
 }
 if(act==='mode')w110.mode=arg
 else if(act==='filter'){w110.filter=arg;w110.mode='list'}
 else if(act==='now')w110.date=w110.data.today
 else if(act==='next'||act==='prev'){
 const n=act==='next'?1:-1,date=w110.date||w110.data.today
 const t=new Date(date+'T12:00Z')
 if(w110.mode==='year')t.setUTCFullYear(t.getUTCFullYear()+n,0,1)
 else if(w110.mode==='month')t.setUTCMonth(t.getUTCMonth()+n,1)
 else t.setUTCDate(t.getUTCDate()+n*(w110.mode==='week'?7:1))
 w110.date=t.toISOString().slice(0,10)
 }else{w110Show(act);return}
 w110Render()
})
document.addEventListener('change',ev=>{
 const t=ev.target
 if(t.matches('[data-scope110]')){w110.scope=t.value;w110Paint();w110Render()}
 if(t.matches('[data-show110]')){w110.hide[t.checked?'delete':'add'](t.dataset.show110);w110Paint()}
})
document.addEventListener('submit',ev=>{
 if(ev.target.id!=='w110-create')return
 ev.preventDefault()
 if(!gwWorkspace()||w110.saving)return
 const values=Object.fromEntries(new FormData(ev.target))
 w110.filter='';w110.mode='list';w110.date=values.day
 if(w110.scope==='team')w110.scope='mine'
 w110Fetch('create',values)
})
