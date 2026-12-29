// Private originals, on-demand working copies. No document data in localStorage or QR links.
const kinds430={invoice:'Ausgangsrechnung',cancel:'Stornobeleg',credit:'Teilgutschrift',incoming:'Eingangsrechnung',xml:'E-Rechnung · XML',contract:'Vertrag',offer:'Angebot',proof:'Nachweis',file:'Unterlage',photo:'Arbeitsfoto'}
const tags430={fetch:'Ausgabe angefordert',qr:'QR-Link geöffnet',policy:'Frist geprüft',sealed:'Archiviert',resend:'Erneuter Versand simuliert',backup:'Sicherung angefordert',reused:'Datei wiederverwendet'}
const faults430={
 access:['Archivzugriff gesperrt.','Als Inhaber anmelden und die Sitzung bestätigen.'],
 pending:['Archivierung offen.','Im Belegarchiv „Ablage wiederholen“ wählen. Keine zweite Rechnung anlegen.'],
 integrity:['Prüfsumme stimmt nicht überein.','Ausgabe abgebrochen. Sicherung prüfen und Original abgleichen.'],
 input:['Angaben zur Datei prüfen.','Aktive interne Testakte, Titel und PDF, JPEG oder PNG bis 12 MiB auswählen.'],
 render:['PDF konnte nicht aufgebaut werden.','Logo und Positionen prüfen. Keine zweite Rechnung anlegen.'],
 worker:['Archivdienst nicht erreichbar.','Sitzung und Verbindung prüfen. Ablage wiederholen.'],
 commit:['Ablage noch nicht bestätigt.','Ablage wiederholen. Das Archiv prüft vorab auf vorhandene Dateien.'],
 existing:['Datei ist bereits in einer anderen Akte hinterlegt.','Im Archiv nach dem Original suchen.'],
 storage:['Privatspeicher nicht verfügbar.','Im Belegarchiv Ablage erneut prüfen. Keine neue Rechnung erstellen.'],
 resend:['Versand nicht möglich.','Nur zugestellte, weiterhin gültige Testrechnungen sind erneut versendbar.']
}
for(const [k,v] of Object.entries(faults430))gwFix('R430 '+k,...v)
const issue430=err=>gwFixes.get(err.message)?.join(' ')||'Vorgang nicht bestätigt. Belegstatus und Sitzung prüfen.'
const h430=s=>esc(String(s??''))
const size430=n=>Number(n)>=1048576?(n/1048576).toLocaleString('de-DE',{maximumFractionDigits:2})+' MiB':Math.ceil(n/1024)+' KiB'
const link430=(job='',title='Belegarchiv',bill='')=>owner350()?'<button type="button" class="alt" data-archive430="'+h430(job)+'" data-bill430="'+h430(bill)+'" aria-haspopup="dialog">'+h430(title)+'</button>':''
function side430(){
 const b=document.createElement('button')
 b.type='button';b.className='gw-side-link';b.dataset.archive430=''
 b.innerHTML=f141Icon('folder')+'<span class="gw-side-label">Belegarchiv</span>'
 return b
}
let loading430
async function loadPdf600(){
 if(!loading430)loading430=(async()=>{
  for(const name of ['pdfmake.min.js','vfs_fonts.js']){
   await new Promise((ok,no)=>{
    const x=document.createElement('script')
    x.onload=ok;x.onerror=()=>no(Error('R430 render'));x.src='/reader390/'+name;document.head.append(x)
   })
  }
 })().catch(e=>{loading430=null;throw e})
 await loading430
}
async function preview430(seed){
 await loadPdf600()
 return new Promise((ok,no)=>{
  const timer=setTimeout(()=>no(Error('R430 render')),18000)
  window.pdfMake.createPdf(layout430(seed)).getBlob(blob=>{clearTimeout(timer);ok(blob)})
 })
}
function assert430(s,who){
 if(!s||s!==token||who!==profile||!owner350())throw Error('R430 access')
}
async function request430(path,body,mime='application/json',binary=false){
 const who=profile
 assert430(token,who)
 await ownerSessionCheck()
 const s=token
 assert430(s,who)
 const r=await fetch(base+path,{method:'POST',headers:{apikey:cfg.publishableKey,Authorization:'Bearer '+s,'Content-Type':mime},body,cache:'no-store',signal:AbortSignal.timeout(45000)})
 assert430(s,who)
 if(!r.ok){
  const x=await r.json().catch(()=>({}))
  throw Error(gwFixes.has(x.message)?x.message:'R430 '+(Object.hasOwn(faults430,x.error)?x.error:[401,403].includes(r.status)?'access':'worker'))
 }
 if(binary){
  const data=new Uint8Array(await r.arrayBuffer()),digest=await gwFileHash(data)
  if(digest!==r.headers.get('x-gw-digest'))throw Error('R430 integrity')
  assert430(s,who)
  return {data,digest}
 }
 const x=await r.json()
 assert430(s,who)
 if(!x?.test_only)throw Error('R430 worker')
 return x
}
const rpc430=(op,p={})=>request430('/rest/v1/rpc/gw_vault430',JSON.stringify({op,p}))
const edge430=(op,id)=>request430('/functions/v1/gw-vault430?'+new URLSearchParams({op,id}),'{}','application/json',op!=='seal')
const list430=job=>rpc430('list',job?{job}:{})
const row430=(rows,id,evt)=>rows.find(x=>String(x.bill)===String(id)&&(evt?x.evt===evt:x.kind==='invoice'))
async function seal430(job,bill){
 const {rows}=await list430(job)
 if(!row430(rows,bill))throw Error('R430 pending')
 for(const v of rows)if(v.bill===bill&&!v.digest)await edge430('seal',v.id)
}
const name430=x=>{
 const ext=({'image/png':'png','image/jpeg':'jpg','application/xml':'xml'})[x.mime]||'pdf'
 return x.title.replace(/\.(pdf|jpg|jpeg|png|xml)$/i,'').replace(/[^\p{L}\p{N}._ -]/gu,'_').slice(0,151)+'.'+ext
}
async function get430(x,backup=false){
 const r=await edge430(backup?'backup':'fetch',x.id)
 if(x.digest&&x.digest!==r.digest)throw Error('R430 integrity')
 return new Blob([r.data],{type:x.mime})
}
async function fetchBill430(job,id,evt){
 const x=row430((await list430(job)).rows,id,evt)
 if(!x)throw Error('R430 pending')
 download400(await get430(x),name430(x))
}
async function chain430(el,t){
 const area=el.querySelector('[data-chain430]')
 if(!area)return
 try{
  const {rows,links}=await list430(t.job)
  const family=rows.filter(x=>x.bill)
  const pending=family.some(x=>x.bill===t.id&&!x.digest)
  area.innerHTML=(pending?'<p role="alert">Archivierung offen. Vor dem Testversand im Belegarchiv wiederholen.</p>':'')+
   family.map(x=>'<p class="chain430">'+h430(kinds430[x.kind]+' · '+x.title)+'<br>'+h430([x.replaces&&'Ersatz für '+x.replaces,x.kind==='invoice'?f100Labels[x.state]:'zu '+x.num,f100Money(x.cents)].filter(Boolean).join(' · '))+'</p>').join('')+
   links.filter(q=>q.replaces===t.num&&!q.num).map(q=>f100Btn('record','Ersatzentwurf öffnen',q.job+'|'+q.id,true)).join('')
 }catch(e){area.textContent=issue430(e)}
}
let backlog430=false
async function retryPending430(){
 if(backlog430||!owner350())return
 backlog430=true
 try{
  const {ids}=await rpc430('pending')
  for(const id of ids||[])await edge430('seal',id)
 }catch(e){
  const box=document.querySelector('[data-pending430]')
  if(box)box.textContent=issue430(e)
 }finally{backlog430=false}
}
function landing430(){
 const id=requested430||location.hash.match(/^#beleg=([0-9a-f-]{36})$/i)?.[1]
 if(!id||!owner350()||document.getElementById('vault430'))return
 requested430=null
 history.replaceState(null,'',location.pathname+location.search)
 queueMicrotask(()=>{if(owner350())open430('',null,id)})
}
document.addEventListener('click',e=>{
 const b=e.target.closest('[data-archive430]')
 if(!b||!owner350())return
 if(gwSidebarMobileOpen){gwSidebarMobileOpen=false;gwSidebarSync()}
 open430(b.dataset.archive430,Number(b.dataset.bill430)||null)
})
async function photo430(file){
 if(!['image/png','image/jpeg'].includes(file.type))throw Error('R430 input')
 const im=await createImageBitmap(file)
 try{
  if(im.width*im.height>28000000)throw Error('R430 input')
  const s=Math.min(1,1800/Math.max(im.width,im.height)),c=document.createElement('canvas')
  c.width=Math.round(im.width*s);c.height=Math.round(im.height*s)
  const g=c.getContext('2d');g.fillStyle='white';g.fillRect(0,0,c.width,c.height);g.drawImage(im,0,0,c.width,c.height)
  const b=await new Promise(ok=>c.toBlob(ok,'image/jpeg',.78))
  return b&&b.size<file.size?b:file
 }finally{im.close()}
}
async function upload430(form){
 const f=new FormData(form),job=f.get('job'),kind=f.get('kind'),original=f.get('file'),title=String(f.get('title')||original.name).trim()
 if(!job||!title||!original.size||original.size>12582912)throw Error('R430 input')
 const file=kind==='photo'?await photo430(original):original
 const digest=await gwFileHash(new Uint8Array(await file.arrayBuffer()))
 const check=await rpc430('check',{job,digest})
 if(check.same)return {id:check.same,duplicate:true,size:file.size}
 const x=await request430('/functions/v1/gw-vault430?'+new URLSearchParams({op:'upload',job,kind,title}),file,file.type)
 if(x.digest!==digest)throw Error('R430 integrity')
 return {...x,saved:original.size-file.size}
}
async function backup430(dir,state,progress){
 const unique=new Map()
 for(const x of state.rows){
  if(!x.digest)throw Error('R430 pending')
  unique.set(x.digest,x)
 }
 const folder=await dir.getDirectoryHandle('Gewerkora-'+Date.now(),{create:true})
 async function write(name,blob){
  const handle=await folder.getFileHandle(name,{create:true}),out=await handle.createWritable()
  await out.write(blob);await out.close()
  return handle.getFile()
 }
 let n=0
 for(const [key,x] of unique){
  const copy=await write(key+'.bin',await get430(x,true))
  if(await gwFileHash(new Uint8Array(await copy.arrayBuffer()))!==key)throw Error('R430 integrity')
  progress('Gesichert und geprüft · '+(++n)+' / '+unique.size)
 }
 await write('Verzeichnis.json',new Blob([JSON.stringify({version:430,created:new Date().toISOString(),rows:state.rows,links:state.links},null,2)]))
 return n
}
async function verify430(files,rows){
 const copies=new Map()
 const manifest=files.find(f=>f.name==='Verzeichnis.json')
 if(!manifest||manifest.size>12000000)throw Error('R430 integrity')
 const index=JSON.parse(await manifest.text())
 if(index.version!==430||!Array.isArray(index.rows)||!index.rows.length)throw Error('R430 integrity')
 for(const x of index.rows){
  const live=rows.find(v=>v.id===x.id)
  if(!live||!live.digest||live.digest!==x.digest)throw Error('R430 integrity')
  if(!copies.has(x.digest)){
   const f=files.find(f=>f.name===x.digest+'.bin')
   if(!f||await gwFileHash(new Uint8Array(await f.arrayBuffer()))!==x.digest)throw Error('R430 integrity')
   copies.set(x.digest,f)
  }
 }
 return copies
}

function open430(job='',bill=null,qr=''){
 if(!owner350()||document.getElementById('vault430'))return
 const dlg=document.createElement('dialog'),who=profile,s=token
 const btn=(k,v,id='')=>'<button type="button" class="alt" data-a430="'+k+'" data-i430="'+h430(id)+'">'+h430(v)+'</button>'
 const bar=html=>'<div class="bar430">'+html+'</div>'
 const opts=map=>Object.entries(map).map(([v,n])=>'<option value="'+h430(v)+'">'+h430(n)+'</option>').join('')
 const chosen=(x)=>x.id===qr||bill&&x.bill===bill&&x.kind==='invoice'
 dlg.id='vault430';dlg.setAttribute('aria-labelledby','title430')
 dlg.innerHTML='<header>'+bar('<div><small>GEWERKORA &nbsp; / &nbsp; R620 &nbsp; · &nbsp; TESTBETRIEB</small><h2 id="title430">Belegarchiv</h2></div>'+btn('close','Schließen'))+
 '<nav>'+btn('docs','Belege')+btn('add','+ Original ablegen')+btn('capacity','Speicher')+btn('backup','Sicherung')+btn('log','Protokoll')+'</nav></header><output role="status" aria-live="polite"></output><main></main>'
 document.body.append(dlg);dlg.showModal()
 const $=q=>dlg.querySelector(q),main=$('main'),status=$('output')
 let state,tab='docs',detail=null,filter='all',query='',copies=new Map(),busy=false
 const safe=()=>{assert430(s,who);if(!dlg.isConnected)throw Error('R430 access')}
 const info=(message,bad=false)=>{status.textContent=message;status.classList.toggle('bad430',bad)}
 const jobs=()=>Object.fromEntries(state.jobs.map(j=>[j.id,j.title]))
 const find=id=>state.rows.find(x=>x.id===id)
 const dest=x=>jobs()[x.job]||x.customer||(x.job?'Auftragsakte':'Rechnungseingang')
 const label=x=>x.kind==='invoice'&&x.state==='cancelled'?'Storniert':kinds430[x.kind]
 const verified=x=>x.digest?'Archiviert':'Ablage offen'
 const refresh=async()=>{const r=await list430();safe();state=r}
 const marker=x=>'<span class="tag430 '+(x.kind==='cancel'||x.kind==='invoice'&&x.state==='cancelled'?'red430':!x.digest?'amber430':'')+'">'+h430(label(x))+'</span>'
 async function run(fn){
  if(busy)return
  busy=true;dlg.setAttribute('aria-busy','true');info('Bitte warten …')
  try{safe();await fn();if(status.textContent==='Bitte warten …')info('')}
  catch(e){if(e.name==='AbortError')info('Abgebrochen.');else info(issue430(e),true)}
  finally{busy=false;dlg.removeAttribute('aria-busy')}
 }
 const card=x=>'<article>'+bar(marker(x)+'<small>'+h430(dateTime350(x.created))+'</small>')+
  '<h3>'+h430(x.title)+'</h3><p>'+h430([x.customer,dest(x),x.kind!=='invoice'&&x.num&&'zu '+x.num,x.kind==='invoice'&&x.replaces&&'Ersatz für '+x.replaces].filter(Boolean).filter((v,i,a)=>a.indexOf(v)===i).join(' · '))+'</p>'+
  '<p>'+h430([x.cents!=null&&f100Money(x.cents),x.digest?size430(x.size_bytes):'Ablage offen',x.hold&&'Aufbewahrung gesperrt',x.review_on&&'Prüfen am '+gwCaseDate(x.review_on)].filter(Boolean).join(' · '))+'</p>'+
  bar(btn('detail','Details & QR',x.id)+(x.digest?btn('download','Original laden',x.id):btn('retry','Ablage wiederholen',x.id)))+'</article>'
 function update(){
  const q=query.toLocaleLowerCase('de')
  const rows=state.rows.filter(x=>(!job||job===x.job)&&(filter==='all'||filter===x.kind||filter==='cancelled'&&x.kind==='invoice'&&x.state==='cancelled'||
   filter==='corrections'&&x.replaces&&x.kind==='invoice'||filter==='pending'&&!x.digest||filter==='due'&&x.review_on&&x.review_on<=berlinDate())&&
   [x.title,x.num,x.replaces,x.customer,dest(x),label(x)].join(' ').toLocaleLowerCase('de').includes(q))
  $('[data-n430]').textContent=rows.length+' Treffer'
  $('[data-cards430]').innerHTML=rows.map(card).join('')||'<p>Keine passenden Belege.</p>'
 }
 async function show(x){
  if(!x)throw Error('R430 access')
  detail=x.id
  const related=state.rows.filter(z=>x.bill&&x.job===z.job&&z.bill&&z.id!==x.id)
  const draft=state.links.find(q=>q.replaces===x.num&&!q.num)
  const current=x.kind==='invoice'&&x.state==='cancelled'
  main.innerHTML=bar(btn('docs','← Alle Belege')+marker(x))+'<h3>'+h430(x.title)+'</h3>'+
   (current?'<p class="warning430">Diese Rechnung wurde storniert. Das Original bleibt unverändert. Die zugehörigen Belege stehen unten.</p>':'')+
   '<div class="hero430"><div><p>'+h430([verified(x),x.kind==='invoice'&&f100Labels[x.state],x.num&&x.kind!=='invoice'&&'Bezug '+x.num,x.replaces&&'Ersatz für '+x.replaces,x.cents!=null&&f100Money(x.cents),x.customer,dest(x)].filter(Boolean).join(' · '))+'</p>'+
   '<small>'+h430(dateTime350(x.created))+' · '+(x.digest?size430(x.size_bytes)+' · SHA-256<br>'+h430(x.digest):'Archivierung offen')+'</small>'+
   bar((x.digest?btn('download','Original herunterladen',x.id):btn('retry','Ablage wiederholen',x.id))+
    (x.bill?btn('bill','Rechnung öffnen',x.bill):'')+(x.kind==='invoice'&&x.state==='sent'?btn('resend','Erneuten Versand simulieren',x.id):'')+
    (draft?btn('bill','Ersatzentwurf öffnen',draft.id):'')+(copies.has(x.digest)?btn('recover','Aus Sicherung laden',x.id):''))+
   '</div><div class="qr430"><div data-qr430></div><small>Interner QR-Code · Anmeldung erforderlich</small></div></div>'+
   '<details><summary>Aufbewahrung & Prüftermin</summary><form data-form430="policy"><p>Es gibt keine automatische Löschung. Die Sperre kennzeichnet Fälle, die weiter aufzubewahren sind.</p>'+
    '<label>Erneut prüfen am<input required type="date" name="review" min="'+berlinDate()+'" value="'+h430(x.review_on||berlinDate())+'"></label><label>Grund<input required name="note" minlength="3" maxlength="300"></label>'+
    '<label><input type="checkbox" name="hold" '+(x.hold?'checked':'')+'> Aufbewahrung sperren</label><button>Prüfung speichern</button></form></details>'+
   (related.length?'<h3>Belege desselben Auftrags</h3><div class="cards430">'+related.map(card).join('')+'</div>':'')
  dlg.scrollTop=0
  const qrModule=await import('/reader390/qrcode.mjs')
  safe()
  const code=qrModule.default(0,'M')
  code.addData('https://gewerkora.com/erp.html#beleg='+x.id);code.make()
  $('[data-qr430]').innerHTML=code.createSvgTag({cellSize:4,scalable:true,alt:'Zum Beleg'})
 }
 function capacity(){
  const t=state.stats,used=Number(t.used),recent=Number(t.recent),unique=new Map(),byType={},byJob={}
  for(const x of state.rows)if(x.digest){
   if(!unique.has(x.digest)){unique.set(x.digest,true);byType[x.kind]=(byType[x.kind]||0)+x.size_bytes}
   if(x.job)byJob[x.job]=(byJob[x.job]||0)+x.size_bytes
  }
  const stat=(l,v)=>'<article><small>'+l+'</small><h3>'+v+'</h3></article>'
  const total=Object.values(byJob),mean=total.length?total.reduce((a,b)=>a+b,0)/total.length:0
  const bars=Object.entries(byType).sort((a,b)=>b[1]-a[1]).map(([k,v])=>'<p>'+kinds430[k]+' · '+size430(v)+'</p><progress value="'+v+'" max="'+Math.max(1,used)+'"></progress>').join('')
  main.innerHTML='<h3>Speicher der archivierten Belege</h3><div class="cards430">'+stat('Eindeutige Dateien',t.count)+stat('Belegte Datenmenge',size430(used))+stat('Durch Verknüpfungen gespart',size430(t.avoided))+stat('Durchschnitt je belegter Akte',total.length?size430(mean):'–')+'</div>'+
   '<p>Nur erfasste Originale. Datenbank, Scan-Texte, Vorschaubilder und Sicherungen sind nicht einberechnet. Das Ziel von 5–10 MB je vollständigem Auftrag lässt sich daraus allein noch nicht ableiten.</p>'+
   '<article><label>Planungsgrenze in MiB für diesen Aufruf<input name="budget430" min="1" max="1000000" type="number" value="1024"></label><p data-warning430></p><progress data-progress430 max="100"></progress><p>Warnstufen bei 60, 75, 90 und 95 %. Die Grenze dient der Planung.</p></article>'+
   '<h3>Entwicklung</h3><p>Zugang letzte 30 Tage · '+size430(recent)+'<br>In 90 Tagen bei gleichem Zuwachs · '+size430(used+3*recent)+'</p><h3>Verteilung nach Art</h3>'+bars
  const control=$('[name=budget430]')
  control.oninput=()=>{
   const percent=used/(Math.max(1,+control.value)*1048576)*100
   const level=[95,90,75,60].find(n=>percent>=n)
   $('[data-warning430]').textContent=percent.toFixed(2).replace('.',',')+' % belegt · '+(level?'Warnstufe '+level+' % erreicht. Kapazität prüfen.':'Unter der ersten Warnstufe.')
   $('[data-warning430]').className=level?'warning430':''
   $('[data-progress430]').value=Math.min(100,percent)
  };control.oninput()
 }
 function paint(name=tab){
  tab=name;detail=null;dlg.scrollTop=0
  for(const b of dlg.querySelectorAll('nav button'))b.setAttribute('aria-pressed',String(b.dataset.a430===tab))
  if(name==='docs'){
   const pending=state.rows.filter(x=>!x.digest).length
   main.innerHTML=(pending?'<p class="warning430">'+pending+' Beleg(e) warten auf die Ablage. '+btn('retryAll','Offene Ablagen wiederholen')+'</p>':'')+
    '<div class="filters430"><label>Suche<input type="search" name="q430" placeholder="Nummer, Akte, Empfänger" value="'+h430(query)+'"></label><label>Dokumentart<select name="kind430">'+opts({all:'Alle Belege',cancelled:'Stornierte Rechnungen',cancel:'Stornobelege',corrections:'Ersatzrechnungen',pending:'Ablage offen',due:'Prüfung fällig',...kinds430})+'</select></label>'+
    '<label>Auftrag<select name="job430">'+opts({'':'Alle Aufträge',...jobs(),...(job&&!jobs()[job]?{[job]:'Ausgewählte Akte'}:{})})+'</select></label></div>'+bar('<b data-n430></b>'+btn('reset','Filter zurücksetzen')+btn('reload','Aktualisieren'))+
    '<div class="cards430" data-cards430></div>'
   $('[name=kind430]').value=filter;$('[name=job430]').value=job
   $('[name=q430]').oninput=e=>{query=e.target.value;update()}
   $('[name=kind430]').onchange=e=>{filter=e.target.value;update()}
   $('[name=job430]').onchange=e=>{job=e.target.value;update()}
   update()
  }else if(name==='capacity')capacity()
  else if(name==='add'){
   main.innerHTML='<h3>Original einer Testakte zuordnen</h3><p>Nur vertrauenswürdige Testdateien bis 12 MiB. Identische Dateien werden erkannt. E-Rechnungen im XML-Format unter „Zahlungsabgleich & E-Rechnungen“ importieren.</p>'+
    '<form data-form430="add"><label>Auftragsakte<select required name="job">'+opts({'':'Bitte wählen',...jobs()})+'</select></label><label>Art<select name="kind">'+opts(Object.fromEntries(['incoming','contract','offer','proof','file','photo'].map(k=>[k,kinds430[k]])))+'</select></label>'+
    '<label>Bezeichnung (optional)<input name="title" maxlength="160" placeholder="Sonst wird der Dateiname verwendet"></label><label>PDF, JPEG oder PNG<input required type="file" name="file" accept="image/png,image/jpeg,application/pdf"></label>'+
    '<p>Nur „Arbeitsfoto“ verkleinert Fotos vor der Ablage. Für Nachweise bleiben alle Originalbytes erhalten.</p><button>Im Archiv ablegen</button></form>'
   if(job&&jobs()[job])$('[name=job]').value=job
  }else if(name==='backup'){
   main.innerHTML='<h3>Lokale Belegsicherung</h3><p>Wähle einen geschützten, verschlüsselten Ordner auf diesem Gerät. Die Sicherung enthält alle archivierten Originale und ein Verzeichnis, keine vollständige Datenbank. Die Dateien werden unverschlüsselt in diesen Ordner geschrieben.</p>'+
    (window.showDirectoryPicker?btn('copy','Sicherungsordner wählen'):'<p>Für die Ordnerauswahl Desktop-Chrome oder Edge verwenden.</p>')+
    '<h3>Wiederherstellung prüfen</h3><p>Die Dateien werden lokal mit dem Archiv abgeglichen. Nach erfolgreicher Prüfung kann jeder enthaltene Beleg unter „Details & QR“ aus der Sicherung ausgegeben werden. Die Online-Ablage bleibt unverändert.</p><label>Sicherungsordner prüfen<input type="file" name="restore430" webkitdirectory multiple></label>'
   $('[name=restore430]').onchange=e=>run(async()=>{
    copies=new Map()
    const result=await verify430([...e.target.files],state.rows)
    safe();copies=result;info(copies.size+' Originale geprüft. In den Belegdetails aus der Sicherung laden.')
   })
  }else if(name==='log'){
   main.innerHTML='<h3>Letzte 80 Archivvorgänge</h3>'+state.log.map(z=>'<article><small>'+h430(dateTime350(z.at_time))+'</small><p>'+h430([tags430[z.action],find(z.file_id)?.title,z.note].filter(Boolean).join(' · '))+'</p></article>').join('')
  }
 }
 dlg.onclick=e=>{
  const b=e.target.closest('[data-a430]');if(!b)return
  const k=b.dataset.a430,v=b.dataset.i430
  if(k==='close'){dlg.close();dlg.remove();return}
  run(async()=>{
   if(!state)await refresh()
   const x=find(v)
   if(k==='detail')return show(x)
   if(k==='download'){const file=await get430(x);safe();download400(file,name430(x));if(!x.digest){await refresh();paint('docs')}return}
   if(k==='recover'){download400(copies.get(x.digest),name430(x));return}
   if(k==='bill'){
    const data=await f100RPC(x?.job||state.links.find(z=>z.id===Number(v))?.job||state.rows.find(z=>z.bill===Number(v))?.job,'read',Number(v))
    safe();dlg.close();await f100Show(data);return
   }
   if(k==='resend'){
    if(confirm('Versand des unveränderten Originals erneut simulieren?')){await rpc430('resend',{id:v,confirm:'yes'});await refresh();info('Simulation protokolliert. Keine E-Mail versendet.')}
    return
   }
   if(k==='copy'){
    const dir=await window.showDirectoryPicker({mode:'readwrite'})
    await refresh()
    const n=await backup430(dir,state,info)
    info(n+' Dateien und Verzeichnis lokal gesichert.');return
   }
   if(k==='retry'||k==='retryAll'){
    for(const z of state.rows.filter(z=>!z.digest&&(k==='retryAll'||z.id===v)))await edge430('seal',z.id)
    await refresh();paint('docs');info('Ablage geprüft.');return
   }
   if(k==='reload'||k==='log')await refresh()
   if(k==='reset'){filter='all';query='';job=''}
   paint(['reset','reload'].includes(k)?'docs':k)
  })
 }
 dlg.onsubmit=e=>{
  e.preventDefault()
  const f=e.target
  run(async()=>{
   if(f.dataset.form430==='add'){
    const x=await upload430(f)
    await refresh();await show(find(x.id))
    info(x.duplicate?'Datei bereits vorhanden. Vorhandenes Original verwendet.':'Gespeichert · '+size430(x.size)+(x.saved?' · '+size430(x.saved)+' eingespart':''))
   }else{
    await rpc430('policy',{...Object.fromEntries(new FormData(f)),id:detail,hold:f.elements.hold.checked})
    await refresh();await show(find(detail));info('Prüftermin gespeichert.')
   }
  })
 }
 dlg.onclose=()=>{copies.clear();dlg.remove()}
 run(async()=>{
  if(qr)await rpc430('qr',{id:qr})
  await refresh()
  paint('docs')
  if(qr||bill)await show(state.rows.find(chosen))
 })
}

