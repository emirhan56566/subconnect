// R541–550. Owner-only CRM. All contact data is held in the dialog or in the selected CSV.
const crmFields550={name:'Name',category:'Kundenart',segment:'Klasse',person:'Hauptkontakt',email:'E-Mail',phone:'Telefon',address:'Anschrift',billing:'Rechnungsanschrift',site:'Leistungsort',vat:'USt-ID',people:'Ansprechpartner',sites:'Standorte'}
const types550=['Offen','Privat','Geschäft'],classes550=['Unbewertet','Interessent','Neukunde','Stammkunde','A','B','C','Inaktiv']
function csv550(rows){
 const cell=x=>{
  let s=String(x??'')
  if(/^\s*[=+\-@＝＋－＠'\t\r\n]/u.test(s))s="'"+s
  return '"'+s.replaceAll('"','""')+'"'
 }
 return '\ufeff'+[['Nummer','Hauptnummer',...Object.values(crmFields550)],...rows.map(r=>[r.code,r.root,...Object.keys(crmFields550).map(k=>['people','sites'].includes(k)?JSON.stringify(r.d[k]||[]):r.d[k])])].map(a=>a.map(cell).join(';')).join('\r\n')
}
function parse550(input){
 const text=input.replace(/^\ufeff/,'').replace(/\r\n?/g,'\n')
 const sep=text.split('\n')[0].includes(';')?';':','
 const rows=[]
 let row=[],s='',quoted=false,end=false
 const fail=()=>{throw Error('csv550')}
 for(let i=0;i<=text.length;i++){
  const ch=text[i]??'\n'
  if(quoted){
   if(ch==='"'){if(text[i+1]==='"'){s+='"';i++}else{quoted=false;end=true}}
   else s+=ch
  }else if(ch===sep||ch==='\n'){
   row.push(s.replace(/^'(?=\s*[=+\-@＝＋－＠'\t\r\n])/u,'').trim());s='';end=false
   if(ch==='\n'){if(row.some(Boolean))rows.push(row);row=[]}
  }else if(end)fail()
  else if(ch==='"'){if(s)fail();quoted=true}
  else s+=ch
 }
 if(quoted||rows.length<2||rows.length>101)fail()
 const fields=Object.entries(crmFields550),head=rows.shift().map(h=>['Nummer','Hauptnummer'].includes(h)?h:fields.find(([k,v])=>v.toLowerCase()===h.toLowerCase())?.[0])
 if(head.includes(undefined)||!head.includes('name')||new Set(head).size!==head.length)fail()
 return rows.map(a=>{
  if(a.length!==head.length)fail()
  const d=Object.fromEntries(head.map((k,i)=>[k,a[i]]))
  delete d.Nummer;delete d.Hauptnummer
  d.category||='Offen';d.segment||='Unbewertet'
  if(!d.name||!types550.includes(d.category)||!classes550.includes(d.segment))fail()
  for(const k of ['people','sites']){
   try{d[k]=JSON.parse(d[k]||'[]')}catch{fail()}
   if(!Array.isArray(d[k]))fail()
  }
  return d
 })
}
const crmLink550=(job='')=>owner350()?`<button class="alt" type="button" aria-haspopup="dialog" data-crm550="${esc(job)}">${job?'Kundenakte im CRM':'Kundenzentrale'}</button>`:''
function side550(){
 const b=document.createElement('button')
 b.type='button';b.className='gw-side-link';b.dataset.crm550=''
 b.innerHTML=f141Icon('sales')+'<span class="gw-side-label">Kundenzentrale</span>'
 return b
}
let route550=['/kunden.html','/r550-online.html'].includes(location.pathname)
function landing550(){if(route550&&owner350()){route550=false;queueMicrotask(()=>crm550())}}
document.addEventListener('click',ev=>{
 const b=ev.target.closest('[data-crm550]')
 if(!b||!owner350())return
 if(gwSidebarMobileOpen){gwSidebarMobileOpen=false;gwSidebarSync()}
 b.closest('details')?.removeAttribute('open')
 crm550(b.dataset.crm550)
})
function crm550(job=''){
 if(!owner350()||document.getElementById('crm550'))return
 const dlg=document.createElement('dialog'),owner=profile
 dlg.id='crm550';dlg.setAttribute('aria-labelledby','title550')
 dlg.innerHTML=`<header><div><small>GEWERKORA · R580 · TESTBETRIEB</small><h2 id="title550">Kundenzentrale</h2></div><div class="tools540"><button type="button" data-c550="list">Übersicht</button><button type="button" data-c550="exit">Schließen</button></div></header>
 <output role="status" aria-live="polite"></output><div class="body540"></div>`
 document.body.append(dlg);dlg.showModal()
 const $=s=>dlg.querySelector(s),body=$('.body540'),info=$('output')
 const e=x=>esc(String(x??'')),dash=x=>e(x||'–')
 const btn=(act,title,key='',primary=false)=>`<button type="button" data-c550="${act}" data-key="${e(key)}" class="${primary?'primary540':''}">${e(title)}</button>`
 const select=(k,label,options,v)=>`<label>${label}<select name="${k}">${options.map(o=>`<option value="${e(o)}" ${v===o?'selected':''}>${e(o||'Alle')}</option>`).join('')}</select></label>`
 const field=(k,label,v='',type='text',required=false,max=2000)=>`<label>${label}<input type="${type}" name="${k}" value="${e(v)}" maxlength="${max}" ${required?'required':''}></label>`
 const date=x=>x?x.slice(0,10).split('-').reverse().join('.'):'–'
 const time=x=>new Date(x).toLocaleString('de-DE',{dateStyle:'short',timeStyle:'short',timeZone:'Europe/Berlin'})
 const euro=x=>x==null?'Keine Daten':(x/100).toLocaleString('de-DE',{style:'currency',currency:'EUR'})
 const countOrders=n=>n===1?'1 Auftrag':n+' Aufträge'
 const live=()=>dlg.isConnected&&dlg.open&&owner350()&&owner===profile&&!ownerIdleExpired()
 let list=null,item=null,dirty=false,locked=false,filters={},page=0,batch=null,preview=null
 const ctx=()=>({code:item.code,rev:item.members[0].rev})
 const due=x=>!x?'–':x<list.today?`<span class="late540">Überfällig · ${date(x)}</span>`:x===list.today?'<span class="soon540">Heute</span>':date(x)
 const safe=()=>!dirty||confirm('Ungespeicherte Eingaben verwerfen?')
 function render550(html){if(!live())return;body.innerHTML=html;body.scrollTop=0;dirty=false}
 async function rpc(op,p={}){
  if(!live())throw Error('expired')
  const result=await ownerActionRpc('gw_crm550',{op,p})
  if(!live()||!result)throw Error('expired')
  return result
 }
 async function run550(fn){
  if(locked)return
  if(!live())return dlg.remove()
  locked=true;dlg.setAttribute('aria-busy','true');info.className='';info.textContent='Wird geprüft …'
  body.inert=true
  try{
   await ownerSessionCheck()
   if(!live())return dlg.remove()
   info.textContent=await fn()||'Nur interne Testdaten · Keine Nachrichten oder Zahlungen werden ausgelöst.'
  }catch(err){
   if(!live()||[401,403].includes(err.httpStatus)||err.message==='expired'){
    dlg.remove();gwShowIssue(Error('sessionExpired'));return
   }
   info.className='bad540'
   info.textContent=err.message==='csv550'?'CSV prüfen. Vorlage, UTF-8 und maximal 100 Kunden verwenden.':'Aktion nicht bestätigt. Bitte Eingaben, Sitzung und Versionsstand prüfen und die Übersicht neu laden.'
  }finally{body.inert=false;locked=false;dlg.removeAttribute('aria-busy')}
 }
 async function load(code=''){
  batch=preview=null
  list=await rpc('list',{job:job||null})
  if(code==='initial')code=list.job?.code
  if(code)return open(code)
  item=null;table()
 }
 async function open(code){item=await rpc('detail',{code});draw()}
 function table(){
  const rows=list.rows.filter(r=>r.code===r.root),f=filters
  const hits=new Set(list.rows.filter(r=>[r.code,...Object.values(r.d).map(x=>typeof x==='string'?x:JSON.stringify(x))].join(' ').toLowerCase().includes((f.q||'').trim().toLowerCase())).map(x=>x.root))
  const shown=rows.filter(r=>hits.has(r.code)&&(!f.category||r.d.category===f.category)&&(!f.segment||r.d.segment===f.segment)&&(!f.due||r.due&&(f.due==='Alle offenen'||r.due<=list.today)))
  if(page*25>=shown.length)page=0
  const jobInfo=list.job
  render550(`${jobInfo?`<section><b>${e(jobInfo.number)} · ${e(jobInfo.title)}</b><p>${jobInfo.linked?'Bereits zugeordnet.':'Bestehenden Kunden öffnen oder einen neuen anlegen. Die Zuordnung wird separat bestätigt.'}</p>${jobInfo.code?btn('open','Zur Kundenakte',jobInfo.code):''} ${btn('detach','Ohne Auftragsbezug weiter')}</section>`:''}
   <div class="stats540">${[['',rows.length,'Kunden'],['Alle offenen',rows.filter(r=>r.due).length,'Mit Wiedervorlage'],['Heute oder früher',rows.filter(r=>r.due&&r.due<=list.today).length,'Heute oder überfällig']].map(([key,n,t])=>`<button type="button" data-c550="quick" data-key="${key}"><strong>${n}</strong>${t}</button>`).join('')}${btn('new','+ Neuer Kunde','',true)}</div>
   <form data-form550="filter" class="filters540">${field('q','Nummer, Name, Ort, Kontakt',f.q,'search')}\n${select('category','Kundenart',['',...types550],f.category)}${select('segment','Klasse',['',...classes550],f.segment)}${select('due','Wiedervorlage',['','Alle offenen','Heute oder früher'],f.due)}<button class="primary540">Suchen</button>${btn('quick','Zurücksetzen')}</form>
   <div class="tools540"><b>${shown.length} Treffer</b>${btn('csv','CSV importieren') }${btn('export','Alle Stammdaten exportieren')}</div>
   <div class="rows540">${shown.slice(page*25,page*25+25).map(r=>`<div class="line550"><div><small>${e(r.code)} · ${e(r.d.category)}</small><b>${e(r.d.name)}</b><small>${dash(r.d.email||r.d.phone)}</small></div><span>${e(r.d.segment)}<small>${countOrders(r.orders)}</small></span><div><small>Wiedervorlage</small>${due(r.due)}</div>${btn('open','Kundenakte',r.code,true)}</div>`).join('')||'<p>Keine passenden internen Kunden. Kunden anlegen, CSV importieren oder Filter zurücksetzen.</p>'}</div>
   <div class="tools540">${page?btn('prev','← Zurück'):''}Seite ${page+1} von ${Math.max(1,Math.ceil(shown.length/25))}${shown.length>(page+1)*25?btn('next','Weiter →'):''}</div><small>Interne Kundenstammdaten · Keine Pilotkunden oder automatische Zuordnung registrierter Konten.</small>`)
 }

 const contact=d=>`<p><b>${e(d.name)}</b> · ${e(d.category)} · ${e(d.segment)}<br>${dash(d.person)} · ${dash(d.email)} · ${dash(d.phone)}</p>
  ${d.people.map(x=>`<p><b>${e(x.name)}</b> ${e(x.role)}<br>${dash(x.email)} · ${dash(x.phone)}</p>`).join('')}
  ${[['Anschrift',d.address],['Rechnungsanschrift',d.billing],['Leistungsort',d.site],['USt-ID',d.vat],...d.sites.map(s=>[s.label||'Standort',s.address])].filter(x=>x[1]).map(([k,v])=>`<p><small>${e(k)}</small>${e(v)}</p>`).join('')}`
 function draw(){
  const {members,history,jobs,code,value:v,matches}=item,d=members[0].d
  const lines=history.filter(h=>h.due&&!h.done).sort((a,b)=>a.due.localeCompare(b.due))
  const jobInfo=list.job
  const metric=(name,value)=>`<div><small>${name}</small><b>${e(value)}</b></div>`
  render550(`<div class="tools540">${btn('list','← Kunden')}${btn('edit','Stammdaten bearbeiten') }${btn('note','+ Kontakt oder Wiedervorlage','',true)}</div>
   <div class="title540"><div><small>${e(code)} · ${e(d.category)}</small><h2>${e(d.name)}</h2></div><b>${e(d.segment)} · ${countOrders(v.orders)}</b></div>
   ${jobInfo&&!jobInfo.linked?`<section><b>${e(jobInfo.number)} · ${e(jobInfo.title)}</b> ${btn('link','Diesen Auftrag zuordnen')}</section>`:''}
   ${!jobInfo&&item.available?.length?`<form class="tools540" data-form550="assign"><label>Auftrag ohne Kundenzuordnung<select name="order" required><option value="">Bitte auswählen</option>${item.available.map(x=>`<option value="${e(x.id)}">${e(x.number)} · ${e(x.title)}</option>`).join('')}</select></label><button>Auftrag zuordnen</button></form>`:''}
   <div class="panels540"><section><h3>Kontakte und Standorte</h3>${contact(d)}
   ${members.slice(1).map(m=>`<details><summary>Zusammengeführt · ${e(m.code)} · ${e(m.d.name)}</summary>${contact(m.d)}</details>`).join('')}</section>
   <section><h3>Kundenwert · Testdaten</h3><div class="numbers550">
   ${metric('Bekannte Budgets ('+v.known+')',euro(v.budget))}${metric('Testbelege ('+v.bills+')',euro(v.billed))}${metric('Testzahlungen',euro(v.paid))}${metric('Noch offen',euro(v.open))}</div>
   <p class="meta540">Budgets sind Schätzwerte. Die Belegsumme berücksichtigt Gutschriften. Es zählen nur eindeutig zugeordnete, zugestellte und unstrittige Testbelege.</p></section></div>
   <section><h3>Wiedervorlagen · ${lines.length} offen</h3>${lines.map(h=>`<div class="task540"><div>${due(h.due)}</div><span>${e(h.body)}</span><div>${btn('done','Erledigen',h.id)}</div></div>`).join('')||'Keine offenen Wiedervorlagen.'}</section>
   ${matches.length?`<section><h3>Mögliche Dubletten</h3>${matches.map(m=>`<div class="tools540"><b>${e(m.code)} · ${e(m.name)}</b> ${e(m.reasons.join(', '))} ${btn('compare','Vergleichen',m.code)}</div>`).join('')}</section>`:''}
   <section><h3>Aufträge und Anfragen</h3>${jobs.map(x=>`<div class="task540"><b>${e(x.numbers.order_number||x.numbers.inquiry_number)} · ${e(x.title)}</b><span>${dash(x.region)} · ${e(euro(x.budget))}</span><div>${x.active?btn('order','360°-Ansicht',x.id):'Inaktive Akte oder Anfrage'}</div></div>`).join('')||'Noch keine Zuordnung. Öffne einen internen Auftrag und wähle „Kundenakte im CRM“.'}</section>
   <section><h3>Kontaktverlauf und Historie</h3><div class="timeline540">${history.map(h=>`<div><time>${time(h.at)}</time><div><b>${e(h.channel)}</b><div class="copy550">${e(h.body)}</div>${h.done?'<small>Erledigt · '+time(h.done)+'</small>':''}</div><small>${e(h.code)}</small></div>`).join('')}</div></section>`)
 }
 function extra(k,x={}){
  return `<fieldset data-extra="${k}"><legend>${k==='people'?'Ansprechpartner':'Standort'}</legend><div class="numbers550">${k==='people'?field('name','Name',x.name,'text',true,500)+field('role','Funktion',x.role,'text',false,500)+field('email','E-Mail',x.email,'email',false,500)+field('phone','Telefon',x.phone,'tel',false,500):field('label','Bezeichnung',x.label,'text',false,1000)+field('address','Adresse',x.address,'text',true,1000)}</div>${btn('remove','Entfernen')}</fieldset>`
 }
 function edit(){
  const d=item?.members[0].d||(!list.job?.linked&&list.job?.contact)||{}
  render550(`<form data-form550="save"><h3>${item?'Kunde bearbeiten · '+e(item.code):'Neuer Kunde'}</h3>
   <p class="meta540">Die Hauptdaten stehen auch für neue Dokumententwürfe zur Verfügung. Vorhandene Belege bleiben unverändert.</p>
   <div class="numbers550">${field('name','Name oder Firma',d.name,'text',true)}${select('category','Kundenart',types550,d.category)}${select('segment','Klasse',classes550,d.segment)}
   ${['person','email','phone','vat','address','billing','site'].map(k=>field(k,crmFields550[k],d[k],k==='email'?'email':k==='phone'?'tel':'text')).join('')}</div>
   ${['people','sites'].map(k=>`<div class="more550" data-group="${k}">${(d[k]||[]).map(x=>extra(k,x)).join('')}${btn('add',k==='people'?'+ Ansprechpartner':'+ Standort',k)}</div>`).join('')}
   <div class="tools540"><button class="primary540">Speichern</button>${btn('cancel','Abbrechen')}</div></form>`)
 }
 function note(){
  render550(`<form data-form550="note"><h3>Kontakt mit ${e(item.members[0].d.name)}</h3><div class="numbers550">
  ${select('channel','Kontaktart',['Telefon','E-Mail','Termin','Vor Ort','Notiz'])}${field('due','Wiedervorlage (optional)','','date')}</div>
  <label>Gespräch oder nächste Schritte<textarea required name="body" maxlength="2000" rows="5"></textarea></label>
  <p>Interner Eintrag ohne Versand. Die Wiedervorlage erscheint in der Kundenübersicht.</p>
  <div class="tools540"><button class="primary540">Eintrag speichern</button>${btn('cancel','Abbrechen')}</div></form>`)
 }
 async function compare(key){
  const second=await rpc('detail',{code:key})
  const first=item.members[0],other=second.members[0]
  render550(`<h3>Stammdaten vergleichen</h3><div class="panels540">${[first,other].map((r,i)=>`<section><h3>${i?'Wird zugeordnet':'Bleibt Hauptakte'} · ${e(r.code)}</h3>${contact(r.d)}<small>${i?second.jobs.length:item.jobs.length} Vorgänge · ${i?second.members.length:item.members.length} Stammsätze</small></section>`).join('')}</div>
   <form data-form550="merge" data-source="${e(key)}" data-version="${other.rev}"><p>Die CRM-Akte bündelt beide Verläufe, einschließlich zugehöriger Kontakte, Standorte und Wiedervorlagen. Ursprüngliche Nummern und Belegzuordnungen bleiben bestehen. Diese Zusammenführung kann in der Oberfläche nicht rückgängig gemacht werden.</p>
   ${field('body','Grund für die Zusammenführung','','text',true,300)}${field('confirm','Zur Bestätigung '+e(key)+' eingeben','','text',true)}
   <div class="tools540"><button class="primary540">Zusammenführen</button>${btn('cancel','Abbrechen')}</div></form>`)
 }
 function download(rows){
  const a=document.createElement('a'),url=URL.createObjectURL(new Blob([csv550(rows)],{type:'text/csv;charset=utf-8'}))
  a.href=url;a.download='Gewerkora-'+(rows.length?'Kunden':'Vorlage')+'-'+list.today+'.csv';a.click();setTimeout(()=>URL.revokeObjectURL(url),2000)
 }
 function upload(){
  batch=preview=null
  render550(`<section><h3>Kunden importieren</h3><p>CSV in UTF-8 mit Semikolon oder Komma · maximal 100 Zeilen und 500 KB. „Name“ ist Pflicht. Kundenart und Klasse wie in der Kundenakte. Weitere Ansprechpartner und Standorte als JSON-Listen.</p>
  <p>Es werden nur neue Kunden angelegt. Nummern vergibt Gewerkora neu. Gruppierungen werden nicht importiert. Treffer bei der Dublettenprüfung werden übersprungen.</p>
  ${btn('template','CSV-Vorlage herunterladen')}<form data-form550="preview" class="tools540"><label>Datei auswählen<input type="file" accept=".csv,text/csv" required></label><button class="primary540">Import prüfen</button></form>
  <div data-preview></div></section>`)
 }

 async function assign(x){
  if(!x||!confirm(x.number+' · '+x.title+' mit '+item.code+' · '+item.members[0].d.name+' verknüpfen? Die Zuordnung gilt auch für neue Belegentwürfe.'))return 'Unverändert.'
  await rpc('link',{...ctx(),job:x.id,confirm:'yes'});await load(item.code);return 'Auftrag zugeordnet.'
 }
 dlg.oninput=ev=>{
  if(ev.target.type==='file'){batch=preview=null;$('[data-preview]').replaceChildren()}
  if(ev.target.closest('[data-form550=save],[data-form550=note],[data-form550=merge]'))dirty=true
 }
 dlg.oncancel=ev=>{ev.preventDefault();if(!locked&&safe())dlg.remove()}
 dlg.onclose=()=>dlg.remove()
 dlg.onclick=ev=>{
  const b=ev.target.closest('[data-c550]')
  if(!b||locked)return
  const {c550:act,key}=b.dataset
  if(['exit','list','cancel'].includes(act)&&!safe())return
  if(act==='exit')return dlg.remove()
  if(act==='add'){
   if(b.parentElement.querySelectorAll('fieldset').length>=30){info.textContent='Maximal 30 weitere Einträge pro Bereich.';return}
   b.insertAdjacentHTML('beforebegin',extra(key));b.previousElementSibling.querySelector('input').focus();dirty=true;return
  }
  if(act==='remove'){b.closest('fieldset').remove();dirty=true;return}
  if(act==='template')return download([])
  if(act==='order'){dlg.remove();orders540(key);return}
  run550(async()=>{
   if(act==='list'||act==='detach'){if(act==='detach')job='';return load()}
   if(act==='new'||act==='edit')return edit()
   if(act==='cancel')return item?draw():table()
   if(act==='open')return open(key)
   if(act==='note')return note()
   if(act==='quick'){filters={due:key};page=0;return table()}
   if(act==='next'||act==='prev'){page+=act==='next'?1:-1;return table()}
   if(act==='compare')return compare(key)
   if(act==='done'){await rpc('done',{...ctx(),id:key});await open(item.code);return 'Wiedervorlage erledigt.'}
   if(act==='link')return assign(list.job)
   if(act==='csv')return upload()
   if(act==='export'){
    if(!confirm('Alle internen Kundenstammdaten inklusive Kontakten, Standorten und zusammengeführten Einträgen als private CSV herunterladen? Datei vertraulich behandeln.'))return 'Abgebrochen.'
    const rows=(await rpc('export')).rows
    if(!rows.length)return 'Keine Kunden zum Exportieren.'
    download(rows);return rows.length+' Stammsätze für den Download bereitgestellt.'
   }
   if(act==='import'&&batch&&preview){
    if(!confirm(preview.filter(x=>!x.skip).length+' Kunden neu anlegen?'))return 'Abgebrochen.'
    const res=await rpc('import',{rows:batch,skip:preview.map(x=>x.skip),confirm:'yes'})
    const n=batch.length;filters={};page=0;await load();return res.saved+' angelegt · '+(n-res.saved)+' übersprungen.'
   }
  })
 }
 dlg.onsubmit=ev=>{
  ev.stopPropagation();ev.preventDefault()
  const f=ev.target,op=f.dataset.form550,v=Object.fromEntries(new FormData(f))
  run550(async()=>{
   if(op==='filter'){page=0;filters=v;return table()}
   if(op==='assign')return assign(item.available.find(x=>x.id===v.order))
   if(op==='preview'){
    batch=preview=null;$('[data-preview]').replaceChildren()
    const file=f.querySelector('input').files[0]
    if(!file||file.size>500000)throw Error('csv550')
    const rows=parse550(await file.text())
    preview=(await rpc('preview',{rows})).result;batch=rows
    const n=preview.filter(x=>!x.skip).length
    $('[data-preview]').innerHTML=`<h3>${n} neu · ${rows.length-n} überspringen</h3>${preview.map((r,i)=>`<div class="task540"><span>Datensatz ${r.row}</span><b>${e(rows[i].name)}</b><span>${r.skip?'Ähnlich · '+e(r.duplicates.join(', ')):'Neu'}</span></div>`).join('')}${n?btn('import','Neue Kunden übernehmen','',true):''}`
    return 'Vorschau · Noch keine Daten gespeichert.'
   }
   if(op==='save'){
    const d={}
    for(const input of f.querySelectorAll(':scope > .numbers550 [name]'))d[input.name]=input.value.trim()
    for(const k of ['people','sites'])d[k]=[...f.querySelectorAll('[data-extra='+k+']')].map(g=>Object.fromEntries([...g.querySelectorAll('input')].map(x=>[x.name,x.value.trim()])))
    const p={...(item?ctx():{}),d}
    let r=await rpc('save',p)
    if(r.duplicates){
     if(!confirm('Übereinstimmungen mit '+r.duplicates.join(', ')+'. Als getrennten Kunden speichern?'))return 'Nicht gespeichert. Bestehende Kunden über die Übersicht prüfen.'
     r=await rpc('save',{...p,separate:'yes'})
    }
    if(!r.code)throw Error()
    dirty=false;await load(r.code);return 'Gespeichert · '+r.code
   }
   if(op==='merge'||op==='note'){
    if(op==='merge'){
     if(v.confirm!==f.dataset.source||v.body.trim().length<3)return 'Kundennummer genau eingeben und den Grund mit mindestens drei Zeichen angeben.'
     v.source=f.dataset.source;v.version=Number(f.dataset.version)
     if(!confirm(v.source+' dauerhaft in '+item.code+' zusammenführen?'))return 'Unverändert.'
    }
    await rpc(op,{...ctx(),...v})
    dirty=false;await load(item.code);return op==='merge'?'Kundenakten zusammengeführt.':'Kontakt gespeichert.'
   }
  })
 }
 run550(()=>load('initial'))
}
