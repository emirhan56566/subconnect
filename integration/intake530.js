// R530. Test data only. Project details can be saved per tab, files stay in memory.
const fields530=['trade','zip','customer_type','title','start','budget','description','scope530','choice530','detail530','urgency','deadline','impact530']
const detailKeys530=['scope530','choice530','detail530']
const pending530={files:[],reading:false,saved:false,epoch:0,timers:{},status:null}
const draftKey530=()=> 'gw530-'+requestKind
const canSave530=()=> !token&&!gwPrivateAccess&&!pilotGuest()
function reset530(){
 Object.assign(pending530,{files:[],reading:false,saved:false,epoch:pending530.epoch+1,status:null,retry:null})
 guestStatusResult=''
}
function forget530(key=draftKey530()){
 clearTimeout(pending530.timers[key])
 try{sessionStorage.removeItem(key)}catch{}
}
function read530(){
 if(!canSave530())return
 try{
  const k=draftKey530(),r=JSON.parse(sessionStorage.getItem(k))
  if(!r||!(r.exp>Date.now())||r.exp>Date.now()+7200000){forget530();return}
  clearTimeout(pending530.timers[k])
  pending530.timers[k]=setTimeout(()=>forget530(k),r.exp-Date.now())
  return Object.fromEntries(fields530.filter(n=>typeof r.data[n]==='string').map(n=>[n,r.data[n]]))
 }catch{}
}
function remember530(box){
 if(!pending530.saved||!canSave530())return
 try{
  const key=draftKey530(),data=Object.fromEntries(fields530.map(k=>[k,projectDraft[k]]))
  sessionStorage.setItem(key,JSON.stringify({data,exp:Date.now()+7200000}))
  clearTimeout(pending530.timers[key])
  pending530.timers[key]=setTimeout(()=>forget530(key),7200000)
  box.textContent='Projektdaten im Tab gespeichert.'
 }catch{box.textContent='Speicherung in diesem Browser nicht möglich.'}
}
function questions530(d){
 const q=trades27[oldTrades().indexOf(d.trade)]
 if(!q)return ''
 return `<fieldset><legend>${esc(d.trade)} · Rückfragen</legend><small>Optional. Unbekannte Angaben können offen bleiben.</small>
 ${oldField(q[0],'scope530',d.scope530,'text',false,'maxlength="145"')}<small>${esc(q[1])}</small>
 ${oldSelect(q[2],'choice530',['Offen','Ja','Nein'],d.choice530||'Offen')}
 <div data-more530 ${d.choice530==='Ja'?'':'hidden'}>${oldField(q[3],'detail530',d.detail530,'text',false,'maxlength="100"')}</div></fieldset>`
}
function priority530(d,now=Date.now()){
 const sos=requestKind==='sos'
 let h=sos?({'Heute':12,'Innerhalb von 24 Stunden':24,'Innerhalb von 48 Stunden':48,'Innerhalb einer Woche':168})[d.urgency]
 :({'Ab sofort':24,'Innerhalb von 14 Tagen':336,'Innerhalb eines Monats':744,'Flexibel':Infinity})[d.start]
 if(sos&&d.deadline)h=Math.min(h??Infinity,(new Date(d.deadline).getTime()-now)/3600000)
 if(sos&&d.impact530==='Kompletter Ausfall')return 'Sehr hoch · kompletter Ausfall'
 if(h==null)return 'Bitte Zeitfenster auswählen'
 return (h<=12?'Sehr hoch':h<=24?'Hoch':h<=48||sos&&d.impact530==='Teilweise eingeschränkt'?'Erhöht':'Planbar')+' · '+(sos?'nach Frist und Auswirkung':'nach Wunschbeginn')
}
function description530(d){
 const q=trades27[oldTrades().indexOf(d.trade)]
 return [d.description?.trim(),d.scope530&&q&&q[0]+' '+d.scope530,
 d.choice530&&q&&d.choice530!=='Offen'&&q[2]+' '+d.choice530,
 d.choice530==='Ja'&&d.detail530&&q&&q[3]+': '+d.detail530,
 requestKind==='sos'&&'Auswirkung: '+d.impact530,
 'Priorität (Vorschlag): '+priority530(d)].filter(Boolean).join('\n')
}
function contact530(d,sos){
 return `<h3>Kontakt</h3>${!pilotGuest()?'<p class="hint530">Nur fiktive Testdaten verwenden. Beispiel für Gäste ohne Code<br>TEST-Muster · test@example.invalid · 0000000000</p>':''}
 ${oldField('Name / Firma','name',d.name,'text',true,'maxlength="120"')}
 ${(!token||pilotGuest())?oldField('E-Mail','email',d.email,'email',true,'maxlength="254"'):'<p>Wir verwenden Ihre bestätigte Konto-E-Mail.</p>'}
 ${oldField(sos?'Rückrufnummer':'Telefon (optional)','phone',d.phone,'tel',sos,'maxlength="40"')}
 ${(!token||pilotGuest())?((pilotGuest()?'':guestCodeField(true))+publicTestModeField()):''}
 ${oldPrivacy()}`
}
function pick530(){
 if(pilotGuest()||gwPrivateAccess)return ''
 return `<fieldset><legend>Fotos und Unterlagen</legend><small>Optional · bis zu 3 Testdateien, jeweils maximal 1 MiB. PDF, JPEG oder PNG. Nur für diese Testakte. Bei Vorschau kein Upload.</small>
 <label class="picker530">Dateien auswählen<input type="file" multiple accept=".jpg,.jpeg,.png,.pdf,image/jpeg,image/png,application/pdf" data-files530></label>
 <div data-list530></div><p role="status" data-info530></p></fieldset>`
}
function restoredRequest(){
 const a=$('#app'),d=projectDraft,sos=requestKind==='sos',step=projectStep
 const labels=sos?['Einsatz','Kontakt']:['Einsatzort','Projekt','Übersicht','Kontakt']
 const last=step===labels.length-1,stored=read530()
 const where=oldSelect('Benötigtes Gewerk','trade',oldTrades(),d.trade)+oldField('Einsatz-PLZ','zip',d.zip,'text',true,'pattern="[0-9]{5}" maxlength="5" autocomplete="postal-code" inputmode="numeric"')
 let body=''
 if(step===0)body=where+(sos?
 oldSelect('Wann benötigen Sie Hilfe?','urgency',['Heute','Innerhalb von 24 Stunden','Innerhalb von 48 Stunden','Innerhalb einer Woche'],d.urgency)+
 oldSelect('Auswirkung','impact530',['Kompletter Ausfall','Teilweise eingeschränkt','Keine Einschränkung','Noch unklar'],d.impact530)+
 oldField('Spätester Einsatzbeginn (Ortszeit)','deadline',d.deadline,'datetime-local',true)+
 oldArea('Was ist passiert?','description',d.description)+'<div data-questions530>'+questions530(d)+'</div>'+pick530()
 :oldSelect('Auftraggeber','customer_type',['Bauunternehmen / Generalunternehmer','Gewerbeunternehmen','Hausverwaltung','Privatperson','Sonstige'],d.customer_type))
 if(step===1&&!sos)body=oldField('Projekttitel','title',d.title,'text',true,'maxlength="120"')+
 oldSelect('Gewünschter Beginn','start',['Ab sofort','Innerhalb von 14 Tagen','Innerhalb eines Monats','Flexibel'],d.start)+
 oldField('Budget in € (optional)','budget',d.budget,'number',false,'min="0.01" max="100000000" step="0.01" inputmode="decimal"')+
 oldArea('Leistungsbeschreibung','description',d.description)+'<gw-assist161></gw-assist161>'+questions530(d)+pick530()
 if(last||step===2){
  body=`<div class="summary530"><strong>${esc(d.trade)} · ${esc(d.zip)}</strong><p>${esc(sos?d.urgency+' · '+d.deadline.replace('T',' '):d.title+' · '+d.start)}</p>
  ${d.customer_type?esc(d.customer_type):''}${d.budget?' · '+esc(d.budget)+' €':''}
  <p class="details">${esc(description530(d))}</p>${pending530.files.length?'Anhänge ausgewählt · '+pending530.files.length:''}
  <button type="button" class="alt" data-edit530="${sos?0:1}">Angaben ändern</button></div>`+(last?contact530(d,sos):'<p>Es wurden noch keine Betriebe kontaktiert.</p>')
 }
 a.innerHTML=`<article id="intake530" class="wizard-panel ${sos?'urgent530':''}">
 <div class="heading530"><span>${sos?'SOS-Anfrage':'Projektanfrage'}</span><small>R530 · ${step+1} / ${labels.length}</small></div>
 <div class="steps530">${labels.map((l,i)=>`<button type="button" data-edit530="${i}" ${i>=step?'disabled':''} ${step===i?'aria-current="step"':''} data-past="${i<step}">${l}</button>`).join('')}</div>
 <h2 tabindex="-1">${last?'Wie erreichen wir Sie?':sos?'Wo wird Hilfe benötigt?':['Wo findet das Projekt statt?','Was ist geplant?','Stimmen Ihre Angaben?'][step]}</h2>
 ${sos?'<p class="hint530">Kein Notrufdienst. Bei akuter Gefahr 112 wählen. Keine garantierte Einsatzzeit.</p>':''}
 ${canSave530()?`<aside><label><input type="checkbox" data-save530 ${pending530.saved?'checked':''}> Entwurf in diesem Tab behalten</label>
 <small>2 Stunden ab letzter Eingabe. Ohne Kontaktdatenfelder, Dateien und Codes. Bitte keine persönlichen Angaben im Freitext eintragen.</small>
 <div data-draft530 role="status"></div>${stored&&!pending530.saved?'<button type="button" class="alt" data-restore530>Entwurf fortsetzen</button><button type="button" class="alt" data-delete530>Entwurf löschen</button>':''}</aside>`:''}
 <form data-form="${sos?'restored_sos':'restored_step'}" novalidate>
 ${body}
 ${!last&&(sos||step===1)?'<output class="hint530" data-rank530></output>':''}
 <gw-preflight></gw-preflight><div data-error530 tabindex="-1" role="alert"></div>
 <div class="buttons530">${step?`<button type="button" class="alt" data-edit530="${step-1}">Zurück</button>`:''}
 <button type="submit">${last?(pilotGuest()?'Unverbindlich anfragen':'Testanfrage absenden'):'Weiter →'}</button></div></form></article>`
 bind530(a.querySelector('#intake530'),sos,last)
}
function collect530(f){
 const d=projectDraft
 for(const k of [...fields530,'name','phone','email','public_mode']){
  const el=f.elements.namedItem(k)
  if(el&&!el.disabled)d[k]=el.value
 }
 if(d.choice530!=='Ja')delete d.detail530
}
function bind530(root,sos,last){
 const f=root.querySelector('form'),el=f.elements,find=s=>root.querySelector(s)
 const error=find('[data-error530]'),saved=find('[data-draft530]'),check=find('[data-save530]')
 root.querySelectorAll('[data-edit530]').forEach(b=>b.onclick=()=>{
  if(busy||pending530.reading)return
  collect530(f);projectStep=+b.dataset.edit530;restoredRequest()
 })
 if(check){
  check.onchange=()=>{
   pending530.saved=check.checked
   if(!check.checked){forget530();saved.textContent='Entwurf gelöscht.'}
   else{collect530(f);remember530(saved)}
   find('[data-restore530]')?.remove();find('[data-delete530]')?.remove()
  }
  const restore=find('[data-restore530]')
  if(restore){
   find('[data-delete530]').onclick=()=>{forget530();restore.remove();find('[data-delete530]').remove();saved.textContent='Entwurf gelöscht.'}
   restore.onclick=()=>{
    if(busy||pending530.reading)return
    const data=read530()
    if(!data){saved.textContent='Entwurf abgelaufen.';return}
    reset530();pending530.saved=true;projectDraft=data;projectStep=0;restoredRequest()
   }
  }
 }
 const update=e=>{
  if(el.trade&&projectDraft.trade!==el.trade.value){
   for(const n of detailKeys530)delete projectDraft[n]
   projectDraft.trade=el.trade.value
   if(sos)find('[data-questions530]').innerHTML=questions530(projectDraft)
  }
  if(el.choice530){
   const hide=el.choice530.value!=='Ja'
   find('[data-more530]').hidden=hide;el.detail530.disabled=hide
   if(hide)el.detail530.value=''
  }
  collect530(f)
  if(e&&fields530.includes(e.target.name))remember530(saved)
  if(e){error.textContent='';f.removeAttribute('data-confirmed530')}
  const rank=find('[data-rank530]')
  if(rank)rank.textContent='Priorität (Vorschlag) · '+priority530(projectDraft)
  const preview=el.public_mode?.value==='preview'
  if(last&&!pilotGuest())find('[type=submit]').textContent=preview?'Vorschau erstellen':sos?'SOS-Testanfrage absenden':'Testanfrage absenden'
  for(const x of el)if(x.willValidate&&x.name){
   x.setCustomValidity('');x.removeAttribute('aria-invalid')
   if(x.required&&x.type!=='checkbox'&&!x.value.trim())x.setCustomValidity('Bitte ausfüllen.')
  }
  if(el.zip?.value==='00000')el.zip.setCustomValidity('Bitte eine gültige fünfstellige PLZ angeben.')
  if(el.deadline?.value&&new Date(el.deadline.value).getTime()<=Date.now())el.deadline.setCustomValidity('Bitte einen zukünftigen Zeitpunkt wählen.')
  if(el.description&&description530(projectDraft).length>1600)el.description.setCustomValidity('Beschreibung und Antworten bitte um '+(description530(projectDraft).length-1600)+' Zeichen kürzen.')
  if(el.phone?.value&&!/^[0-9+() /.-]{3,40}$/.test(el.phone.value.trim()))el.phone.setCustomValidity('Rufnummer mit Vorwahl prüfen.')
  if(el.guest_code)el.guest_code.disabled=preview
  if(el.guest_code?.value&&!preview&&!el.guest_code.validity.valid)el.guest_code.setCustomValidity('Der Gastcode besteht aus 64 Zeichen (0–9 und a–f).')
  if(last&&!token&&!pilotGuest()&&!preview&&!el.guest_code.value){
   if(!/^TEST-[A-Za-z0-9 _.-]{1,114}$/.test(el.name.value.trim()))el.name.setCustomValidity('Testname erforderlich, z. B. TEST-Muster.')
   if(!/^[a-z0-9._+-]{1,64}@example\.invalid$/i.test(el.email.value.trim()))el.email.setCustomValidity('Für den Test z. B. test@example.invalid verwenden.')
   if(el.phone.value&&!/^0{6,15}$/.test(el.phone.value))el.phone.setCustomValidity('Für den Test 6 bis 15 Nullen eingeben.')
  }
 }
 f.addEventListener('input',update,true);f.addEventListener('change',update,true)
 update();bindFiles530(f)
 f.addEventListener('submit',e=>{
  update()
  const bad=[...el].filter(x=>x.willValidate&&!x.validity.valid)
  if(bad.length||pending530.reading||busy){
   e.preventDefault();e.stopPropagation()
   for(const x of bad)x.setAttribute('aria-invalid','true')
   error.textContent=bad.length?bad[0].validationMessage:'Bitte kurz warten.'
   bad[0]?.focus();bad[0]?.reportValidity()
  }
 })
 root.scrollIntoView({block:'start'});find('h2').focus({preventScroll:true})
}
function list530(f){
 const box=f.querySelector('[data-list530]')
 if(!box)return
 box.innerHTML=pending530.files.map((x,i)=>`<div>${x.type==='pdf'?'<strong>PDF</strong>':`<img alt="Vorschau" src="data:image/${x.type};base64,${x.data}">`}<span>${esc(x.name)} · ${Math.ceil(x.size/1024)} KiB</span><button type="button" class="alt" aria-label="Anhang ${i+1} entfernen" data-remove530="${i}">Entfernen</button></div>`).join('')
 box.querySelectorAll('button').forEach(b=>b.onclick=()=>{
  if(pending530.reading||busy)return
  pending530.files.splice(+b.dataset.remove530,1);list530(f);f.querySelector('[data-info530]').textContent='Anhang entfernt.'
 })
}
function bindFiles530(f){
 const picker=f.querySelector('[data-files530]'),info=f.querySelector('[data-info530]')
 if(!picker)return
 list530(f)
 picker.onchange=async()=>{
  if(pending530.reading||busy)return
  const files=Array.from(picker.files),epoch=pending530.epoch
  pending530.reading=true;picker.disabled=true;info.textContent='Dateien werden geprüft …'
  const notes=[]
  try{
   for(const file of files){
    if(pending530.files.length>=3){notes.push('Maximal drei Anhänge.');break}
    if(file.size<10||file.size>1048576){notes.push('Dateigröße prüfen (max. 1 MiB).');continue}
    const data=await new Promise((ok,no)=>{const reader=new FileReader()
     reader.onerror=no;reader.onload=()=>ok(reader.result.split(',')[1]);reader.readAsDataURL(file)})
    if(pending530.epoch!==epoch)return
    const head=atob(data.slice(0,12))
    const type=head.startsWith('%PDF-')?'pdf':head.startsWith('\xff\xd8\xff')?'jpeg':head.startsWith('\x89PNG\r\n\x1a\n')?'png':''
    if(!type||file.name.split('.').pop().toLowerCase().replace(/^jpg$/,'jpeg')!==type){notes.push('Dateiinhalt oder Endung ungültig.');continue}
    if(pending530.files.some(x=>x.data===data)){notes.push('Datei bereits ausgewählt.');continue}
    pending530.files.push({type,data,name:file.name,size:file.size})
   }
   list530(f);info.textContent=notes.join(' ')||'Auswahl übernommen.'
  }catch{info.textContent='Datei nicht lesbar. Bitte erneut auswählen.'}
  finally{if(pending530.epoch===epoch)pending530.reading=false;picker.value='';picker.disabled=false}
 }
}
async function uploaded530(r){
 const files=pending530.files,epoch=pending530.epoch
 const x=await http('/rest/v1/rpc/gw_attach530',{p_job:r.id,p_code:r.guest?r.trackingCode||pending530.retry?.code||'':'',
 p_files:files.map(({type,data})=>({type,data}))},!r.guest)
 if(x?.count!==files.length||epoch!==pending530.epoch)throw Error('upload')
 r.uploaded530=x.count;pending530.files=[];pending530.retry=null
}
function receipt530(){
 const r=requestReceipt,box=$('#app .wizard-panel')
 if(!box||!r||r.contact)return
 box.classList.add('result530')
 if(r.id)box.insertAdjacentHTML('afterbegin',progress530({status:'pending',pilot:r.pilot,stage:'new'}))
 if(r.uploaded530)box.insertAdjacentHTML('beforeend',`<p role="status">${r.uploaded530} Anhänge in der Testakte gespeichert.</p>`)
 if(r.id&&pending530.retry?.id===r.id){
  box.insertAdjacentHTML('beforeend','<div class="hint530" role="alert">Anfrage gespeichert. Upload noch unbestätigt. Bitte nur die Anhänge innerhalb von 30 Minuten erneut übertragen. Beim Verlassen gehen offene Anhänge verloren.<button type="button" data-retry530>Upload wiederholen</button></div>')
  const retry=box.querySelector('[data-retry530]')
  retry.onclick=async()=>{
   if(busy||retry.disabled)return
   retry.disabled=true
   try{await uploaded530(r);if(retry.isConnected){showReceipt();receipt530()}}
   catch{retry.textContent='Nicht bestätigt · nochmal versuchen';retry.disabled=false}
  }
 }
 if(!r.id&&projectDraft.trade)box.insertAdjacentHTML('beforeend','<button type="button" data-preview530>Vorschau bearbeiten</button>')
 const edit=box.querySelector('[data-preview530]')
 if(edit)edit.onclick=()=>run(async()=>{view='request';requestReceipt=null;return ''})
}
async function fingerprint530(p){
 const raw=JSON.stringify([requestKind,p.trade,p.zip,p.title,p.description,p.email,p.phone,p.name,p.start,p.urgency,p.deadline,p.budget].map(v=>String(v||'').trim().replace(/\s+/g,' ').toLowerCase()))
 return 'gw530.seen.'+Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',new TextEncoder().encode(raw))),n=>n.toString(16).padStart(2,'0')).join('')
}
async function submit530(f,d){
 const sos=requestKind==='sos',error=f.querySelector('[data-error530]')
 const warn=msg=>{error.textContent=msg;error.focus();error.scrollIntoView({block:'center'});throw Error('intake530')}
 if(projectStep<(sos?1:3)){projectStep++;return ''}
 if(sos&&!(new Date(projectDraft.deadline).getTime()>Date.now()))warn('Einsatzbeginn verstrichen. Bitte die Angaben ändern.')
 const p={...projectDraft,...d,description:description530(projectDraft)}
 for(const k of ['name','email','title','phone'])if(p[k])p[k]=p[k].trim()
 const preview=!token&&!pilotGuest()&&p.public_mode==='preview'
 if(pending530.files.length&&(pilotGuest()||gwPrivateAccess))warn('Eingangsmodus geändert. Bitte die Anfrage neu beginnen.')
 const key=preview||pilotGuest()?'':await fingerprint530(p)
 if(key){
  let seen=false
  try{seen=Number(sessionStorage.getItem(key))>Date.now()}catch{}
  if(seen&&f.dataset.confirmed530!==key){
   f.dataset.confirmed530=key
   warn('Eine gleichlautende Anfrage wurde in diesem Tab bereits gesendet. Status prüfen oder zum bewussten erneuten Senden nochmals bestätigen.')
  }
 }
 try{
  /* ORIGINAL_TRANSPORT */
 }catch{warn('Eingang nicht bestätigt. Bitte Testdaten, Gastcode, Tageslimit und Verbindung prüfen. Ihre Eingaben bleiben erhalten.')}
 if(!preview){
  try{if(key)sessionStorage.setItem(key,String(Date.now()+86400000))}catch{}
  if(pending530.files.length){
   pending530.retry={id:requestReceipt.id,code:p.guest_code}
   try{await uploaded530(requestReceipt)}catch{}
  }
  if(pending530.saved)forget530()
  gwFunnel('sent');clear27();projectDraft={};publicTestKey='';publicTestPayload=''
 }
 view='receipt';return ''
}

