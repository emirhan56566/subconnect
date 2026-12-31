const areas520={intake:'Anfragen',order:'Aufträge',process:'Bearbeitung',bid:'Vergabe',file:'Dokumente',mail:'Post',team:'Team',auto:'Workflows',money:'Finanzen',alert:'Hinweise'}
const ops520={inquiry:'Anfrage eingegangen',pilot:'Pilotanfrage eingegangen',order:'Auftrag angelegt',backfill:'Nummer nachgetragen',confirm:'Prozessschritt bestätigt',reopen:'Schritt wieder geöffnet',assign:'Zuständigkeit vergeben',write:'Akte bearbeitet',decide:'Entscheidung hinterlegt',task:'Aufgabe erstellt',done:'Aufgabe erledigt',lot:'Los angelegt',workflow:'Workflow ausgeführt',reply:'Antwort seit 48 h offen',new:'Anfrage seit 24 h offen',deadline:'Frist bis morgen',uploaded:'Datei hochgeladen',reviewed:'Datei geprüft'}
const cash520={new:'Rechnung angelegt',replace:'Ersatzrechnung',save:'Rechnung bearbeitet',submit:'Zur Prüfung eingereicht',withdraw:'Prüfung zurückgezogen',reject:'Rechnung zurückgewiesen',approve:'Rechnung freigegeben',send:'Versand simuliert',discard:'Entwurf verworfen',cancel:'Rechnung storniert',credit:'Gutschrift erstellt',pay:'Zahlung erfasst',refund:'Erstattung erfasst',dispute:'Klärungsstatus geändert',extend:'Frist verlängert',remind:'Mahnung erstellt',commission:'Provision geprüft',settle:'Abrechnung geprüft',stage:'Abschluss vorbereitet',finish:'Abschluss bestätigt',import:'Beleg übernommen'}
function title520(x){
 const labels=x.area==='money'?cash520:x.area==='auto'&&x.op!=='workflow'?events350:ops520
 return Object.hasOwn(labels,x.op)?labels[x.op]:x.area==='mail'?x.op:areas520[x.area]+' aktualisiert'
}
const launch520=()=>owner350()?'<button type="button" class="alt" data-start520 aria-haspopup="dialog">Gewerkora Live</button>':''
function side520(){
 const b=document.createElement('button')
 b.type='button';b.className='gw-side-link';b.dataset.start520='';b.setAttribute('aria-haspopup','dialog')
 b.innerHTML=f141Icon('home')+'<span class="gw-side-label">Gewerkora Live</span>'
 return b
}
let route520=['/live.html','/r656-online.html','/r520-online.html'].includes(location.pathname)
function landing520(){if(route520&&owner350()){route520=false;queueMicrotask(location.pathname==='/r520-online.html'?startClassic520:start520)}}
document.addEventListener('click',e=>{
 const b=e.target.closest('[data-start520]')
 if(!b||!owner350())return
 if(gwSidebarMobileOpen){gwSidebarMobileOpen=false;gwSidebarSync()}
 b.closest('details')?.removeAttribute('open')
 start520()
})
function start520(){return startOcc656()}
function startClassic520(){
 if(!owner350()||document.getElementById('live520'))return
 const user=profile,box=document.createElement('dialog'),h=h430
 const btn=(k,s,v='',on=false)=>'<button type="button" data-l="'+k+'" data-v="'+h(v)+'" class="'+(on?'sel':'')+'">'+h(s)+'</button>'
 const opts=o=>Object.entries(o).map(([v,s])=>'<option value="'+h(v)+'">'+h(s)+'</option>').join('')
 const pages={home:'Leitstand',map:'Deutschlandkarte',team:'Team & Workflows',money:'Finanzen',alarm:'Störungen',log:'Protokoll'}
 const date=new Intl.DateTimeFormat('de-DE',{timeZone:'Europe/Berlin',day:'2-digit',month:'2-digit',hour:'2-digit',minute:'2-digit',second:'2-digit'})
 const when=x=>x?date.format(new Date(x)):'–'
 const euros=c=>(c/100).toLocaleString('de-DE',{style:'currency',currency:'EUR'})
 const group=(arr,fn)=>Map.groupBy?Map.groupBy(arr,fn):arr.reduce((m,x)=>{const k=fn(x);if(!m.has(k))m.set(k,[]);m.get(k).push(x);return m},new Map())
 const total=xs=>xs.reduce((s,x)=>s+(x.cents||0),0)
 const unique=xs=>new Set(xs.map(x=>x.track).filter(Boolean)).size
 const $=s=>box.querySelector(s)
 box.id='live520';box.setAttribute('aria-label','Gewerkora Live')
 box.innerHTML='<header><div><small>GEWERKORA &nbsp; / &nbsp; R520 &nbsp; · &nbsp; TESTBETRIEB</small><h2>Gewerkora Live</h2></div><output role="status">Verbindung wird geprüft …</output><div class="tools">'+btn('reload','Aktualisieren')+btn('tv','TV-Modus')+btn('close','Schließen')+'</div></header>'+
 '<div class="scroll"><nav aria-label="Live-Ansichten"></nav><div class="tools filters"><select aria-label="Zeitraum" id="span520">'+opts({all:'7 Tage','24h':'24 Stunden','1h':'Letzte Stunde','15m':'15 Minuten'})+'</select><select id="mode520" aria-label="Quelle">'+opts({all:'Alle Quellen',pilot:'Pilotbetrieb',test:'Testvorgänge'})+'</select><select id="area520" aria-label="Station">'+opts({all:'Alle Stationen',...areas520})+'</select><input id="q520" type="search" placeholder="Akte, Person, Ereignis" aria-label="Aktivitäten suchen">'+btn('reset','Zurücksetzen')+'</div><div class="tools replay"></div><div class="context"></div><main></main></div>'
 document.body.append(box);box.showModal()
 const main=$('main'),status=$('output')
 let data=null,now=0,page='home',tv=false,zone='',person='',count=40,play=null,step=0,running=false,speed=1600,playTimer,closed=false,transport,stale=true,last='',fresh=new Set()
 const all=()=>data?.events||[]
 function filtered(){
  if(tv)return all()
  const span={all:168,'24h':24,'1h':1,'15m':.25}[$('#span520').value]
  const mode=$('#mode520').value,area=$('#area520').value,q=$('#q520').value.trim().toLocaleLowerCase('de')
  return all().filter(x=>now-Date.parse(x.ts)<=span*3600000&&(area==='all'||area===x.area)&&(mode==='all'||mode===x.mode)&&
  (!q||[x.code,x.person,title520(x),areas520[x.area],x.category==='sos'?'SOS':''].join(' ').toLocaleLowerCase('de').includes(q)))
 }
 function reset(){
  for(const s of box.querySelectorAll('.filters select'))s.value='all'
  $('#q520').value='';zone='';person='';count=40
 }
 function showPage(k){
  page=k;zone='';person='';count=40
  $('nav').innerHTML=Object.entries(pages).map(([v,s])=>btn('page',s,v,v===page)).join('')
 }
 const block=(t,s,c='')=>'<section class="'+c+'"><h3>'+h(t)+'</h3>'+s+'</section>'
 const hint=s=>'<p class="hint">'+h(s)+'</p>'
 const chip=x=>'<em class="'+x.mode+'">'+(x.mode==='pilot'?'Pilot':'Test')+'</em>'
 const info=x=>[x.category==='sos'?'SOS':'',!tv&&x.code,!tv&&x.person].filter(Boolean).map(h).join(' · ')
 const glow=xs=>xs.some(x=>fresh.has(x.id))?' pulse':''
 function log(xs,n=count){
  return xs.length?'<div class="feed">'+xs.slice(0,n).map(x=>'<div class="entry'+glow([x])+(x.alarm?' bad':'')+'"><div><time>'+when(x.ts)+'</time> '+chip(x)+'<strong>'+h(title520(x))+'</strong><span>'+h(areas520[x.area])+(info(x)?' · '+info(x):'')+'</span></div>'+
  (tv?'':(x.cents!=null?'<b>'+h(euros(x.cents))+'</b>':'')+(x.job&&!play&&!stale?btn('case','Akte',x.job):''))+'</div>').join('')+'</div>'+(xs.length>n&&!tv?btn('more','Weitere '+Math.min(xs.length-n,40)+' anzeigen'):''):hint('Für diese Auswahl liegen keine Ereignisse vor.')
 }
 const stats=pairs=>'<div class="stats">'+pairs.map(([s,v])=>'<div><span>'+h(s)+'</span><b>'+h(v)+'</b></div>').join('')+'</div>'
 function flow(xs){
  const by=group(xs,x=>x.area)
  const node=k=>{
   const a=by.get(k)||[]
   return '<button data-l="station" data-v="'+k+'" class="node'+glow(a)+(a[0]?.alarm?' bad':'')+'" '+(tv||play?'disabled':'')+'><span>'+areas520[k]+'</span><b>'+a.length+'</b><small>'+(a.length?h(title520(a[0])):'Keine Aktivität')+'</small></button>'
  }
  const lane=(ks,name)=>'<div class="lane"><small>'+name+'</small><div>'+ks.map(node).join('')+'</div></div>'
  return '<div class="flow">'+lane(['intake','order','process','bid'],'Auftragsweg')+lane(['mail','team','file','money'],'Arbeit in den Akten')+lane(['auto','alert'],'Steuerung')+'</div>'
 }
 const position=x=>x.lat>=47&&x.lat<=55.2&&x.lon>=5.7&&x.lon<=15.2?[Math.round((x.lon-5.5)*32),Math.round((55.4-x.lat)*50)]:null
 function mapView(xs){
  const grouped=group(xs.filter(x=>x.track),x=>{const p=position(x);return p?p.map(n=>Math.round(n/26)).join('-'):'?'})
  let pins='',links=btn('zone','Alle Vorgänge','',!zone)
  for(const [k,v] of grouped){
   const p=position(v[0]),title=p?'Region um '+v[0].lat.toFixed(1)+'° N · '+v[0].lon.toFixed(1)+'° O':'Ohne PLZ-Treffer'
   if(p)pins+='<button type="button" data-l="zone" data-v="'+k+'" style="left:'+p[0]/3.2+'%;top:'+p[1]/4.3+'%" class="pin'+glow(v)+(zone===k?' sel':'')+'" aria-label="'+title+'">'+unique(v)+'</button>'
   links+=btn('zone',title+' · '+unique(v),k,zone===k)
  }
  const cities=[['Hamburg',10,53.55],['Berlin',13.4,52.52],['Köln',6.96,50.94],['Frankfurt',8.68,50.11],['München',11.58,48.14],['Dresden',13.74,51.05]]
  const names=cities.map(([label,lon,lat])=>'<text x="'+(lon-5.5)*32+'" y="'+(55.4-lat)*50+'" text-anchor="middle" fill="#bbd4e4" stroke="none" font-size="10">'+label+'</text>').join('')
  const map='<div class="geo"><svg viewBox="0 0 320 430" aria-label="Deutschland"><path d="'+germany520+'"/>'+names+'</svg>'+pins+'</div>'
  return block('Deutschland · '+unique(xs)+' Vorgänge',map+hint('Gruppierte PLZ-Mittelpunkte, auf 0,1° gerundet. Die Zahl steht für unterschiedliche Akten. Karte aus Natural Earth.')+'<div class="tools">'+links+'</div>')+block('Regionale Aktivitäten',log((zone?grouped.get(zone)||[]:xs).filter(x=>x.track)))
 }
 function people(xs){
  const team=xs.filter(x=>x.person&&x.person!=='Automatik')
  const rows=[...group(team,x=>x.person)].sort((a,b)=>b[1].length-a[1].length)
  const list=rows.map(([name,v])=>'<button class="meter '+(person===name?'sel':'')+glow(v)+'" data-l="person" data-v="'+h(name)+'">'+h(name)+' · '+v.length+'<i style="width:'+100*v.length/rows[0][1].length+'%"></i><small>'+h(title520(v[0]))+' · '+when(v[0].ts)+'</small></button>').join('')
  const auto=xs.filter(x=>x.area==='auto')
  return block('Protokollierte Aktionen',hint('Nach Anzeigename gruppiert. Die Einträge geben keine Auskunft über Anwesenheit oder Arbeitszeit.')+(list||hint('Keine zugeordneten Aktionen.'))+(person?btn('person','Alle Personen')+log(team.filter(x=>x.person===person)):''))+block('Automatisierungen',hint(play?'Historischer Ausschnitt':clockText())+(!play?btn('workflow','Workflows öffnen'):'')+log(auto))
 }
 function clockText(){return !data?.clock?'Zeitplan unbekannt':(data.clock.stopped?'Zeitplan angehalten':'Zeitplan aktiv')+' · Letzter Lauf '+when(data.clock.last)}
 function draw(){
  if(closed)return
  const focus=box.contains(document.activeElement)?document.activeElement:null
  const xs=play?play.slice(0,step).reverse():filtered(),alerts=xs.filter(x=>x.alarm),money=xs.filter(x=>x.area==='money')
  const orders=xs.filter(x=>x.op==='order').length,ins=xs.filter(x=>['pilot','inquiry'].includes(x.op)).length
  $('.context').textContent=(play?'Wiedergabe · '+step+' von '+play.length+' · '+when(xs[0]?.ts):xs.length+' Ereignisse · '+xs.filter(x=>x.mode==='pilot').length+' Pilot · '+xs.filter(x=>x.mode==='test').length+' Test · '+(tv?'7 Tage · Namen und Beträge ausgeblendet':'Zeitangaben für Berlin'))+(data?.limited?' · Nur die letzten 500 Ereignisse geladen':'')
  if(!data){main.innerHTML=hint('Noch keine bestätigten Daten.');return}
  let content
  if(page==='home'){
   content=stats([['Anfragen',ins],['Neue Aufträge',orders],['Workflow-Ereignisse',xs.filter(x=>x.area==='auto').length],['Warnereignisse',alerts.length]])+
   '<div class="split">'+block('Prozesslandschaft',flow(xs)+hint('Ereignisse pro Station. Nur neue oder wiedergegebene Vorgänge leuchten auf.'))+block(play?'Wiedergabe':'Letzte Aktivitäten',log(xs,tv?5:6))+'</div>'
  }else if(page==='map')content='<div class="split">'+mapView(xs)+'</div>'
  else if(page==='team')content='<div class="split">'+people(xs)+'</div>'
  else if(page==='money')content=stats([['Zahlungseingänge',euros(total(money.filter(x=>x.op==='pay')))],['Erstattungen',euros(-total(money.filter(x=>x.op==='refund'))||0)],['Saldo der Buchungen',euros(total(money))],['Stornierungen',money.filter(x=>x.op==='cancel').length]])+block('Finanzaktivitäten',hint('Simulierte Zahlungen und Erstattungen im gewählten Ausschnitt. Übernommene Altstände bleiben außen vor.')+log(money))
  else if(page==='alarm')content=block('Fehler, Fristen und Eskalationen',hint('Ereignisse können inzwischen bearbeitet sein. Aktuellen Stand in der Akte prüfen.')+(!play?hint(clockText())+btn('workflow','Workflow-Fehler prüfen'):'')+log(alerts))
  else content=block('Aktivitätsprotokoll',log(xs))
  main.innerHTML=content
  if(focus?.dataset.l&&!focus.isConnected)[...box.querySelectorAll('[data-l]')].find(x=>x.dataset.l===focus.dataset.l&&x.dataset.v===focus.dataset.v)?.focus({preventScroll:true})
  fresh.clear()
 }
 function controls(){
  $('.replay').innerHTML=play?btn('pause',running?'Pause':step===play.length?'Von vorn':'Weiter')+btn('advance','Einzelschritt')+btn('speed',1600/speed+'×')+btn('end','Zurück zu Live'):btn('play','Verlauf abspielen')
  for(const x of box.querySelectorAll('.filters input,.filters select,.filters button'))x.disabled=!!play
 }
 function stop(){running=false;clearTimeout(playTimer)}
 function end(){stop();play=null;step=0;controls()}
 function advance(){
  clearTimeout(playTimer)
  if(!play||closed||!box.isConnected)return
  if(step<play.length){fresh.add(play[step++].id);draw()}
  if(step===play.length){stop();controls()}
  else if(running)playTimer=setTimeout(advance,speed)
 }
 function exit(){closed=true;stop();transport?.close();box.remove()}
 box.onclose=exit
 box.oninput=e=>{if(e.target.closest('.filters')){zone='';person='';count=40;draw()}}
 box.onclick=e=>{
  const b=e.target.closest('[data-l]')
  if(!b||closed||!owner350())return
  const {l:k,v}=b.dataset
  if(k==='close')return exit()
  if(k==='reload')return transport.refresh()
  if(k==='page')showPage(v)
  if(k==='reset')reset()
  if(k==='more'){if(page==='home')showPage('log');else count+=40}
  if(k==='person')person=v
  if(k==='zone')zone=v
  if(k==='workflow'){exit();return start350(page==='alarm'?'errors':'home')}
  if(k==='case'&&!play&&!tv&&!stale&&all().some(x=>x.job===v)){
   exit()
   const target=document.createElement('button')
   target.hidden=true;target.dataset.action='ops_case';target.dataset.id=v;document.body.append(target);target.click();target.remove();return
  }
  if(k==='station'){$('#area520').value=v;showPage('log')}
  if(k==='tv'){
   end();tv=!tv;showPage('home');reset();box.classList.toggle('tv',tv)
   b.textContent=tv?'TV beenden':'TV-Modus';$('.scroll').scrollTop=0
  }
  if(k==='play'){
   const xs=filtered()
   if(!xs.length){$('.context').textContent='Keine Ereignisse für die Wiedergabe. Filter prüfen.';return}
   play=xs.reverse();step=0;running=true;showPage('home');controls();return advance()
  }
  if(k==='pause'){
   if(running)stop()
   else {if(step===play.length)step=0;running=true;advance()}
   controls();return
  }
  if(k==='advance'){stop();controls();return advance()}
  if(k==='speed'){speed=speed===400?1600:speed/2;controls();return}
  if(k==='end')end()
  draw()
 }
 function update(d){
  const before=filtered().length
  now=Date.parse(d.server)
  const prev=all()
  if(!d.unchanged){
   const seen=new Set(prev.map(x=>x.id))
   if(data&&!play&&!stale)for(const x of d.events)if(!seen.has(x.id)&&x.op!=='backfill'&&Date.parse(x.ts)>=now-60000)fresh.add(x.id)
   data=d
   if(play){
    const current=new Map(d.events.map(x=>[x.id,x]))
    if(play.some(x=>!current.has(x.id)))end()
    else play=play.map(x=>current.get(x.id))
   }
  }
  const redraw=stale||!d.unchanged||filtered().length!==before
  stale=false
  if(redraw)draw()
 }
 function state(k,time){
  if(time)last=when(time)
  if(k==='offline'||k==='hidden'){stale=true;stop();controls();draw()}
  status.dataset.state=k
  status.textContent=({push:'Live verbunden',poll:'Abgleich alle 5 s',hidden:'Pausiert',offline:'Verbindung gestört · erneuter Versuch'})[k]+(last?' · '+last:'')
 }
 showPage('home');controls();draw()
 transport=stream520(box,()=>!closed&&profile===user&&owner350(),update,state,()=>{
  stop();data=null;play=null;closed=true;box.replaceChildren()
  const msg=document.createElement('p');msg.textContent='Sitzung gesperrt. Bitte erneut als Inhaber anmelden.'
  const ok=document.createElement('button');ok.textContent='Schließen';ok.onclick=exit;box.append(msg,ok)
 })
}
