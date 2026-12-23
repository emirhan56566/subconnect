;(()=>{
const safe=v=>esc(String(v??'')),btn=(op,t)=>'<button type="button" class="alt" data-a161="'+op+'">'+safe(t)+'</button>'
const check=(k,label,on)=>'<label><input type="checkbox" data-v="'+k+'" '+(on?'checked':'')+'> '+safe(label)+'</label>'
const questions={contact:['Kontakt bestätigt',10],scope:['Leistung geklärt',20],budget:['Budget geklärt',15],time:['Zeitraum geklärt',10],files:['Unterlagen vollständig',10],decision:['Entscheidungsbefugnis geklärt',10],intent:['Abschlussabsicht bestätigt',15],call:['Gespräch erfolgt',10],release:['Vermittlung freigegeben',0]}
const reasons={empty161:'Kein verfügbarer Betrieb mit passendem Ort und Gewerk. Bereitschaft und Nachweise prüfen.',guard161:'Kontakt, Leistung und Freigabe speichern. Laufende Einsatzfenster abwarten.',expired161:'Zeitfenster oder Kapazität erschöpft. Portal aktualisieren.',stale161:'Akte wurde geändert. Neu laden und Eingaben prüfen.',capacity161:'Freie Plätze und Ablaufdatum prüfen (maximal 90 Tage).',closed161:'Dieser Vorgang ist nicht mehr aktiv.',state161:'Aktion für diesen Stand gesperrt. Bitte aktualisieren.'}
async function rpc(op,p={}){
 const pub=op==='profiles'
 if(!ready||(!pub&&!token))throw Error('Anmeldung prüfen.')
 const res=await fetch(base+'/rest/v1/rpc/gw_flow161',{method:'POST',cache:'no-store',redirect:'error',headers:{apikey:cfg.publishableKey,'Content-Type':'application/json',...(!pub?{Authorization:'Bearer '+token}:{})},body:JSON.stringify({op,p})})
 const v=await res.json()
 if(!res.ok)throw Error(reasons[v.message]||'Zugriff oder Eingaben prüfen. Sitzung ggf. erneut bestätigen.')
 return v
}
class Box extends HTMLElement{
 connectedCallback(){
 this.classList.add('gw161');this.session=token
 this.onclick=e=>{const b=e.target.closest('[data-a161]');if(!b)return;e.stopPropagation();e.preventDefault();this.run(b.dataset.a161,b)}
 this.run('init')
 }
 disconnectedCallback(){clearInterval(this.timer)}
 async run(op,b){
 if(this.pending||!this.isConnected||this.session!==token)return
 this.pending=true;if(b)b.disabled=true
 try{this.notice('');await this.act(op,b)}catch(e){this.notice(e.message||'Verbindung prüfen. Bitte aktualisieren.')}
 finally{if(b)b.disabled=false;this.pending=false}
 }
 notice(s){let p=this.querySelector('[data-info161]');if(!p){p=document.createElement('p');p.dataset.info161='';p.setAttribute('role','status');this.append(p)}p.textContent=s}
 fields(){return Object.fromEntries([...this.querySelectorAll('[data-v]')].map(i=>[i.dataset.v,i.type==='checkbox'?i.checked:i.value.trim()]))}
}
class Case161 extends Box{
 async act(op){
 if(!profile?.owner||!gwWorkspace()||this.getAttribute('job')!==opsCase)return
 const job=opsCase,rev=this.state?.flow?.rev||0
 if(op==='next'){
 const step=gwProcessCurrent?.steps?.find(x=>!x.done)
 if(step&&gwProcessCurrent.job_id===job)gwWorkBack(step)
 else erpSwitchCaseTab('process')
 return
 }
 if(op==='init'){
 const step=gwProcessCurrent?.steps?.find(x=>!x.done)
 this.innerHTML='<div class="row">'+btn('next',step?'Weiter · '+step.title:'Prozessleitfaden')+btn('read','Qualifizierung, SOS & Unterschrift')+'</div><div data-panel></div>'
 return
 }
 const panel=this.querySelector('[data-panel]')
 if(op==='close'){panel.replaceChildren();clearInterval(this.timer);return}
 let message=''
 if(op!=='read'){
 let p={job,rev}
 if(op==='qualify')p.answers=this.fields()
 if(op==='sign'){
 const file=panel.querySelector('[type=file]').files[0],name=panel.querySelector('[data-name]').value.trim()
 if(!file||file.size>10000000||!name||!panel.querySelector('[data-sign]').checked)throw Error('PDF bis 10 MB, Name und Bestätigung erforderlich.')
 const bytes=await file.arrayBuffer()
 if(new TextDecoder().decode(bytes.slice(0,5))!=='%PDF-')throw Error('Bitte eine PDF-Datei auswählen.')
 p.hash=Array.from(new Uint8Array(await crypto.subtle.digest('SHA-256',bytes)),b=>b.toString(16).padStart(2,'0')).join('')
 p.name=name;p.confirm='yes'
 }
 if(op==='rate'){if(!panel.querySelector('[data-done]').checked)throw Error('Zuerst die Ausführung bestätigen.');p.rating=panel.querySelector('[data-stars]').value;p.done='yes'}
 if(!this.isConnected||this.session!==token)return
 await rpc(op,p);message='Gespeichert · '+({sign:'Testbestätigung protokolliert',dispatch:'Einsatz gestartet',stop:'Einsatz gestoppt',rate:'Bewertung erfasst',qualify:'Prüfung aktualisiert'}[op])
 }
 const s=await rpc('read',{job})
 if(!this.isConnected||this.session!==token)return
 this.state=s
 const f=s.flow||{},a=f.answers||{},done=f.rating
 const evt={qualify:'Prüfung',dispatch:'SOS gestartet',stop:'SOS gestoppt',take:'Angenommen',rate:'Ausführung bewertet',sign:'Testbestätigung'}
 panel.innerHTML='<div class="row"><b>Anfragequalität</b>'+btn('close','Schließen')+'</div><div class="grid161">'+Object.entries(questions).map(([k,[label]])=>check(k,label,a[k])).join('')+'</div><p data-score></p>'+btn('qualify','Prüfung speichern')+
 (s.kind==='sos'?'<h4>SOS · Testportal</h4><p>Nur Gewerk und Region an bis zu drei passende Bereitschaften. Je fünf Minuten. Keine externe Benachrichtigung.</p><div data-window></div>'+
 (done?'Erledigt · '+safe(done)+'/5':f.taken?'<label><input type="checkbox" data-done> Ausführung bestätigt</label><label>Interne Testbewertung<select data-stars>'+[5,4,3,2,1].map(n=>'<option>'+n+'</option>').join('')+'</select></label>'+btn('rate','Bewertung abschließen'):f.started?btn('stop','Einsatz stoppen'):btn('dispatch','Gespeicherte Freigabe verwenden und SOS starten')):'')+
 '<details><summary>Vertrag · digitale Testbestätigung</summary><p>Nur für Testunterlagen. Name, Konto, Zeitpunkt und PDF-Prüfsumme werden protokolliert. Das PDF bleibt lokal. Keine Identitätsprüfung oder rechtsverbindliche Signatur.</p><label>Testvertrag<input type="file" accept=".pdf"></label><label>Name<input data-name maxlength="90"></label><label><input type="checkbox" data-sign> Ich bestätige diesen Testvertrag.</label>'+btn('sign','Testbestätigung speichern')+'</details><details><summary>Verlauf ('+s.history.length+')</summary>'+s.history.map(h=>'<p>'+safe(evt[h.event])+' · '+safe(new Date(h.at).toLocaleString('de-DE'))+(h.hash?'<br>'+safe(h.name)+' · SHA-256 '+safe(h.hash):'')+'</p>').join('')+'</details>'
 const score=()=>{const v=this.fields(),n=Object.entries(questions).reduce((s,[k,[,w]])=>s+(v[k]?w:0),0)
 panel.querySelector('[data-score]').textContent=n+' / 100 · '+(!v.release||!v.contact||!v.scope?'Pflichtprüfung offen':n>=80?'Vermittlungsbereit':n>=60?'Angaben ergänzen':n>=40?'Rücksprache':'Prüfung nötig')+(JSON.stringify(Object.keys(v).filter(k=>v[k]))!==JSON.stringify(Object.keys(v).filter(k=>a[k]))?' · Ungespeichert':'')}
 panel.onchange=score;score();clearInterval(this.timer)
 const offset=Date.parse(s.now)-Date.now()
 if(f.started&&!done){
 const update=()=>{const n=Math.floor((Date.now()+offset-Date.parse(f.started))/300000)
 panel.querySelector('[data-window]').textContent=f.taken?'Angenommen · '+(s.partner||'Partner verknüpft'):n>=f.queue.length?'Keine Zusage · intern eskalieren. Einsatz stoppen und Ersatz prüfen.':'Zeitfenster '+(n+1)+' von '+f.queue.length+' · Stand über Schaltfläche oben aktualisieren'}
 update();this.timer=setInterval(update,10000)
 }
 this.notice(message)
 }
}
customElements.define('gw-case161',Case161)
class Partner161 extends Box{
 async act(op,b){
 if(op==='capacity'){const v=this.fields();if(v.alias.length<2||!v.until_day||v.capacity==='')throw Error('Testname, Plätze und Enddatum angeben.');await rpc(op,v)}
 if(op==='take')await rpc(op,{job:b.dataset.job})
 const d=await rpc('feed')
 if(!this.isConnected||this.session!==token)return
 if(op!=='poll'){
 const v=d.settings||{}
 this.innerHTML='<div data-calls></div><details><summary>Bereitschaft & öffentliches Testprofil</summary><p>Nur fiktive Daten. Die Region und das Gewerk stammen aus dem geprüften Profil.</p><label>Testname<input data-v="alias" maxlength="60" value="'+safe(v.alias)+'"></label><label>Plätze (max. '+safe(d.slots)+')<input type="number" min="0" max="'+safe(d.slots)+'" data-v="capacity" value="'+safe(v.capacity||0)+'"></label><label>Bis einschließlich<input type="date" data-v="until_day" value="'+safe(v.until_day)+'"></label>'+check('alerts','SOS-Auftragsalarm im Portal aktivieren',v.alerts)+check('listed','Testname, Gewerk, Region, freie Plätze und Testbewertung öffentlich anzeigen',v.listed)+btn('capacity','Einstellungen speichern')+'</details>'
 clearInterval(this.timer);this.timer=setInterval(()=>{if(!document.hidden)this.run('poll')},45000)
 }
 this.querySelector('[data-calls]').innerHTML=d.calls.map(x=>'<p>'+safe(x.trade)+' · '+safe(x.region)+' · '+(x.accepted?'Angenommen':'bis '+safe(new Date(x.expires).toLocaleTimeString('de-DE'))+' <button type="button" data-a161="take" data-job="'+safe(x.job)+'">SOS annehmen</button>')+'</p>').join('')||'Keine offenen SOS-Einsätze.'
 if(op==='capacity'||op==='take')this.notice('Gespeichert.')
 }
}
customElements.define('gw-partner161',Partner161)
class Profiles161 extends Box{
 async act(op){
 if(op==='init'){this.innerHTML=btn('profiles','Fachbetriebe & freie Plätze ansehen')+'<div data-list></div>';return}
 const a=await rpc('profiles')
 this.querySelector('[data-list]').innerHTML='<p>Freigegebene Testprofile · interne Testbewertungen</p>'+ (a.map(x=>'<article><b>'+safe(x.display)+'</b><p>'+safe(x.trade)+' · '+safe(x.region)+' · '+safe(x.free)+' Plätze</p>Geprüft · '+(x.reviews?safe(x.stars)+' / 5 ('+safe(x.reviews)+')':'Noch keine Bewertung')+'</article>').join('')||'Noch keine freiwillig veröffentlichten Testprofile.')
 }
}
customElements.define('gw-profiles161',Profiles161)
// Local nearest-neighbour classifier trained on the trade catalogue.
// Character trigrams support compounds. No customer description leaves this form.
function classify(input){
 const grams=text=>{
  const v=new Map()
  for(const word of String(text).toLowerCase().match(/[a-zäöüß]{3,}/g)||[]){
   const padded=' '+word+' '
   for(let i=0;i<word.length;i++){const k=padded.slice(i,i+3);v.set(k,(v.get(k)||0)+1)}
  }
  return v
 }
 const samples=homeTradeInfo.flatMap(([name,desc])=>[name,...desc.split(',')].map(t=>({name,v:grams(t)})))
 const freq=new Map()
 for(const {v} of samples)for(const k of v.keys())freq.set(k,(freq.get(k)||0)+1)
 function normalize(v){
  let norm=0
  for(const [k,n] of v){const w=(1+Math.log(n))*Math.log(1+samples.length/(freq.get(k)||1));v.set(k,w);norm+=w*w}
  for(const [k,n] of v)v.set(k,n/Math.sqrt(norm))
  return v
 }
 const query=normalize(grams(input))
 return samples.map(({name,v})=>({name,weight:[...normalize(v)].reduce((s,[k,w])=>s+w*(query.get(k)||0),0)})).sort((a,b)=>b.weight-a.weight)[0]
}
class Assist161 extends Box{
 async act(op){
 const form=this.closest('form'),area=form?.querySelector('[name=description]')
 if(!area)return
 if(op==='init'){
 this.innerHTML='<details><summary>Gewerkora Assist · Projekt beschreiben</summary><p>Leistungsbeschreibung oben ausfüllen oder über die Tastatur diktieren. Die Vorschläge werden auf diesem Gerät erstellt.</p>'+btn('ask','Rückfragen ermitteln')+'<div data-answers></div></details>';return
 }
 const box=this.querySelector('[data-answers]')
 if(op==='ask'){
 const text=area.value.trim()
 if(text.length<6)throw Error('Bitte zuerst die Leistung beschreiben.')
 const match=classify(text)
 const qs=[[/\d\s*(m²|m2|qm|stück|stk|meter)/i,'Welche Mengen oder Flächen?'],[/material|bauseits/i,'Wer stellt das Material?'],[/zugang|etage|geschoss|aufzug/i,'Wie ist der Zugang?'],[/entsorg|abtransport/i,'Sind Abbau oder Entsorgung nötig?']]
 if(/reinig/i.test(projectDraft.trade+' '+(match?.weight>=0.25?match.name:'')))qs.push([/wöchentlich|monatlich|einmalig/i,'Wie häufig soll gereinigt werden?'])
 if(/trockenbau|maler/i.test(projectDraft.trade+' '+(match?.weight>=0.25?match.name:'')))qs.push([/deckenhöhe|raumhöhe/i,'Wie hoch sind die Räume?'])
 this.source=area.value
 box.innerHTML='<p>'+(match?.weight>=0.25?'Mögliches Gewerk · '+safe(match.name):'Gewerk bitte prüfen')+' · Beginn und Budget bitte im Formular prüfen.</p>'+qs.filter(([re])=>!re.test(text)).map(([,label],i)=>'<label>'+safe(label)+'<input maxlength="180" data-v="'+i+'"></label>').join('')+btn('add','Antworten in Beschreibung übernehmen')
 return
 }
 if(this.source!==area.value)throw Error('Beschreibung geändert. Rückfragen neu ermitteln.')
 const addition=[...box.querySelectorAll('input')].filter(x=>x.value.trim()).map(x=>x.parentElement.textContent+' '+x.value.trim())
 if(!addition.length)throw Error('Keine neuen Antworten.')
 const out=[area.value,...addition].join('\n')
 if(area.maxLength>0&&out.length>area.maxLength)throw Error('Beschreibung zu lang. Bitte kürzen.')
 area.value=out;area.dispatchEvent(new Event('input',{bubbles:true}));box.replaceChildren();this.notice('Übernommen. Bitte vor dem Absenden prüfen.')
 }
}
customElements.define('gw-assist161',Assist161)
})()