function progress530(result){
 if(!result)return ''
 const end={rejected:'Beendet',expired:'Abgelaufen',disputed:'Klärung erforderlich'}[result.status]
 const stages=result.pilot?['Eingang','Bedarf','Suche','Kontakt','Angebote','Abschluss']:['Eingang','Offen','Auswahl','Freigabe','Vertrag','Bezahlt','Freigabe der Zahlung']
 const idx=result.pilot?['new','clarify','research','contact','offer_review','done'].indexOf(result.stage):
 ['pending','open','selection','approved','contracted','paid','released'].indexOf(result.status)
 if(end||idx<0)return `<div class="summary530" role="status">${end||esc(opsStages[result.stage]||'Kein Fortschrittswert verfügbar')}</div>`
 return `<section class="summary530" role="status"><strong>${esc(stages[idx])}</strong> · Stufe ${idx+1} von ${stages.length}
 <progress aria-label="Bearbeitungsstand" max="${stages.length}" value="${idx+1}"></progress>
 <small>${esc(stages.join(' → '))}</small></section>`
}
async function track530(f,d,guest){
 pending530.status=null;guestStatusResult='';requestReceipt=null
 try{
  const result=guest?await guestIntake('guest_status',{code:d.code}):await rpc('track_test_request',{id:d.id})
  if(!result?.status)throw Error('missing')
  const label=result.pilot?(result.status==='rejected'?'Anfrage beendet':opsStages[result.stage]||'Anfrage eingegangen'):t(result.status)
  guestStatusResult=[erpNumberLabel(result),label].filter(Boolean).join(' · ')
  pending530.status={status:result.status,stage:result.stage,pilot:result.pilot}
 }catch{guestStatusResult='Keine Bestätigung. Bitte Code, Gültigkeit und Verbindung prüfen.'}
 return ''
}
customElements.define('gw-inbox530',class extends HTMLElement{
 connectedCallback(){
  if(!profile?.owner)return
  const p_job=this.getAttribute('job')
  this.innerHTML='<button type="button" class="alt">Anfrageanhänge und Dubletten prüfen</button><div aria-live="polite"></div>'
  const box=this.lastElementChild
  this.firstElementChild.onclick=async()=>{
   box.textContent='Prüfe …'
   try{
    const info=await ownerActionRpc('gw_inbox530',{p_job,p_slot:0})
    if(!this.isConnected)return
    box.textContent=info.duplicate?'Ähnliche Testanfrage innerhalb der vorherigen 24 Stunden. Bitte vor Bearbeitung vergleichen.':'Keine übereinstimmende Testanfrage innerhalb der vorherigen 24 Stunden.'
    if(!info.files.length){box.append(' Keine Anfrageanhänge.');return}
    const note=document.createElement('p');note.textContent='Externe Testdateien ohne Virenprüfung. Vor dem Öffnen prüfen.';box.append(note)
    for(const x of info.files){
     const b=document.createElement('button');b.type='button';b.className='alt'
     b.textContent='Anlage '+x.slot+' · '+x.type.toUpperCase()+' · '+Math.ceil(x.size/1024)+' KiB herunterladen'
     b.onclick=async()=>{
      b.disabled=true
      try{
       const r=await ownerActionRpc('gw_inbox530',{p_job,p_slot:x.slot})
       if(!b.isConnected)return
       const url=URL.createObjectURL(new Blob([Uint8Array.from(atob(r.data),c=>c.charCodeAt(0))],{type:'application/octet-stream'}))
       const link=document.createElement('a');link.download='Anlage-'+x.slot+'.'+x.type;link.href=url;link.click()
       setTimeout(()=>URL.revokeObjectURL(url),20000)
      }catch{note.textContent='Download gesperrt. Sitzung und Zugriff prüfen.'}finally{b.disabled=false}
     }
     box.append(b)
    }
   }catch{box.textContent='Prüfung nicht verfügbar. Freischaltung und Sitzung prüfen.'}
  }
 }
})
