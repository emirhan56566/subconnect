const names600={docs:'Dokumentenbibliothek',templates:'Vorlagen',lv:'LV erstellen',lots:'Vergabematrix',finance:'Finanzcenter',mail:'Postfach',sales:'Vertrieb',rules:'Regel-Editor'}
function link600(tab,job=''){
 return owner350()?'<button type="button" class="alt" data-start600="'+tab+'" data-case600="'+esc(job)+'">'+names600[tab]+'</button>':''
}
let start600=({'/r640-online.html':'sales','/vertrieb.html':'sales','/regelwerk.html':'rules','/r620-online.html':'finance','/finanzcenter.html':'finance','/postfach.html':'mail','/r600-online.html':'lots','/vergabe.html':'lots','/dokumente.html':'docs'})[location.pathname]
function landing600(){if(start600&&owner350()){const tab=start600;start600='';queueMicrotask(()=>studio600(tab))}}
document.addEventListener('click',e=>{
 const b=e.target.closest('[data-start600]')
 if(b&&!busy)studio600(b.dataset.start600,b.dataset.case600)
})
function studio600(tab,job=''){
 if(!owner350()||!gwWorkspace()||document.getElementById('studio600'))return
 const dlg=document.createElement('dialog'),who=profile,h=x=>esc(String(x??'')),L=logic480
 const btn=(k,label,v='',primary=false)=>`<button type="button" class="${primary?'strong600':''}" data-do600="${k}" data-v="${h(v)}">${h(label)}</button>`
 const bar=html=>'<div class="bar600">'+html+'</div>',grid=html=>'<div class="grid600">'+html+'</div>'
 const card=(title,s)=>'<article><h3>'+h(title)+'</h3>'+s+'</article>'
 const field=(k,l,v='',type='text',attrs='')=>`<label>${h(l)}<input name="${k}" value="${h(v)}" type="${type}" ${attrs}></label>`
 const area=(k,l,v='',max=48000)=>`<label>${h(l)}<textarea name="${k}" maxlength="${max}">${h(v)}</textarea></label>`
 const sel=(k,l,rows,v='')=>`<label>${h(l)}<select name="${k}">${rows.map(([id,text])=>'<option value="'+h(id)+'" '+(String(id)===String(v)?'selected':'')+'>'+h(text)+'</option>').join('')}</select></label>`
 const table=(labels,rows)=>'<div class="table600"><table><thead><tr>'+labels.map(x=>'<th>'+h(x)+'</th>').join('')+'</tr></thead><tbody>'+rows.map(r=>'<tr>'+r.map(s=>'<td>'+s+'</td>').join('')+'</tr>').join('')+'</tbody></table></div>'
 const status={draft:'Entwurf',pending:'In Prüfung',approved:'Freigegeben',returned:'Zurückgegeben',scan:'Scan',stored:'Archiv',sealed:'Versiegelt'}
 const fileInput=field('file','PDF oder Bild · 4 MiB, bis 12 Seiten','','file','accept=".pdf,.jpg,.jpeg,.png"')
 const get=s=>dlg.querySelector(s),el=k=>get('[name="'+k+'"]'),val=k=>el(k)?.value.trim()||''
 let jobs=[],today,rows=[],lots=[],t=null,r=null,lines=[],upload=null,waiting=false,dirty=false,query='',category='',list=[],suggestions=[]
 const jobLabel=j=>[j?.numbers?.order_number||j?.numbers?.inquiry_number,j?.title].filter(Boolean).join(' · ')
 const active=()=>jobs.find(j=>j.id===job)
 const valid=()=>dlg.isConnected&&dlg.open&&who===profile&&owner350()&&!ownerIdleExpired()&&gwWorkspace()
 const safe=()=>check600(valid(),'Sitzung beendet.')
 const discard=()=>!dirty||confirm('Nicht gespeicherte Änderungen verwerfen?')
 dlg.id='studio600';dlg.setAttribute('aria-labelledby','title600')
 dlg.innerHTML='<header><div><small>GEWERKORA · R660 · INTERNER TEST</small><h2 id="title600">Auftragsverwaltung</h2></div>'+btn('close','Schließen')+'</header><div role="status"></div><div class="work600"></div>'
 document.body.append(dlg);dlg.showModal()
 const root=get('.work600'),note=m=>get('[role=status]').textContent=m
 const timer=setInterval(()=>{if(!valid()){clearInterval(timer);dlg.remove()}},1300)
 dlg.onclose=()=>{clearInterval(timer);dlg.remove()}
 dlg.oncancel=e=>{if(waiting||!discard())e.preventDefault()}
 dlg.oninput=e=>{
  if(!['job','q','cq','cf','query640','view640','month640','filter640','categoryFilter','compare','lot','phase','version'].includes(e.target.name))dirty=true
  if(['region','trade','deadline'].includes(e.target.name)&&get('#firms600'))get('#firms600').replaceChildren()
 }
 async function call(op,p={},name='gw_studio600'){
  safe();await ownerSessionCheck();safe()
  const a=await ownerActionRpc(name,{op,p});safe();return a
 }
 const error={weights:'Gewichte müssen zusammen 100 % ergeben.',marks:'Alle drei Noten von 0 bis 10 vergeben.',changed:'Stand geändert. Bitte neu laden.',locked:'Vorgang geschlossen oder Begründung fehlt.',matrix:'Aktuelle Matrix speichern und Erstplatzierten wählen.',bids:'Kein gültiges, freigegebenes Angebot.',review:'Prüfstatus und Begründung prüfen.',withdraw:'Zuerst die Empfehlung zurücknehmen.',amount:'Betrag oder Gesamtsumme prüfen.',file:'PDF, JPEG oder PNG bis 4 MiB. Insgesamt 24 MiB je Akte.',input:'Eingaben, Dateigröße und Versionsstand prüfen.'}
 async function act(fn){
  if(waiting||!valid())return
  waiting=true;root.inert=true;dlg.setAttribute('aria-busy','true');note('Wird geprüft …')
  try{const msg=await fn();safe();note(msg||'')}
  catch(e){if(!valid())return dlg.remove()
   note(e.show600||e.local220?e.message:errors640[e.message]||errors620[e.message]||error[e.message.replace('R600 ','')]||'Vorgang nicht bestätigt. Bitte Eingaben und Sitzung prüfen und neu laden.')}
  finally{root.inert=false;waiting=false;dlg.removeAttribute('aria-busy')}
 }
 const key=x=>({src:x.src,doc:x.doc,rev:x.rev,job:x.job})
 async function binary(x){
  const m=x.meta
  const bytes=x.src==='vault'?new Uint8Array(await (await get430({id:x.doc,digest:m.digest,mime:m.mime})).arrayBuffer()):Uint8Array.from(atob((await call('binary',key(x))).data),c=>c.charCodeAt(0))
  safe();check600(bytes.length&&(!m.digest||await gwFileHash(bytes)===m.digest),'Original fehlt oder Prüfsumme abweichend. Vorgang abgebrochen.')
  safe();return bytes
 }
 const jobSelect=()=>sel('job','Akte',[['','Alle aktiven Testakten'],...jobs.map(j=>[j.id,jobLabel(j)])],job)
 function paint(body){
  safe();dirty=false
  root.innerHTML=bar(Object.entries(names600).map(([k,v])=>btn('tab',v,k,tab===k)).join(''))+
   bar(jobSelect()+btn('reload','Neu laden')+(job?btn('zip','Akte als ZIP')+btn('pdf','Akte als PDF'):''))+body
  dlg.scrollTop=0
 }
 const label=x=>x.title+' · '+(status[x.state]||x.state)+' · '+new Date(x.saved).toLocaleString('de-DE')+' · V'+x.rev
 async function library(){
  rows=(await call('search',{job:tab==='templates'?null:job||null})).rows
  const matches=query?(await call('search',{job:tab==='templates'?null:job||null,q:query})).rows:null
  const items=rows.filter(x=>(x.kind==='template')===(tab==='templates'))
  const cats=[...new Set(items.map(x=>x.category))]
  if(!cats.includes(category))category=''
  list=items.filter(x=>(!category||x.category===category)&&(!matches||matches.some(y=>y.src===x.src&&y.doc===x.doc&&y.rev===x.rev)))
  paint(card(names600[tab],bar(field('q','Volltext inkl. OCR und früherer Stände',query,'search','maxlength="200"')+sel('categoryFilter','Kategorie',[['','Alle'],...cats.map(x=>[x,x])],category)+btn('search','Suchen')+btn('new',tab==='templates'?'Neue Vorlage':'Neues Dokument','',true))+
   '<p>'+list.length+' Stände · Neueste zuerst. Durchsucht werden gespeicherte Texte. Für reine Dateien zuerst die Texterkennung starten.</p>'+
   table(['Titel','Akte / Kategorie','Stand',''],list.map((x,i)=>[h(x.title),h([jobLabel(jobs.find(j=>j.id===x.job)),x.category].filter(Boolean).join(' / ')),h((status[x.state]||x.state)+' · V'+x.rev+' · '+new Date(x.saved).toLocaleString('de-DE')),btn('open','Öffnen',i)]))))
 }
 const fresh=kind=>({src:'studio',kind,rev:0,job:kind==='template'?null:job,title:'',category:kind==='lv'?'Leistungsverzeichnis':'Sonstiges',body:'',meta:{}})
 async function show(x){
  r=await call('read',key(x));upload=null
  if(r.job)job=r.job
  rows=(await call('search',{job:r.job})).rows
  if(r.kind==='lv'){tab='lv';lines=r.meta.extra.lines;editor();return}
  tab=r.kind==='template'?'templates':'docs';editor()
 }
 const versions=()=>rows.filter(x=>x.doc===r.doc&&x.src===r.src&&x.job===r.job)
 const editable=()=>r.src==='studio'&&!r.meta.extra?.lot&&r.state!=='pending'&&(!r.doc||!versions().some(x=>+x.rev>+r.rev))
 function review(){
  if(!r.doc)return ''
  const vs=versions(),compare=rows.filter(x=>x.job===r.job&&!(x.src===r.src&&x.doc===r.doc&&x.rev===r.rev))
  const pending=r.state==='pending'
  return card((status[r.state]||r.state)+' · '+(r.meta.reason||'Verlauf'),
   bar(sel('version','Dokumentstand',vs.map((x,i)=>[i,label(x)]),vs.findIndex(x=>x.rev===r.rev))+btn('version','Stand öffnen'))+
   (compare.length?bar(sel('compare','Textvergleich mit',compare.map(x=>[rows.indexOf(x),label(x)]))+btn('diff','Vergleichen'))+'<pre id="diff600"></pre>':'')+
   (r.src==='studio'&&(r.state==='draft'&&editable()||pending&&!vs.some(x=>+x.rev>+r.rev))?
   bar(field('reason','Prüfvermerk · 4–500 Zeichen','','text','maxlength="500"')+(pending?btn('return','Zurückgeben')+btn('approve','Intern freigeben'):btn('submit','Zur Prüfung vorlegen'))):''))
 }
 function editor(){
  const template=r.kind==='template',lv=r.kind==='lv'
  let html=grid(field('title','Titel',r.title,'text','maxlength="180"')+(lv?'':field('category','Kategorie',r.category,'text','maxlength="80"')))
  if(template)html+='<p>Platzhalter · {{Aktennummer}} · {{Projekt}} · {{Ort}} · {{Datum}}. Freigegebene Vorlage mit gewählter Akte verwenden.</p>'
  html+=lv?lvEditor():area('body',template?'Vorlagentext':'Text / OCR',r.body)
  if(!lv&&!template&&editable())html+=bar(fileInput+btn('ocr','Datei auslesen')+btn('class','Automatisch zuordnen'))
  if(!lv&&has600(r))html+=bar(btn('preview','Vorschau · Seite 1')+btn('original','Original laden')+btn('reocr','Als OCR-Entwurf übernehmen'))+'<img id="image600" alt="Dokumentvorschau" hidden>'
  if(r.meta.extra?.lot)html+='<pre>'+h(protocol600(r.meta.extra.lot))+'</pre>'+btn('record','Protokoll als PDF')
  html+=bar((editable()?btn('save',r.doc?'Neue Version speichern':'Entwurf speichern','',true):'')+
   (template&&r.state==='approved'?btn('use','Vorlage verwenden'):'')+(!lv&&!template?btn('from','LV aus Text'):'')+btn('back','Zur Liste'))
  paint(card(lv?'Leistungsverzeichnis':template?'Vorlageneditor':r.doc?'Dokumentvorschau':'Neues Dokument',html)+review())
  if(!editable())for(const k of ['title','category','body'])if(el(k))el(k).readOnly=true
  if(lv)drawLines()
 }
 function classify(){
  const text=val('body')+'\n'+val('title'),found=auto600(jobs,text)
  el('category').value=category600(text)
  if(!r.doc){job=found;el('job').value=job;get('.work600 > .bar600:nth-child(2)').innerHTML=jobSelect()+(job?btn('zip','Akte als ZIP')+btn('pdf','Akte als PDF'):'')}
  return r.doc?'Kategorie ermittelt. Die bestehende Akte bleibt erhalten.':found?'Akte eindeutig erkannt. Zuordnung und Text vor dem Speichern prüfen.':'Keine eindeutige Aktennummer. Akte manuell wählen.'
 }
 async function scan(file,lv=false){
  check600(file?.size&&file.size<=4194304,'Bitte eine Datei bis 4 MiB wählen.')
  let result
  try{result=await readFile390(file,note)}catch{check600(false,'Datei nicht lesbar. PDF ohne aktive Inhalte bis 12 Seiten, JPEG oder PNG wählen.')}
  safe();check600(!result.truncated,'Text länger als 48.000 Zeichen. Datei aufteilen.')
  dirty=true
  if(lv){el('source').value=result.body;return extract()}
  upload={data:gwFileBase64(new Uint8Array(await file.arrayBuffer())),filename:file.name}
  if(!val('title'))el('title').value=file.name.slice(0,180)
  el('body').value=result.body
  get('#image600')?.setAttribute('hidden','')
  return classify()+' '+(result.quality.length?'OCR · '+result.quality.join(' / ')+' %':'PDF-Text')
 }
 async function save(){
  const lv=r.kind==='lv',template=r.kind==='template'
  check600(editable()&&(template||active()),'Akte wählen oder aktuellen Entwurf öffnen.')
  if(lv){sync();validate600(lines)}
  const data={job:template?null:job,doc:r.doc,rev:r.rev,kind:r.kind,title:val('title'),category:lv?'Leistungsverzeichnis':val('category'),
   body:lv?lines.map(x=>x.oz+' '+x.name+' · '+x.qty+' '+x.unit+' '+(x.price||'')+'\n'+(x.long||'')).join('\n'):val('body'),
   extra:lv?{lines,trade:val('trade'),region:val('region')}:{},...upload}
  check600(data.title.length>=2&&data.body&&data.body.length<=48000&&data.category.length>=2,'Titel, Kategorie und Text bis 48.000 Zeichen prüfen.')
  if(!confirm((template?'Vorlage':jobLabel(active()))+' · Als internen Entwurf speichern?'))return
  const out=await call('save',{...data,confirm:'yes'})
  await show({...data,...out,src:'studio'});return 'Gespeichert · Version '+out.rev
 }
 function lvEditor(){
  const extra=r.meta.extra||{}
  return (editable()?area('source','Quelltext · z. B. Boden verlegen 25 m²')+
   bar(btn('source','Aus Auftragsakte')+btn('extract','Positionen erkennen')+fileInput+btn('scan','PDF / OCR auswerten'))+
   bar(field('gaeb','GAEB XML · X81 bis X84','','file','accept=".xml,.x81,.x82,.x83,.x84"')+btn('import','Einlesen')):'')+
   '<p>Teilumfang · Positionen, Ordnungszahlen, Texte, Mengen, Einheiten und Preise. X84 wird mit den geöffneten Positionen abgeglichen. Vor Weitergabe prüfen.</p>'+
   '<div id="lines600"></div>'+bar((editable()?btn('add','Position ergänzen'):'')+sel('phase','GAEB-Export',['81','82','83','84'].map(x=>[x,'X'+x]),'83')+btn('xml','XML laden'))+
   grid(field('trade','Gewerk',extra.trade||active()?.trade)+field('region','Region',extra.region||active()?.region)+field('deadline','Angebotsfrist',nextDay580(today,14),'date'))+
   bar(btn('suggest','Bieter ermitteln'))+'<div id="firms600"></div>'
 }
 function drawLines(){
  get('#lines600').innerHTML=lines.map((l,i)=>'<fieldset><legend>Position '+(i+1)+'</legend>'+grid(field('oz'+i,'OZ',l.oz)+field('name'+i,'Leistung',l.name)+field('qty'+i,'Menge',l.qty)+sel('unit'+i,'Einheit',L.units.map(u=>[u,u]),l.unit)+field('price'+i,'EP in €',l.price))+
   '<details><summary>Langtext</summary>'+area('long'+i,'Beschreibung',l.long,8000)+'</details>'+(editable()?btn('remove','Entfernen',i):'')+'</fieldset>').join('')
  if(!editable())for(const f of dlg.querySelectorAll('fieldset'))f.disabled=true
 }
 function sync(){
  lines=lines.map((l,i)=>({...l,...Object.fromEntries(['oz','name','qty','unit','price','long'].map(k=>[k,['qty','price'].includes(k)?val(k+i).replace(',','.'):val(k+i)]))}))
 }
 function setLines(next){
  check600(next.length&&next.length<=100,'Keine verwertbaren Positionen oder mehr als 100. Mengen und Einheiten prüfen.')
  if(lines.length&&!confirm('Positionen im Editor ersetzen?'))return
  lines=next.map((l,i)=>({oz:String(i+1),...l}));drawLines();dirty=true
  return lines.length+' Positionen übernommen. Vollständigkeit mit der Quelle abgleichen.'
 }
 function extract(){return setLines(L.extract(val('source')))}
 async function bidders(){
  check600(active()&&val('trade')&&val('region'),'Akte, Gewerk und Region wählen.')
  const network=await call('firms',{},'gw_network580'),book=await tenderTools480.rpc55('overview')
  safe()
  const site=network.jobs.find(j=>j.id===job)
  suggestions=network.rows.map(m=>{
   const entry=book.partners.find(x=>x.partner===m.id),result=match580(m,site,val('trade'),today)
   if(!entry)result.reasons.push('Kein Portalzugang')
   else result.reasons.push(...L.score(entry,val('trade'),val('region'),today).reasons)
   return result
  }).sort((a,b)=>a.reasons.length-b.reasons.length||b.score-a.score)
  get('#firms600').innerHTML='<p>Vorschläge nach Radius, Kapazität, Bewertungen, Termintreue und Antwortzeit. Fehlende Messwerte erhalten keine Punkte.</p>'+
   suggestions.map(({m,reasons,warnings,score,distance,slots})=>'<label class="opt600"><input name="bidder" type="checkbox" value="'+h(m.id)+'" '+(reasons.length?'disabled':'')+'>'+h(m.name+' · '+(reasons.length?[...new Set(reasons)].join(', '):Math.round(score)+' / 100 · '+distance.toFixed(1)+' km · '+slots+' frei')+' '+warnings.join(', '))+'</label>').join('')+
   (suggestions.some(x=>!x.reasons.length)?btn('publish','Im Testportal bereitstellen'):'Kein geeigneter Betrieb.')
 }
 async function publish(){
  sync();validate600(lines)
  const partners=[...dlg.querySelectorAll('[name=bidder]:checked')].map(e=>e.value)
  check600(partners.length&&partners.length<=30&&val('title')&&val('deadline')>today,'Titel, Frist und 1 bis 30 geeignete Bieter prüfen.')
  const reduced=lines.map(l=>({name:l.oz+' '+l.name,qty:l.qty,unit:l.unit}))
  check600(!L.validate(reduced).length,'Positionsnamen inklusive OZ auf 150 Zeichen begrenzen.')
  if(!confirm('Nur OZ, Kurztext, Menge und Einheit für '+partners.length+' ausgewählte Testkonten bereitstellen? Kein Versand.'))return
  await tenderTools480.rpc55('publish',{job,title:val('title'),region:val('region'),trade:val('trade'),partners,lines:reduced,deadline:val('deadline'),confirmed:'on'})
  safe();await load('lots');return 'Testlos angelegt.'
 }
 function tender(id){
  const pool=lots.filter(x=>!job||x.job===job)
  t=pool.find(x=>x.id===id)||pool[0]
  if(!t)return paint(card('Vergabe','Keine Testlose in dieser Auswahl. '+btn('tab','LV erstellen','lv')))
  const usable=t.bids.filter(b=>b.cleared&&L.valid(b,t,today)),last=t.rounds.filter(x=>x.action==='matrix').at(-1)?.data
  const winner=last?.ranking[0],locked=t.cancelled||t.notes.some(x=>x.action==='award')
  const rows=t.lines.map((l,i)=>{
   const ref=region600(t,l,lots)
   return [h(l.name),h(l.qty+' '+l.unit),h(ref.median==null?'– ('+ref.n+')':money600(ref.median)+' ('+ref.n+')'),...t.bids.map(b=>{
    const p=b.prices?.[i];return p?money600(p)+' / '+money600(total600(l.qty,p)):'–'
   })]
  })
  const head=card(t.trade+' · '+t.region,bar(sel('lot','Los',pool.map(x=>[x.id,x.title+' · '+x.deadline]),t.id)+btn('record','Vergabeprotokoll PDF'))+
   '<p>Einheits- und Gesamtpreis je Position. Regionaler Median ab drei verschiedenen Betrieben mit früheren Angeboten für dieselbe Leistung, Einheit, Region und dasselbe Gewerk.</p>'+
   table(['Leistung','Menge','Region · EP (n)',...t.bids.map(b=>b.name)],rows.concat([['Angebotssumme','','',...t.bids.map(b=>h(money600(b.total)+' · '+(usable.includes(b)?'wertbar':b.state==='Angebot'?'gesperrt / ungeprüft':b.state)))]])))
  const rank=last?card('Letzte Bewertung · vor jeder Entscheidung erneut geprüft',table(['Rang','Betrieb','Wertungssumme','Punkte'],last.ranking.map((b,i)=>[i+1,h(b.name),money600(b.value),b.points]))):''
  const audit=card('Verlauf · nur Testbetrieb','<pre>'+h(protocol600(t))+'</pre>')
  const prior=t.trail.at(-1),rec=prior?.action==='recommend',weights=last?.weights||[50,25,15,10]
  const number=(k,l,v,max)=>field(k,l,v,'number','min="0" max="'+max+'" step="1"')
  const matrix=card('Vergabematrix · 100 %',grid(['Preis','Qualität','Termin','Service'].map((l,i)=>number('w'+i,l+' %',weights[i],100)).join(''))+
   '<p>Preisanteil nach Verhältnis zum günstigsten Wert. Übrige Kriterien mit 0 bis 10 Punkten bewerten. Der letzte Verhandlungsstand ersetzt den Grundpreis. Nachträge werden addiert.</p>'+
   usable.map(b=>grid('<strong>'+h(b.name)+'</strong>'+['Qualität','Termin','Service'].map((l,i)=>number('m'+i+b.partner,l,last?.ranking.find(x=>x.partner===b.partner)?.marks[i]??'',10)).join(''))).join(''))
  const choices=t.bids.filter(b=>rec?b.partner===prior.data.partner:usable.includes(b))
  const actions=card('Entscheidung vorbereiten',grid(sel('partner','Bieter',choices.map(x=>[x.partner,x.name]),winner?.partner)+field('amount','Betrag in € · Nachtrag auch negativ'))+area('note','Begründung / Gesprächsnotiz · 4–500 Zeichen','',500)+
   (rec?bar(btn('withdraw','Empfehlung zurückziehen')+btn('award','Testvergabe protokollieren','',true)):
   bar(btn('negotiate','Ziel festhalten')+btn('offer','Verhandelten Grundpreis erfassen')+btn('addendum','Nachtrag buchen')+btn('shortlist','Vormerken')+btn('matrix','Matrix speichern','',true)+btn('recommend','Platz 1 empfehlen')))+
   '<p>Erst vormerken, dann Matrix speichern und Platz 1 empfehlen. Keine Beauftragung, keine Zahlung und kein Versand.</p>')
  paint(head+rank+(locked?'<p>Abgeschlossen oder abgebrochen.</p>':(usable.length?matrix:'')+(rec||usable.length?actions:''))+audit)
 }
 async function decision(op){
  const p={job:t.job,lot:t.id,partner:val('partner'),confirm:'yes',note:val('note'),bids:t.bids,audit:t.trail.at(-1)?.id||'0',noteRev:t.notes.at(-1)?.id||'0',rev:t.rounds.length}
  check600(p.note.length>=4,'Eine Begründung mit mindestens vier Zeichen eingeben.')
  if(['matrix','recommend','award'].includes(op)){
   const score=k=>{check600(/^\d{1,3}$/.test(val(k)),'Bitte alle Noten und Gewichte ausfüllen.');return +val(k)}
   p.weights=[0,1,2,3].map(i=>score('w'+i))
   p.marks=Object.fromEntries(t.bids.filter(b=>el('m0'+b.partner)).map(b=>[b.partner,[0,1,2].map(i=>score('m'+i+b.partner))]))
   if(op==='recommend')check600(t.trail.some(x=>x.action==='shortlist'&&x.data.partner===p.partner),'Diesen Bieter zuerst vormerken.')
  }
  if(['negotiate','offer','addendum'].includes(op)){
   check600(/^-?\d{1,9}([,.]\d{1,2})?$/.test(val('amount')),'Betrag mit höchstens zwei Nachkommastellen eingeben.')
   p.amount=Math.round(+val('amount').replace(',','.')*100)
   check600(p.amount>0||op==='addendum'&&p.amount<0,'Betrag prüfen.')
  }
  if(!confirm(event600[op]+' intern dokumentieren? Keine rechtsverbindliche Vergabe.'))return
  await call(op,p)
  await load('lots',t.id);return 'Gespeichert · '+event600[op]
 }
 async function load(next,id){
  tab=next;r=null;upload=null;lines=[];t=null
  get('#title600').textContent=names600[tab]
  if(tab==='sales'||tab==='rules')return growth.open(tab)
  if(tab==='finance'||tab==='mail')return control.open(tab)
  if(tab==='lots'){lots=(await call('lots')).lots;tender(id)}
  else if(tab==='lv'){r=fresh('lv');r.title=active()?.title||'';editor()}
  else await library()
 }
 const control=create620({get job(){return job},get jobs(){return jobs},get today(){return today},select:(next,id)=>{tab=next;job=id;get('#title600').textContent=names600[tab]},paint,h,card,grid,bar,field,btn,area,sel,table,call,safe,el,val,get,discard,jobLabel,dlg})
 const growth=create640({get job(){return job},get jobs(){return jobs},paint,h,card,grid,bar,field,btn,area,sel,table,call,safe,el,val,get,discard,jobLabel,dlg})
 async function run(k,v){
  if(k.startsWith('g-'))return growth.run(k.slice(2),v)
  if(k.startsWith('c-'))return control.run(k.slice(2),v)
  if(['close','tab','back','reload','version','use','submit','return','approve','reocr'].includes(k)&&!discard())return
  if(k==='close')return dlg.close()
  if(k==='tab'||k==='back'||k==='reload'){query=category='';return load(k==='tab'?v:tab==='lv'&&k==='back'?'docs':tab)}
  if(k==='search'){query=val('q');category=val('categoryFilter');return library()}
  if(k==='new'){r=fresh(tab==='templates'?'template':'document');editor();return}
  if(k==='open')return show(list[v])
  if(k==='version')return show(versions()[+val('version')])
  if(k==='diff'){
   const old=await call('read',key(rows[+val('compare')]))
   get('#diff600').textContent=changes390(old.body||'',el('body')?.value??r.body??'');return
  }
  if(k==='use'){
   const j=active();check600(j,'Zuerst Akte wählen.')
   const values={Projekt:j.title,Ort:j.region,Aktennummer:j.numbers?.order_number||j.numbers?.inquiry_number,Datum:day560(today)}
   const fill=s=>s.replace(/\{\{(\w+)\}\}/g,(all,k)=>values[k]||all)
   r={...fresh('document'),body:fill(r.body),title:fill(r.title),category:r.category};tab='docs';editor();dirty=true;return
  }
  if(k==='class'){dirty=true;return classify()}
  if(k==='ocr'||k==='scan')return scan(el('file').files[0],k==='scan')
  if(['original','preview','reocr'].includes(k)){
   const bytes=await binary(r),type=mime600(bytes)
   if(r.src==='artifact'&&r.rev!=='pdf_preview'&&k!=='original')return 'XML-Text steht im Vorschaufeld.'
   if(k==='preview')return pages600(bytes,img=>{safe();get('#image600').src=img;get('#image600').hidden=false},true)
   const file=new File([bytes],r.meta.filename||r.title,{type})
   if(k==='original')return download400(file,'Original-'+r.doc+(({'application/pdf':'.pdf','image/jpeg':'.jpg','image/png':'.png'})[type]||'.bin'))
   r={...fresh('document'),title:r.title};editor();return scan(file)
  }
  if(k==='save')return save()
  if(['submit','return','approve'].includes(k)){
   const reason=val('reason');check600(reason.length>=4,'Prüfvermerk ergänzen.')
   if(!confirm('Internen Prüfstand speichern?'))return
   const x=await call(k,{...key(r),confirm:'yes',note:reason})
   await show({...r,...x});return 'Prüfstand gespeichert.'
  }
  if(k==='from'){const text=val('body');await load('lv');el('source').value=text;return extract()}
  if(k==='source'){
   check600(active(),'Bitte eine Akte wählen.')
   const s=await call('source',{job})
   el('source').value=s.text||''
   return s.lv?.positions?.length?setLines(s.lv.positions.map(x=>({name:x.title,qty:x.quantity,unit:L.unit(x.unit)}))):extract()
  }
  if(k==='extract')return extract()
  if(k==='import'){
   const f=el('gaeb').files[0];check600(f?.size<=1000000,'XML bis 1 MB wählen.')
   sync();return setLines(parse600(await f.text(),lines))
  }
  if(k==='xml'){sync();return download400(new Blob([xml600(lines,val('title'),val('phase'))],{type:'application/xml'}),'Leistungsverzeichnis.x'+val('phase'))}
  if(k==='add'||k==='remove'){
   sync();dirty=true
   if(k==='add'){check600(lines.length<100,'Höchstens 100 Positionen.');lines.push({oz:String(lines.length+1),unit:'Stk'})}
   else lines.splice(+v,1)
   drawLines();return
  }
  if(k==='suggest')return bidders()
  if(k==='publish')return publish()
  if(k==='record'){
   const x=t||r.meta.extra.lot
   const file=await print600('Vergabeprotokoll',[[x.title,protocol600(x)],['Prüfdaten',JSON.stringify(x,null,2)]])
   safe();download400(file,'Vergabe-'+x.id+'.pdf');return
  }
  if(k==='pdf'||k==='zip'){
   if(!confirm('Private Akte mit ggf. ungeprüften Anfrageanhängen · '+jobLabel(active())+' mit Kontaktdaten lokal herunterladen? Sicher ablegen.'))return
   const data=await call('packet',{job},'gw_control620')
   const blob=await packet600(data,k==='zip',binary,safe,note)
   safe();await ownerSessionCheck();safe();download400(blob,'Akte-'+job+'.'+k)
   return data.documents.length+' Dokumentstände exportiert.'
  }
  if(event600[k])return decision(k)
 }
 dlg.onclick=e=>{
  const b=e.target.closest('[data-do600]')
  if(b){e.stopPropagation();act(()=>run(b.dataset.do600,b.dataset.v))}
 }
 dlg.onchange=e=>{
  const k=e.target.name
  if(k==='job'||k==='lot')act(async()=>{
   if(k==='job'&&r&&(!r.doc||r.kind==='template')){
    job=val(k);get('.work600 > .bar600:nth-child(2)').innerHTML=jobSelect()+(job?btn('zip','Akte als ZIP')+btn('pdf','Akte als PDF'):'');if(get('#firms600'))get('#firms600').replaceChildren()
    if(tab==='lv'&&active()){el('trade').value=active().trade||'';el('region').value=active().region||'';if(!val('title'))el('title').value=active().title}
    return
   }
   if(!discard()){el(k).value=k==='job'?job:t.id;return}
   if(k==='job')job=val(k)
   return load(tab,k==='lot'?val(k):null)
  })
 }
 act(async()=>{
  const idx=await call('index');jobs=idx.jobs;today=idx.today
  if(!active())job=''
  await load(tab)
 })
}
