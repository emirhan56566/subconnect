async function rpc29(name,data,edge=false){
 const r=await fetch(base+(edge?'/functions/v1/':'/rest/v1/rpc/')+name,{method:'POST',headers:{apikey:cfg.publishableKey,Authorization:'Bearer '+token,'Content-Type':'application/json'},cache:'no-store',body:JSON.stringify(data)})
 const v=await r.json()
 if(!r.ok)throw Error(v.error||v.message||'Anmeldung prüfen')
 return v
}
function save29(blob,name){
 const link=document.createElement('a');link.download=name;link.href=URL.createObjectURL(blob);link.click();setTimeout(()=>URL.revokeObjectURL(link.href),30000)
}
;(()=>{
const E=x=>esc(String(x??'')),button=(key,title,id='')=>'<button type="button" data-post="'+key+'" data-id="'+E(id)+'">'+E(title)+'</button>'
const date=x=>new Date(x).toLocaleString('de-DE',{dateStyle:'short',timeStyle:'short',timeZone:'Europe/Berlin'})
const choose=(rows)=>rows.map(([v,l])=>'<option value="'+E(v)+'">'+E(l)+'</option>').join('')
const check='<label><input type="checkbox" required name="confirmed"> Testdaten und Zuordnung geprüft</label>'
const note='<label>Prüfvermerk<input name="note" minlength="3" maxlength="500" required></label>'
const file='<label>PDF, JPEG oder PNG · max. 2 MiB<input name="file" type="file" accept=".pdf,.png,.jpg,.jpeg"></label>'
const bytes=s=>Uint8Array.from(atob(s),x=>x.charCodeAt(0))
const states={'Eingang':['Geprüft','Erledigt'],'Geprüft':['Erledigt'],'Entwurf':['Intern geprüft','Verworfen'],'Intern geprüft':['Testversand','Verworfen'],'Testversand':['Testzustellung','Testfehler']}
const zoho=d=>rpc29('gw-zoho29',d,true)
const plain=html=>{
 const t=document.createElement('template');t.innerHTML=html
 t.content.querySelectorAll('script,style,svg,noscript,iframe').forEach(e=>e.remove())
 t.content.querySelectorAll('br,div,p,li,tr').forEach(e=>e.append('\n'))
 return t.content.textContent.trim()
}
async function encode(f){
 if(f.size>2097152)throw Error('Anlage größer als 2 MiB')
 let b=new Uint8Array(await f.arrayBuffer())
 if(!gwFileCheck(b,f.type,f.name))throw Error('Dateityp, Inhalt oder Endung prüfen')
 return {filename:f.name,mime:f.type,data:gwFileBase64(b),sha256:await gwFileHash(b)}
}
const drafts40={
 'Unterlagen anfordern':'Guten Tag,\n\nfür die weitere Bearbeitung fehlen uns noch folgende Unterlagen: [Unterlagen]. Bitte reichen Sie diese bis [Datum] über das Portal nach.',
 'Termin abstimmen':'Guten Tag,\n\nfür [Anlass] schlagen wir den [Datum] um [Uhrzeit] vor. Bitte bestätigen Sie den Termin oder nennen Sie uns eine Alternative.',
 'Rückmeldung zum Angebot':'Guten Tag,\n\nbitte prüfen Sie das Angebot [Referenz] einschließlich der Leistungsbeschreibung. Welche Fragen dürfen wir für Sie klären?',
 'Reklamation aufnehmen':'Guten Tag,\n\nwir haben Ihre Rückmeldung zu [Thema] erhalten. Wir prüfen den Vorgang und melden uns bis [Datum] zum weiteren Vorgehen.'
}
class Post extends HTMLElement{
 connectedCallback(){
 this.job=this.getAttribute('job')
 this.addEventListener('change',e=>{
 e.stopPropagation()
 const el=e.target
 if(el.name==='draft40'&&el.value){
 const body=el.form.elements.body
 if(!body.value.trim()||confirm('Bisherigen Entwurf ersetzen?')){body.value=drafts40[el.value];body.focus()}
 el.value=''}})
 this.onclick=e=>{e.stopPropagation();let b=e.target.closest('button[data-post]');if(b)this.run(b,()=>this.act(b.dataset.post,b.dataset.id))}
 this.onsubmit=e=>{e.preventDefault();e.stopPropagation();this.run(e.submitter,()=>this.submit29(e.target))}
 this.load()
 }
 api(p_op,p_data={}){return rpc29('gw_post29',{p_job:this.job,p_op,p_data})}
 status(v){this.querySelector('[role=status]').textContent=v}
 async run(b,fn){if(b)b.disabled=true;this.status('Wird verarbeitet …')
 try{await fn();if(this.querySelector('[role=status]').textContent==='Wird verarbeitet …')this.status('')}
 catch(e){this.status(e.message);this.querySelector('[role=status]').scrollIntoView({block:'nearest'})}finally{if(b)b.disabled=false}}
 async load(msg=''){
 try{this.d=await this.api('list')}catch(e){this.innerHTML='<p>Post & Dokumente · '+E(e.message)+'</p>';return}
 let {messages,files,owner}=this.d
 this.remote=null
 this.innerHTML=`<style>gw-post{display:block;color:#19354a;margin:16px 0;overflow-wrap:anywhere;min-width:0}gw-post>details,gw-post article{border:1px solid #d5e0e6;background:white;padding:15px;border-radius:12px;margin:10px 0}gw-post summary{font-weight:650;cursor:pointer}gw-post p{white-space:pre-wrap}gw-post .p29{display:flex;flex-wrap:wrap;gap:6px;margin:12px 0}gw-post button{background:#115965;color:white;border:0;border-radius:8px;padding:10px;cursor:pointer;white-space:normal}gw-post label{display:block;margin:10px 0}gw-post input:not([type=checkbox]),gw-post select,gw-post textarea{display:block;box-sizing:border-box;width:100%;padding:10px;border:1px solid #b5c9d2;background:white;color:#19354a;border-radius:8px}gw-post small{color:#426175}gw-post [role=status]{color:#964412;font-weight:600}gw-post b{color:#106056}gw-post button:disabled{opacity:.55}</style>
 <details ${msg?'open':''}><summary>Post & Dokumente · ${messages.length} Nachrichten · ${files.length} Anlagen</summary>
 <p>Testakte · Kein Kundenversand. Nur die gesondert bestätigte Testmail an das Inhaberpostfach verlässt das System.</p>
 <div class="p29">${button('in','Eingang erfassen')+button('out','Entwurf schreiben')+button('upload','Datei ablegen')+(owner?button('zoho','Zoho-Testpostfach'):'')}</div>
 <p role="status">${E(msg)}</p><section data-compose></section>
 <label>Post und Anlagen durchsuchen<input type="search" placeholder="Betreff, Adresse, Text oder Dateiname"></label>
 <section data-list></section></details>`
 this.querySelector('input[type=search]').oninput=e=>this.list(e.target.value)
 this.list('')
 }
 list(q){
 let {messages,files,owner}=this.d,hit=x=>x.toLowerCase().includes(q.toLowerCase())
 this.querySelector('[data-list]').innerHTML='<h3>Nachrichten</h3>'+ (messages.filter(m=>hit([m.address,m.subject,m.body,m.history[0].state].join(' '))).map(m=>{
 let h=m.history[0],choices=(states[h.state]||[]).filter(s=>owner||s!=='Intern geprüft'),f=files.find(t=>t.id===m.attachment)
 return `<article><b>${E(h.state)}</b> · ${date(m.created)}<h4>${E(m.subject)}</h4><small>${m.kind==='in'?'Von':'An'} ${E(m.address)} ${m.parent?'· Antwort':''} ${m.task?m.done_at?'· Aufgabe erledigt':'· Wiedervorlage in Schritt 32':''}</small>
 <p>${E(m.body)}</p><div class="p29">${m.kind==='in'?button('reply','Antwort entwerfen',m.id):button('copy','Als neuen Entwurf öffnen',m.id)}${button('pdf','PDF-Entwurf',m.id)}${owner&&h.state==='Intern geprüft'?button('send29','Echte Testmail nur an mein Inhaberpostfach',m.id):''}${owner&&h.state.startsWith('Testpostfach · ')?button('sync29','Zustellstatus abrufen',m.id):''}${f&&f.state!=='withdrawn'?button('download',f.filename,f.id):''}</div>
 <details><summary>Verlauf und Status</summary>${m.history.map(i=>'<p>'+date(i.created)+' · '+E(i.state)+' · '+E(i.note)+'</p>').join('')}
 ${choices.length?'<form data-kind="state" data-id="'+m.id+'"><select name="state">'+choose(choices.map(k=>[k,k]))+'</select>'+note+check+'<button>Status dokumentieren</button></form>':''}</details></article>`
 }).join('')||'<p>Keine passenden Nachrichten.</p>')+'<h3>Dokumentenablage</h3>'+ (files.filter(f=>hit(f.filename+' '+f.source_note)).map(f=>`<article><b>${E(({reviewed:'Geprüft',open:'Prüfung offen',rejected:'Abgelehnt',withdrawn:'Zurückgezogen'})[f.state])}</b> · ${Math.ceil(f.size/1024)} KiB<p>${E(f.filename)} · ${E(f.source_note)}<br>${E(f.note)}</p>
 ${f.state!=='withdrawn'?button('download','Herunterladen',f.id)+(owner?'<details><summary>Prüfung dokumentieren</summary><form data-kind="review" data-id="'+f.id+'"><select name="state"><option value="reviewed">Geprüft</option><option value="rejected">Ablehnen</option><option value="withdrawn">Zurückziehen</option></select>'+note+check+'<button>Prüfung speichern</button></form></details>':''):''}</article>`).join('')||'<p>Keine passenden Anlagen.</p>')+'<small>Anzeige der letzten 100 Nachrichten und 150 Anlagen.</small>'
 }
 async act(k,id){
 let m=this.d.messages.find(x=>x.id===id),area=this.querySelector('[data-compose]')
 if(k==='send29'||k==='sync29'){
 if(k==='send29'&&!confirm('Echte Testmail mit dem angezeigten Inhalt und ggf. der geprüften Anlage ausschließlich an das bestätigte Inhaberpostfach senden?'))return
 let r=await rpc29('gw-delivery29',{id,op:k==='send29'?'send':'status',confirmed:true},true)
 return this.load('Testpostfach · '+r.status)}
 if(k==='download'){let f=await this.api('download',{file:id});return save29(new Blob([bytes(f.data)],{type:'application/octet-stream'}),f.name)}
 if(k==='pdf')return save29(new Blob([gwDraftPdf([{title:m.subject,body:m.address+'\n\n'+m.body,numbers:this.d.numbers,revision:m.history[0].id}])],{type:'application/pdf'}),'Gewerkora-Post.pdf')
 if(area.querySelector('form')&&k!=='cancel'&&!confirm('Aktuelle Eingabe verwerfen?'))return
 this.remote=null
 if(k==='cancel'){area.innerHTML='';return}
 if(k==='zoho'){
 let start=Number(id)||1
 this.rows=(await zoho({start})).rows
 area.innerHTML='<h3>Zoho · Testordner</h3>'+this.rows.map(x=>'<p>'+button('import',x.subject+' · '+x.address,x.id)+'</p>').join('')+(start>1?button('zoho','Zurück',start-20):'')+(this.rows.length===20?button('zoho','Weiter',start+20):'')+button('cancel','Schließen');return
 }
 if(k==='import'){
 m=this.rows.find(x=>x.id===id)
 let match=await this.api('match',{address:m.address,subject:m.subject})
 if(match.job&&match.job!==this.job)throw Error('Die Nachricht gehört vermutlich zu einer anderen Akte. Zuordnung prüfen.')
 let data=await zoho({id});this.remote=data.files;this.remoteId=id
 m={...m,body:plain(data.html),ref:'zoho-'+id}
 this.status(match.job?'Passende Akte gefunden. Inhalt und Anlage prüfen.':'Keine eindeutige Zuordnung. Vor dem Speichern manuell prüfen.')
 }
 let incoming=['in','import'].includes(k)
 area.innerHTML='<article><h3>'+(incoming?'Eingang prüfen':k==='upload'?'Anlage archivieren':'Interner Entwurf')+'</h3><form data-kind="'+(incoming?'in':k==='upload'?'upload':'out')+'" data-parent="'+(k==='reply'?id:'')+'">'+
 (k==='upload'?file+note:(incoming?'<label>Nachrichten-ID<input name="ref" required minlength="3" maxlength="254" value="'+E(m?.ref||'')+'"></label>':'')+
 (incoming?'':'<label>Lokale Vorlage · Platzhalter vor Freigabe prüfen<select name="draft40">'+choose([['','Vorlage wählen'],...Object.keys(drafts40).map(x=>[x,x])])+'</select></label>')+
 '<label>'+(incoming?'Von':'An')+'<input type="email" name="address" required value="'+E(m?.address)+'"></label><label>Betreff<input name="subject" required maxlength="200" value="'+E((k==='reply'?'AW: ':'')+(m?.subject||''))+'"></label><label>Nachricht<textarea name="body" required rows="7" maxlength="30000">'+E(k==='reply'?'Guten Tag,\n\nvielen Dank für Ihre Nachricht.\n\nFreundliche Grüße\nGewerkora':m?.body)+'</textarea></label><label>Wiedervorlage als Pflichtaufgabe<input type="date" name="due" min="'+berlinDate()+'"></label>'+
 (incoming?(this.remote?'<label>Eine Anlage übernehmen<select name="remote">'+choose([['','Ohne Anlage'],...this.remote.map(t=>[t.id,t.name])])+'</select></label>':file):'<label>Geprüfte Anlage<select name="attachment">'+choose([['','Ohne Anlage'],...this.d.files.filter(f=>f.state==='reviewed').map(t=>[t.id,t.filename])])+'</select></label>'))+
 check+'<button>Intern speichern</button>'+button('cancel','Abbrechen')+'</form></article>'
 area.scrollIntoView({block:'nearest'})
 }
 async submit29(f){
 let k=f.dataset.kind,id=f.dataset.id,d=Object.fromEntries(new FormData(f)),upload=d.file
 delete d.draft40
 if(k==='out'&&/\[(Unterlagen|Datum|Uhrzeit|Anlass|Referenz|Thema)\]/.test(d.body))throw Error('Bitte die Platzhalter der Vorlage ausfüllen.')
 delete d.file;d.confirmed=true
 if(d.remote){
 let meta=this.remote.find(x=>x.id===d.remote)
 let r=await zoho({id:this.remoteId,file:d.remote})
 let type=({pdf:'application/pdf',png:'image/png',jpg:'image/jpeg',jpeg:'image/jpeg'})[meta.name.toLowerCase().split('.').pop()]
 upload=new File([bytes(r.data)],meta.name,{type:type||''})
 }
 if(upload?.size)d.upload=await encode(upload)
 if(k==='upload'&&!d.upload)throw Error('Bitte Datei auswählen.')
 if(d.attachment)d.file=d.attachment
 if(f.dataset.parent)d.parent=f.dataset.parent
 if(k==='state'){d.id=id;d.rev=this.d.messages.find(x=>x.id===id).history[0].id}
 if(k==='review'){k=d.state;d.file=id;d.expected=this.d.files.find(x=>x.id===id).rev}
 let res=await this.api(k,d)
 if(res.task&&this.closest('gw-team'))return this.closest('gw-team').load('Post mit Wiedervorlage gespeichert. Schritt 32 aktualisiert.')
 await this.load('Intern gespeichert.')
 }
}
customElements.define('gw-post',Post)
})()
