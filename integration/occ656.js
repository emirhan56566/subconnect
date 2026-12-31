// GEWERKORA LIVE R656. Evidence-driven, read-only owner control center.
const occAreas656={intake:'Anfragen',order:'Aufträge',process:'Bearbeitung',bid:'Partner & Vergabe',file:'Dokumente',mail:'Postfach',team:'Team & Personal',auto:'Workflows',money:'Finanzen',alert:'Hinweise',settings:'Einstellungen & Rechte',sales:'Marketing & Vertrieb',development:'Entwicklung & Releases',import:'Datenimporte',system:'Systemdienste',security:'Sicherheit & Nachweise',ai:'KI-Agenten',support:'Support'}
const occStates656={recorded:'Protokolliert',running:'Läuft',waiting:'Wartet',done:'Beendet',error:'Fehler',warning:'Hinweis / Eskalation'}
const occSourceStates656={connected:'Verbunden',unconfigured:'Nicht konfiguriert',unavailable:'Nicht bestätigt',checking:'Verbindung wird geprüft'}
const occField656={inquiry_code:'Anfragenummer',order_code:'Auftragsnummer',progress:'Abgeschlossene Einheiten',total:'Gesamteinheiten',rule:'Regel',rule_id:'Regel-ID',trigger:'Auslöserkennung',effect:'Aktionstyp',item_state:'Aktueller Eintragsstatus',task:'Aufgabe',revision:'Revision',due:'Fällig am',priority:'Priorität',escalated:'Eskaliert',created_count:'Erstellte Einträge',error_count:'Fehlerzahl',old_enabled:'Vorher aktiv',new_enabled:'Jetzt aktiv',error_code:'Fehlercode',workflow_id:'Workflow-ID',task_count:'Angelegte Aufgaben',phase:'Phase',action_state:'Aktueller Aktionsstatus',attempts:'Versuche',next_at:'Nächste Prüfung',level:'Eskalationsstufe',action:'Aktion',step:'Prozessschritt',invoice:'Rechnung',invoice_state:'Aktueller Rechnungsstatus',delivery:'Versandstatus',dispute:'Strittig',message_kind:'Nachrichtenart',attachment_present:'Anhang vorhanden',before:'Vorher',after:'Nachher',stage:'Status',rule_key:'Regelkennung',enabled:'Aktiv',run_kind:'Laufart',result_verified:'Ergebnis bestätigt',kind:'Art',evidence:'Nachweis',state:'Status',completed_on:'Nachweisdatum',outcome:'Ergebniscode',http_status:'HTTP-Status',imported:'Importiert',updated:'Aktualisiert',skipped:'Übersprungen',malformed:'Fehlerhaft',files:'Dateien',page:'Seite',operation:'Aktion',policy_version:'Richtlinienversion',service:'Dienst',run_status:'Laufstatus',duration_ms:'Gemessene Laufzeit (ms)',commit:'Commit',message:'Commit-Titel',branch:'Branch',workflow:'CI-Workflow',run:'Lauf-ID',conclusion:'Ergebnis',status:'Status',deploy:'Deployment',target:'Ziel',source:'Quelle'}
const occEsc656=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'})[c])
const occTime656=x=>{const t=Date.parse(x);return Number.isFinite(t)?new Intl.DateTimeFormat('de-DE',{timeZone:'Europe/Berlin',day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit'}).format(t):'Nicht erfasst'}
const occDuration656=(ms)=>!Number.isFinite(ms)||ms<0?'Nicht messbar':ms<1000?Math.round(ms)+' ms':ms<60000?(ms/1000).toFixed(ms<10000?1:0)+' s':Math.floor(ms/60000)+' min '+Math.floor(ms/1000%60)+' s'
function occLabel656(e){if(e.label)return e.label;return typeof title520==='function'?title520(e):String(e.op||'Ereignis')}
function occArea656(e){return ['intake','order','process'].includes(e.area)?'order':e.area}
function occState656(e,live=true){
 let s=Object.hasOwn(occStates656,e.state)?e.state:'recorded'
 if(live&&e.detail?.item_state==='open'&&!['error','warning'].includes(s))s=e.detail.escalated===true?'warning':'waiting'
 if(live&&e.detail?.item_state==='error')s='error'
 if(live&&['queued','retry'].includes(e.detail?.action_state)&&!['error','warning'].includes(s))s='waiting'
 if(live&&e.detail?.action_state==='error')s='error'
 return s
}
const occNum656=v=>typeof v==='number'&&Number.isFinite(v)?v:null
function occGroup656(rows,live=true){
 const m=new Map()
 for(const e of rows){if(!e||!e.id||!Number.isFinite(Date.parse(e.ts)))continue;const key=e.trace||e.id;if(!m.has(key))m.set(key,[]);m.get(key).push(e)}
 return [...m].map(([key,events])=>{
  events.sort((a,b)=>Date.parse(a.ts)-Date.parse(b.ts)||String(a.id).localeCompare(String(b.id)))
  const last=events.at(-1),first=events[0],state=occState656(last,live), a=occArea656(last)
  // Elapsed between observed events is not a measured total execution time.
  const measured=occNum656(last.detail?.duration_ms), observed=Date.parse(last.ts)-Date.parse(first.ts)
  const progress=occNum656(last.detail?.progress),total=occNum656(last.detail?.total)
  return {key,events,first,last,state,area:a,title:occAreas656[a]||a||'Ereignis',measured,observed,progress:progress!==null&&total!==null&&total>0&&progress>=0&&progress<=total?{done:progress,total}:null}
 }).sort((a,b)=>Date.parse(b.last.ts)-Date.parse(a.last.ts)||String(a.key).localeCompare(String(b.key)))
}
function occBerlinMidnight656(date){
 if(!/^\d{4}-\d{2}-\d{2}$/.test(date||''))return NaN
 const utc=Date.parse(date+'T00:00:00Z');if(!Number.isFinite(utc))return NaN
 const fmt=new Intl.DateTimeFormat('en-GB',{timeZone:'Europe/Berlin',timeZoneName:'longOffset'})
 let value=utc
 for(let i=0;i<2;i++){const part=fmt.formatToParts(value).find(x=>x.type==='timeZoneName')?.value||'GMT+00:00',m=part.match(/GMT([+-])(\d{2}):(\d{2})/);const offset=m?(Number(m[2])*60+Number(m[3]))*60000*(m[1]==='-'?-1:1):0;value=utc-offset}
 return value
}
function occFilter656(rows,f,server){
 const time=Date.parse(server)||Date.now(), start=f.hours==='custom'?occBerlinMidnight656(f.from):time-Number(f.hours)*3600000,end=f.hours==='custom'?occBerlinMidnight656(Number.isFinite(Date.parse(f.to))?new Date(Date.parse(f.to)+86400000).toISOString().slice(0,10):'')-1:time+1000
 const q=(f.q||'').trim().toLocaleLowerCase('de')
 return rows.filter(e=>{const t=Date.parse(e.ts);return t>=start&&t<=end&&(!f.area||occArea656(e)===f.area)&&(!f.person||e.person===f.person)&&(!f.status||occState656(e,f.live!==false)===f.status)&&(!q||[occLabel656(e),e.code,e.person,e.source,occAreas656[e.area],e.detail?.rule,e.detail?.service,e.detail?.step,e.detail?.invoice,e.detail?.commit,e.detail?.message].join(' ').toLocaleLowerCase('de').includes(q))})
}
function occCSV656(rows){
 const cell=x=>{let s=String(x??'');if(/^[=+\-@\t\r]/.test(s.trimStart())||/^[\t\r]/.test(s))s="'"+s;return '"'+s.replace(/"/g,'""')+'"'}
 return '\ufeff'+[['Zeit','Bereich','Ereignis','Vorgang','Quelle','Status','Ausführender'],...rows.map(e=>[e.ts,occAreas656[e.area]||e.area,occLabel656(e),e.mode==='pilot'?'Pilot (geschützt)':e.code||'',e.source,occStates656[occState656(e)],e.person])].map(r=>r.map(cell).join(';')).join('\r\n')
}
function startOcc656(){
 if(!owner350()||document.getElementById('occ656')||document.getElementById('live520'))return
 const user=profile,box=document.createElement('dialog'),h=occEsc656
 box.id='occ656';box.setAttribute('aria-label','Gewerkora Live – Gesamtleitstand')
 const B=(k,t,v='',cl='')=>'<button type="button" class="'+h(cl)+'" data-occ="'+h(k)+'" data-value="'+h(v)+'">'+h(t)+'</button>'
 const opts=(obj,none)=> (none?'<option value="">'+h(none)+'</option>':'')+Object.entries(obj).map(([v,s])=>'<option value="'+h(v)+'">'+h(s)+'</option>').join('')
 const groupAreas={...occAreas656};delete groupAreas.intake;delete groupAreas.process
 // Reuse the actual authorized ERP entries instead of introducing a duplicate routing system.
 const side=document.getElementById('gw-sidebar')
 const navIds=['erp_dashboard','cases','orders','customers','companies','tasks','erp_documents','finance_review','team','erp_automation','erp_settings']
 const navItems=navIds.map(id=>side?.querySelector('[data-action="erp_app"][data-id="'+id+'"]')).filter(Boolean)
 const workflowNav=side?.querySelector('[data-open350]')
 if(workflowNav)navItems.splice(1,0,workflowNav)
 const nav=navItems.length?'<nav class="occ-side" aria-label="ERP-Navigation"><strong>GEWERKORA ERP</strong><span class="occ-nav-current" aria-current="page">◉ Gewerkora Live</span>'+navItems.map((el,i)=>B('nav',el.querySelector('.gw-side-label')?.textContent?.trim()||el.title||el.textContent.trim(),String(i))).join('')+'</nav>':''
 box.innerHTML='<header class="occ-head"><div class="occ-brand"><small>GEWERKORA · R656 · GESCHÜTZTER TESTBETRIEB</small><h2>Gewerkora Live – Gesamtleitstand</h2></div><output role="status" id="occ-connection">Verbindung wird geprüft …</output><div class="occ-tools">'+B('reload','Aktualisieren')+B('fullscreen','Vollbild')+B('tv','TV-Modus')+B('classic','Karten & bisherige Live-Ansicht')+B('close','Schließen')+'</div></header>'+
 '<div class="occ-shell">'+nav+'<div class="occ-scroll"><div class="occ-filters"><label>Bereich<select id="occ-area">'+opts(groupAreas,'Alle Bereiche')+'</select></label><label>Zeitraum<select id="occ-hours">'+opts({'0.25':'Letzte 15 Minuten','1':'Letzte Stunde','24':'24 Stunden','168':'7 Tage','custom':'Eigener Zeitraum'})+'</select></label><label class="occ-date" hidden>Von<input id="occ-from" type="date"></label><label class="occ-date" hidden>Bis<input id="occ-to" type="date"></label><label>Ausführender<select id="occ-person"><option value="">Alle</option></select></label><label>Status<select id="occ-status">'+opts(occStates656,'Alle Status')+'</select></label><label class="occ-search">Suche<input id="occ-q" type="search" placeholder="Vorgang, Auftrag, Workflow, Dienst …"></label><div class="occ-filter-actions">'+B('reset','Zurücksetzen')+B('animation','Animation aus')+B('replay','Wiedergabe')+B('export','CSV exportieren')+'</div></div>'+
 '<div class="occ-replay" hidden></div><div class="occ-data-status" role="status"></div><div class="occ-summary"></div><div class="occ-layout"><div class="occ-list-col"><section class="occ-panel"><div class="occ-section-head"><div><h3>Aktive & zuletzt erfasste Vorgänge</h3><p>Belegte Schritte aus den verbundenen Journalen, gleichzeitig sichtbar.</p></div><span class="occ-trace-count"></span></div><div class="occ-traces"></div></section><section class="occ-panel occ-log"><div class="occ-section-head"><h3>Neueste Systemereignisse</h3><span class="occ-event-count"></span></div><div class="occ-table"></div></section></div><aside class="occ-right"><section class="occ-panel occ-detail"></section><section class="occ-panel occ-sources"></section></aside></div></div></div>'
 document.body.append(box);box.showModal();
 const $=s=>box.querySelector(s),status=$('#occ-connection')
 let data=null,external=[],externalSources=[],externalAt='',externalError='',providerPending=false,providerAbort=null,closed=false,stale=true,tv=false,anim=!matchMedia('(prefers-reduced-motion: reduce)').matches,selected='',tab='flow',rowsMax=30,logMax=50,play=null,playPos=0,playing=false,playTimer,transport,providerTimer,observer
 let fresh=new Set(),seen=new Map()
 const f=()=>({area:$('#occ-area').value,hours:$('#occ-hours').value,from:$('#occ-from').value,to:$('#occ-to').value,person:$('#occ-person').value,status:$('#occ-status').value,q:$('#occ-q').value,live:!play})
 const all=()=>[...(data?.events||[]),...external].filter(e=>e&&e.id&&e.ts)
 const sinceDate=()=>new Date(Date.now()-6*86400000).toISOString().slice(0,10),today=()=>new Date().toISOString().slice(0,10)
 $('#occ-from').value=sinceDate();$('#occ-to').value=today()
 function chip(s){return '<span class="occ-chip occ-'+h(s)+'">'+h(occStates656[s]||s)+'</span>'}
 function textval(v){if(v===null||v===undefined||v==='')return 'Nicht erfasst';if(v===true)return 'Ja';if(v===false)return 'Nein';if(typeof v==='object')return Object.entries(v).map(([k,x])=>(occField656[k]||k)+': '+textval(x)).join(' · ')||'Nicht erfasst';return String(v)}
 function safeDetails(e,live){const d=e.detail||{};return Object.entries(d).filter(([k,v])=>v!==null&&v!==undefined&&Object.hasOwn(occField656,k)&&(live||!['item_state','action_state','invoice_state','delivery','escalated','next_at','attempts','level','due'].includes(k)))}
 function dl(pairs){return '<dl>'+pairs.map(([k,v])=>'<div><dt>'+h(k)+'</dt><dd>'+h(textval(v))+'</dd></div>').join('')+'</dl>'}
 function typeClass(g){if(g.state==='error')return 'error';if(g.state==='warning'||g.state==='waiting')return 'waiting';if(g.area==='development')return 'development';if(g.area==='settings'||g.area==='team')return 'settings';if(g.area==='auto'||g.area==='ai')return 'auto';return 'green'}
 function activeData(){if(play)return play.slice(0,playPos);if(tv)return occFilter656(all(),{hours:'24',live:true},data?.server);return occFilter656(all(),f(),data?.server)}
 function buildSummary(gs){
  const c=play?{}:data?.summary||{},known=x=>Number.isFinite(x)?String(x):'–'
  const running=gs.filter(g=>g.state==='running').length,waiting=gs.filter(g=>g.state==='waiting').length,done=gs.filter(g=>g.state==='done').length,errors=gs.filter(g=>g.state==='error').length
  const dev=gs.filter(g=>g.area==='development'&&g.state==='running').length
  
  const values=[
   ['Laufend · gefiltert',data?running:'–','green'],['Regeln R350 / R640',data?known(c.rules350)+' / '+known(c.rules640):'–','auto'],
   ['Zeitpläne aktiv / registriert',known(c.cron_enabled)+' / '+known(c.cron_registered),'auto'],['Zeitplanläufe aktuell',known(c.cron_running),'auto'],
   ['Entwicklung laufend',externalSources.some(x=>x.source==='GitHub'&&x.state==='connected')||externalSources.some(x=>['Render','Vercel'].includes(x.source)&&x.state==='connected')?dev:'–','development'],
   ['Wartend · gefiltert',data?waiting:'–','waiting'],['Offene Workflow-Einträge',known(c.workflow_open),'waiting'],['Beendet · gefiltert',data?done:'–','green'],['Fehler · gefiltert',data?errors:'–','error'],['Dienstfehler zuletzt',known(c.cron_failed_last),'error'],
   ['Offene Eskalationen R350',known(c.workflow_escalated),'warning']
  ]
  $('.occ-summary').innerHTML=values.map(([k,v,cl])=>'<div class="occ-kpi occ-'+cl+'"><span>'+h(k)+'</span><b>'+h(v)+'</b></div>').join('')
  $('.occ-data-status').textContent=(play?'Historische Wiedergabe · keine aktuellen Statuswerte':tv?'TV-Modus · Detaildaten, Namen, Aktennummern und Exporte ausgeblendet':stale?'Verbindung nicht bestätigt. Gezeigte Daten können veraltet sein.':'Letzter bestätigter ERP-Abruf: '+occTime656(data?.server))+
   (data?.limited?' · Auswahl begrenzt (max. 1.000 ERP-Ereignisse, 180 je Bereich / 500 Altjournal-Ereignisse)':'')+
   (data?.cron_limited?' · letzte 220 Zeitplanläufe':'')+
   (!play&&data?.summary?.paused?' · Workflow-Not-Aus aktiv':'')+
   (data?' · Erfasste Fenster: höchstens 7 Tage, externe Quellen separate Stichprobe.':'')
 }
 function runningElapsed(g){const start=Date.parse(g.last.ts),end=Date.parse(g.last.mode==='external'?externalAt:data?.server);return !play&&!stale&&g.state==='running'&&Number.isFinite(end)&&end>=start?end-start:null}
 function traceCard(g){
  const e=g.last,selectedClass=!tv&&g.key===selected?' selected':'',pulse=anim&&g.events.some(x=>fresh.has(x.id))?' pulse':''
  const list=g.events.slice(-4),same=tv?'':(e.code?' · '+e.code:e.detail?.rule?' · '+e.detail.rule:e.detail?.service?' · '+e.detail.service:'')
  const description=tv?'':(e.person||e.source||'')+' · '+occTime656(e.ts)
  const current=g.events.length>4?'<span class="occ-earlier">+'+(g.events.length-4)+' Schritte</span>':''
  const nodes=list.map((x,i)=>'<span class="occ-node'+(i===list.length-1?' current':'')+(anim&&fresh.has(x.id)?' signal':'')+'"><i aria-hidden="true">'+(i===list.length-1?(g.state==='running'?'↻':g.state==='error'?'!':'●'):'·')+'</i><span>'+h(occLabel656(x))+'</span></span>').join('<span class="occ-arrow" aria-hidden="true">→</span>')
  const length=g.measured!==null?'Laufzeit '+occDuration656(g.measured):runningElapsed(g)!==null?'Seit Start (Abruf) '+occDuration656(runningElapsed(g)):g.events.length>1?'Beobachtet '+occDuration656(g.observed):'Laufzeit nicht erfasst'
  return '<button type="button" data-occ="trace" data-value="'+h(tv?'':g.key)+'" class="occ-trace tone-'+typeClass(g)+selectedClass+pulse+'" '+(tv?'disabled':'')+'><span class="occ-trace-title"><b>'+h(g.title+same)+'</b><small>'+h(description||e.source||'')+'</small><small>'+h(tv?'':occLabel656(e))+'</small></span><span class="occ-nodes">'+current+nodes+'</span><span class="occ-trace-state">'+chip(g.state)+'<small>'+h(length)+'</small>'+(g.progress?'<progress max="'+g.progress.total+'" value="'+g.progress.done+'"></progress><small>'+g.progress.done+' / '+g.progress.total+'</small>':'')+'</span></button>'
 }
 const legalCase=e=>!tv&&!stale&&!play&&e?.mode==='test'&&/^[0-9a-f-]{36}$/i.test(e.job||'')
 function showDetail(g){
  if(tv){$('.occ-detail').innerHTML='<h3>Vorgangsdetails</h3><p>Im TV-Modus verborgen.</p>';return}
  if(!g){$('.occ-detail').innerHTML='<h3>Vorgangsdetails</h3><p>Wähle einen protokollierten Vorgang.</p>';return}
  const e=g.last,first=g.first,caseLink=[...g.events].reverse().find(legalCase)
  const tabs={flow:'Ablauf',data:'Daten',rules:'Regeln & Logik',history:'Historie'}
  const head='<div class="occ-section-head"><h3>Vorgangsdetails</h3>'+chip(g.state)+'</div><h4>'+h(g.title+(e.code?' · '+e.code:''))+'</h4><p>'+h(occLabel656(e))+'</p>'+
   dl([['Quelle',e.source],['Ausführender',e.person],['Erster erfasster Schritt',occTime656(first.ts)],['Letztes Ereignis',occTime656(e.ts)],['Vorgang',e.mode==='pilot'?'Pilot (geschützt)':e.code||'Nicht zugeordnet'],['Laufzeit',g.measured!==null?occDuration656(g.measured):runningElapsed(g)!==null?'Seit Start (Abruf): '+occDuration656(runningElapsed(g)):'Nicht gemessen'],['Aktueller erfasster Schritt',occLabel656(e)]])+
   '<div class="occ-detail-tabs" role="group" aria-label="Vorgangsdetails">'+Object.entries(tabs).map(([k,v])=>B('tab',v,k,tab===k?'sel':'')).join('')+'</div>'
  let body=''
  if(tab==='flow'||tab==='history'){
   const events=tab==='history'?g.events.slice().reverse():g.events
   body='<h4>'+ (tab==='history'?'Protokollierte Historie':'Chronologischer Ablauf')+'</h4><div class="occ-timeline">'+events.map(x=>'<div><time>'+h(occTime656(x.ts))+'</time><b>'+h(occLabel656(x))+'</b>'+chip(occState656(x,!play))+'<small>'+h(x.source||'')+'</small></div>').join('')+'</div>'
  }else if(tab==='data'){
   const pairs=safeDetails(e,!play)
   body='<h4>Erfasste Ein- und Ausgabedaten</h4>'+(pairs.length?dl(pairs.map(([k,v])=>[occField656[k],v])):'<p>Dieses Journal enthält keine freigegebenen Detailfelder.</p>')+'<p class="occ-muted">Nur freigegebene Metadaten; keine Nachrichteninhalte, Schlüssel oder Dokumente.</p>'
  }else{
   const relevant=new Set(['rule','rule_id','trigger','effect','workflow_id','revision','priority','action','phase','next_at','rule_key','enabled','old_enabled','new_enabled'])
   const pairs=safeDetails(e,!play).filter(([k])=>relevant.has(k))
   body='<h4>Auslöser und belegte Regelangaben</h4>'+(pairs.length?dl(pairs.map(([k,v])=>[occField656[k],v])):'<p>Das Ereignisjournal enthält keine Regeldefinition oder nicht protokollierte Zwischenschritte.</p>')+
    (e.area==='auto'&&!stale&&!play?B('workflow','Workflow-Zentrale öffnen','','primary'):'')
  }
  const next=(!play&&e.detail?.next_at)?occTime656(e.detail.next_at):(!play&&e.detail?.due)?'Fällig: '+e.detail.due:'Nicht protokolliert'
  $('.occ-detail').innerHTML=head+body+'<div class="occ-result">'+dl([['Letzte belegte Aktion',occLabel656(e)],['Nächste Aktion / Frist',next],['Fehlerursache',g.state==='error'?e.detail?.error_code||e.detail?.http_status||e.detail?.outcome||'Nur Fehlerstatus erfasst':'–']])+'</div>'+
   (caseLink?B('case','Auftragsakte öffnen',caseLink.job,'primary'):'')+(!stale&&!play&&e.area==='auto'&&tab!=='rules'?B('workflow','Workflow-Zentrale öffnen','','primary'):'')
 }
 function renderSources(){
  const p=tv?[]:externalSources
  const details=p.length?p.map(x=>'<div class="occ-source"><b>'+h(x.source)+'</b><span>'+h(occSourceStates656[x.state]||x.state)+'</span><small>'+h(x.detail)+'</small></div>').join(''):'<p>'+h(externalError||'Externe Providerüberwachung wird geprüft.')+'</p>'
  const coverage='<p>ERP-Journale, Workflow-R350/R640, Finanz-/Postjournal, Einstellungen, Personal, Import, Recherche, Sicherheitsnachweise und Supabase-Zeitpläne. Keine Erfassung einzelner Tastatureingaben, nicht protokollierter KI-Schritte oder aller Datenbankabfragen.</p>'
  const svc=tv?'':(data?.services||[]).map(x=>'<div class="occ-source"><b>'+h(x.jobname)+'</b><span>'+h(x.active?'Aktiv':'Pausiert')+'</span><small>Letzter Lauf: '+h(x.status||'Nicht erfasst')+' · '+h(occTime656(x.start_time))+'</small></div>').join('')
  $('.occ-sources').innerHTML='<h3>Datenquellen & Abdeckung</h3>'+coverage+(tv?'':details+(externalAt?'<small>Externe Abfrage: '+h(occTime656(externalAt))+' · alle 180 Sekunden, kein Live-Stream.</small>':'')+'<details><summary>Supabase-Zeitpläne ('+(data?.services?.length??0)+')</summary>'+svc+'</details><p>Externe Deployment-Details nur bei verbundener Quelle; Vercel/Render ohne API-Konfiguration nicht überwacht.</p>')
 }
 function draw(){
  if(closed||!box.isConnected)return
  const focus=box.contains(document.activeElement)?document.activeElement:null,key=focus?.dataset.occ,value=focus?.dataset.value
  const rows=activeData().sort((a,b)=>Date.parse(b.ts)-Date.parse(a.ts)||String(b.id).localeCompare(String(a.id)))
  const gs=occGroup656(rows,!play).sort((a,b)=>{const weight=x=>x.state==='running'?0:x.state==='error'||x.state==='warning'?1:x.state==='waiting'?2:x.area==='system'?4:3;return weight(a)-weight(b)||Date.parse(b.last.ts)-Date.parse(a.last.ts)})
  if(!selected||!gs.some(g=>g.key===selected))selected=gs[0]?.key||''
  buildSummary(gs)
  $('.occ-trace-count').textContent=gs.length+' Spuren'
  $('.occ-event-count').textContent=rows.length+' Ereignisse'
  $('.occ-traces').innerHTML=gs.length?gs.slice(0,rowsMax).map(traceCard).join('')+(gs.length>rowsMax&&!tv?B('more-traces','Weitere Vorgänge anzeigen'):''):'<p class="occ-empty">'+(data?'Keine erfassten Ereignisse für diese Auswahl.':'Noch keine bestätigten Daten.')+'</p>'
  $('.occ-table').innerHTML=rows.length?'<div class="occ-table-scroll"><table><thead><tr><th>Zeit</th><th>Bereich</th><th>Ereignis</th><th>Vorgang</th><th>Status</th></tr></thead><tbody>'+
   rows.slice(0,tv?8:logMax).map(e=>'<tr class="'+(anim&&fresh.has(e.id)?'pulse':'')+'"><td>'+h(occTime656(e.ts))+'</td><td>'+h(occAreas656[e.area]||e.area)+'</td><td>'+ (tv?'<b>'+h(occLabel656(e))+'</b>':B('log',occLabel656(e),e.trace||e.id,'occ-link'))+'<small>'+h(e.source||'')+'</small></td><td>'+h(tv?'–':e.mode==='pilot'?'Pilot':e.code||'–')+'</td><td>'+chip(occState656(e,!play))+'</td></tr>').join('')+'</tbody></table></div>'+(rows.length>logMax&&!tv?B('more-log','Weitere Ereignisse anzeigen'):''):'<p class="occ-empty">Keine Ereignisse.</p>'
  showDetail(gs.find(g=>g.key===selected));renderSources()
  if(key&&!focus.isConnected)[...box.querySelectorAll('[data-occ]')].find(x=>x.dataset.occ===key&&x.dataset.value===value)?.focus({preventScroll:true})
  fresh.clear()
 }
 function remember(events){
  const initial=seen.size===0
  for(const x of events){const sig=(x.state||'')+'|'+(x.label||'')+'|'+(x.detail?.item_state||'')+'|'+(x.detail?.action_state||'')+'|'+(x.detail?.progress??'')+'|'+(x.detail?.total??'')
   if(!initial&&!play&&!stale&&seen.get(x.id)!==sig&&(!seen.has(x.id)?Date.now()-Date.parse(x.ts)<180000:true))fresh.add(x.id)
   seen.set(x.id,sig)}
  if(seen.size>5000)seen=new Map([...seen].slice(-3000))
 }
 function repopulatePeople(){
  const s=$('#occ-person'),selectedPerson=s.value,people=[...new Set(all().map(e=>e.person).filter(Boolean))].sort()
  s.innerHTML=opts(Object.fromEntries(people.map(x=>[x,x])),'Alle');if(people.includes(selectedPerson))s.value=selectedPerson
 }
 function update(d){if(!d.unchanged){remember(d.events);data=d;repopulatePeople()}else if(data)data={...data,server:d.server};stale=false;draw()}
 async function provider(){
  if(closed||providerPending||document.hidden||!owner350()||ownerIdleExpired()||!data)return
  providerPending=true;providerAbort=new AbortController();const timeout=setTimeout(()=>providerAbort?.abort(),18000)
  try{
   const r=await fetch(base+'/functions/v1/gw-occ656',{method:'POST',headers:{apikey:cfg.publishableKey,Authorization:'Bearer '+token,'Content-Type':'application/json'},body:'{}',signal:providerAbort.signal,cache:'no-store',redirect:'error'})
   if(closed||!owner350())return
   if(!r.ok)throw Error('Externe Abfrage nicht bestätigt (HTTP '+r.status+')')
   const d=await r.json();if(!Array.isArray(d.events)||!Array.isArray(d.sources)||!Number.isFinite(Date.parse(d.server)))throw Error('Externe Antwort unvollständig')
   if(closed||!owner350())return
   const events=d.events.filter(x=>x&&x.mode==='external'&&typeof x.id==='string'&&typeof x.trace==='string'&&Number.isFinite(Date.parse(x.ts))).slice(0,200).map(x=>({...x,trace:x.detail?.run?'ci/'+x.source+'/'+x.detail.run:x.detail?.deploy?'deploy/'+x.source+'/'+x.detail.deploy:x.trace}))
   // On the first provider snapshot, do not animate historical commits.
   if(externalAt)remember(events);else for(const x of events)seen.set(x.id,(x.state||'')+'|'+(x.label||'')+'|||'+(x.detail?.progress??'')+'|'+(x.detail?.total??''))
   external=events;externalSources=d.sources.slice(0,10);externalAt=d.server;externalError='';repopulatePeople();draw()
  }catch(e){if(!closed){externalError=e?.name==='AbortError'?'Externe Abfrage unterbrochen':'Externe Überwachung nicht bestätigt';externalSources=[{source:'GitHub / Render / Vercel',state:'unavailable',detail:externalError}];external=[];draw()}}
  finally{clearTimeout(timeout);providerPending=false}
 }
 function state(k,t){const before=stale;stale=k==='offline'||k==='hidden';status.dataset.state=k;status.textContent=({push:'Live verbunden',poll:'Abgleich alle 5 s',hidden:'Pausiert',offline:'ERP-Verbindung gestört'})[k]||k;if(t)status.textContent+=' · '+occTime656(t);if(before!==stale)draw();if(!stale&&!externalAt&&!providerPending&&!externalError)void provider()}
 function stopPlay(){playing=false;clearTimeout(playTimer)}
 function replayControls(){
  const wrap=$('.occ-replay');wrap.hidden=!play
  wrap.innerHTML=play?'<span>Historisch · '+playPos+' / '+play.length+'</span>'+B('play-pause',playing?'Pause':'Weiter')+B('play-next','Einzelschritt')+B('play-end','Zurück zu Live'):''
  for(const x of box.querySelectorAll('.occ-filters input,.occ-filters select'))x.disabled=!!play
 }
 function nextPlay(){clearTimeout(playTimer);if(!play||closed)return;if(playPos<play.length){fresh.add(play[playPos++].id);draw()}if(playPos===play.length)stopPlay();replayControls();if(playing)playTimer=setTimeout(nextPlay,800)}
 function clearPlay(){stopPlay();play=null;playPos=0;replayControls()}
 function close(){if(closed)return;closed=true;stopPlay();clearInterval(providerTimer);providerAbort?.abort();transport?.close();observer?.disconnect();document.removeEventListener('visibilitychange',visibility);data=null;external=[];seen.clear();box.replaceChildren();if(box.isConnected)box.remove()}
 function visibility(){if(document.hidden)providerAbort?.abort();else if(!closed&&data)void provider()}
 box.onclose=close
 box.oncancel=e=>{e.preventDefault();close()}
 function change(){if(play)return;for(const x of box.querySelectorAll('.occ-date'))x.hidden=$('#occ-hours').value!=='custom';rowsMax=30;logMax=50;draw()}
 box.addEventListener('input',e=>{if(e.target.closest('.occ-filters'))change()})
 box.addEventListener('change',e=>{if(e.target.closest('.occ-filters'))change()})
 box.onclick=e=>{
  const b=e.target.closest('[data-occ]');if(!b||closed||!owner350())return
  const {occ:k,value:v}=b.dataset
  if(k==='close')return close()
  if(k==='classic'){close();return startClassic520()}
  if(k==='nav'&&!tv){const target=navItems[Number(v)];if(target?.isConnected){close();target.click()}return}
  if(k==='reload'){transport.refresh();if(!externalAt||Date.now()-Date.parse(externalAt)>=180000)void provider();return}
  if(k==='fullscreen'){if(document.fullscreenElement)void document.exitFullscreen().catch(()=>{});else if(box.requestFullscreen)void box.requestFullscreen().catch(()=>{box.classList.toggle('occ-full')});else box.classList.toggle('occ-full');return}
  if(k==='tv'){tv=!tv;clearPlay();selected='';box.classList.toggle('occ-tv',tv);b.textContent=tv?'TV beenden':'TV-Modus';draw();return}
  if(k==='animation'){anim=!anim;box.classList.toggle('occ-no-motion',!anim);b.textContent=anim?'Animation aus':'Animation an';return}
  if(k==='trace'||k==='log'){if(tv)return;selected=v;tab='flow';draw();if(k==='log'&&innerWidth<900)$('.occ-detail').scrollIntoView({block:'start'});return}
  if(k==='tab'){tab=v;draw();return}
  if(k==='more-traces'){rowsMax+=30;draw();return}
  if(k==='more-log'){logMax+=50;draw();return}
  if(k==='reset'){clearPlay();$('#occ-area').value='';$('#occ-hours').value='0.25';$('#occ-person').value='';$('#occ-status').value='';$('#occ-q').value='';change();return}
  if(k==='case'&&!tv&&!stale&&!play&&all().some(x=>legalCase(x)&&x.job===v)){
   close();const target=document.createElement('button');target.hidden=true;target.dataset.action='ops_case';target.dataset.id=v;document.body.append(target);target.click();target.remove();return
  }
  if(k==='workflow'&&!stale&&!play&&!tv){close();return start350('home')}
  if(k==='export'&&!tv&&!stale){const blob=new Blob([occCSV656(activeData())],{type:'text/csv;charset=utf-8'}),url=URL.createObjectURL(blob),a=document.createElement('a');a.href=url;a.download='Gewerkora-Live-Ereignisse.csv';document.body.append(a);a.click();a.remove();setTimeout(()=>URL.revokeObjectURL(url),2000);return}
  if(k==='replay'&&!tv&&!stale){const list=activeData().sort((a,b)=>Date.parse(a.ts)-Date.parse(b.ts)||String(a.id).localeCompare(String(b.id)));if(!list.length){$('.occ-data-status').textContent='Keine Ereignisse für die Wiedergabe.';return}play=list;playPos=0;playing=true;selected='';replayControls();nextPlay();return}
  if(k==='play-pause'){if(playing)stopPlay();else {if(playPos===play?.length)playPos=0;playing=true;nextPlay()}replayControls();return}
  if(k==='play-next'){stopPlay();nextPlay();return}
  if(k==='play-end'){clearPlay();draw();return}
 }
 box.classList.toggle('occ-no-motion',!anim)
 observer=new MutationObserver(()=>{if(!box.isConnected)close()});observer.observe(document.body,{childList:true})
 document.addEventListener('visibilitychange',visibility)
 providerTimer=setInterval(()=>{if(data&&!stale)void provider()},180000)
 draw()
 transport=stream520(box,()=>!closed&&profile===user&&owner350(),update,state,()=>{
  data=null;external=[];stopPlay();providerAbort?.abort();clearInterval(providerTimer);closed=true
  observer?.disconnect();document.removeEventListener('visibilitychange',visibility);box.replaceChildren()
  const msg=document.createElement('p');msg.textContent='Sitzung gesperrt. Bitte erneut als Inhaber anmelden.';const ok=document.createElement('button');ok.textContent='Schließen';ok.onclick=()=>box.remove();box.append(msg,ok)
 },{rpc:'gw_occ656',pushInterval:5000})
}
