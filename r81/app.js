'use strict'
const $=q=>document.querySelector(q),e=(tag,text)=>{const a=document.createElement(tag);if(text!=null)a.textContent=text;return a}
let key='',state={},page='Aufträge',clock
const labels={body:'Inhalt',sender:'Absender',subject:'Betreff',attachments:'Anlagen',booking:'Buchungs-ID',received:'Erhalten',balance:'Restbetrag',reference:'Verwendungszweck',currency:'Währung',name:'Name / Firma',street:'Straße und Nr.',zip:'PLZ',city:'Ort',email:'E-Mail',vat:'USt-IdNr.',phone:'Telefon',iban:'IBAN',color:'Firmenfarbe',_file:'Datei',job:'Aktenzeichen',trade:'Gewerk',region:'Region',proof:'Nachweis / Freigabevermerk',status:'Status',amount:'Nettobetrag in EUR',date:'Datum',desc:'Leistung',number:'Rechnungsnummer',id:'Nachrichten-ID',start:'Beginn',end:'Gültig bis',slots:'Freie Kapazitäten',firm:'Betrieb',state:'Ergebnis',note:'Notiz',item:'Position',unit:'Einheit',plan:'Tarif',seats:'Plätze',leads:'Anfragen',source:'Kanal',text:'Beschreibung',prices:'Optional · Preisobjekt als JSON je ID',signature:'Signaturdatei P7S'}
const screens={
 'Aufträge':[['Auftrag erfassen','jobs','job name email street zip city trade region'],['Optionale ERP-Testübergabe · JSON für erfassten Auftrag','importcase','job _file'],['Pilotübergabe dokumentieren','handover','job proof status'],['Test-Datensätze','show','jobs imports handover']],
 'Finanzen':[['Testrechnung · 19 % · Leistungsdatum','invoice','job amount desc date'],['Empfänger prüfen und Testausgang befüllen','approve','number email'],['Bank-CSV · ID, Datum, Betrag, Waehrung, Verwendungszweck · Semikolon','bank','_file'],['Teilzahlung nach Prüfung zuordnen','allocate','booking number'],['Rechnungen und Bankabgleich','show','invoice bank outbox paid']],
 'Postfach':[['Nachricht importieren · EML','mail','_file'],['Vorschlag nach Prüfung übernehmen','assign','id job'],['Antwort als EML-Entwurf speichern','reply','id text'],['Nachrichten','show','mail drafts']],
 'Ausschreibung':[['Lokale KI · Text oder PDF, JPG, PNG','analysis','text? _file?'],['GAEB X83 / X84 lesen oder X84-Prüfentwurf erzeugen','gaeb','_file prices?'],['TED-Suchergebnisse als JSON importieren','ted','_file'],['Öffentliche Verfahren','show','public']],
 'Vergabe':[['Betrieb mit dokumentierter Freigabe erfassen oder aktualisieren','partner','firm trade region slots end proof'],['Freigegebene Bieter vorschlagen','match','job'],['Verhandlungsrunde · Wiedervorlage am','round','job firm amount date state note'],['Netzwerk und Verlauf','show','partners history']],
 'Preise':[['Einheitspreis eines Betriebs erfassen','price','firm region item unit amount date'],['Median der letzten 365 Tage berechnen','median','trade region item unit'],['Interne Preise','show','prices']],
 'Verträge':[['Getrennte CMS-Signatur prüfen · PDF + P7S','signature','job _file signature'],['Prüfprotokolle','show','checks']],
 'Abos':[['Testabo anlegen · monatliches Netto','sub','job plan amount seats start end'],['Lizenzplatz zuweisen','seat','job email'],['Künftige Abrechnung stoppen','cancel','job'],['Lizenzen','show','subscriptions seats']],
 'Marketing':[['Kanal aktualisieren · bisherige Gesamtkosten und Anfragen','channel','source amount leads'],['500 € Werbebudget','show','campaigns']],
 'Aufgaben':[['Abos, Testausgang und Erinnerungen aktualisieren','tick',''],['Fällige Prüfungen','show','tasks']],
 'Firma':[['Rechnungssteller · optional PNG/JPG als Logo','profile','name street zip city email phone vat iban color _file?']]
}
const names={drafts:'Antwortentwürfe',imports:'Importe zur Prüfung',jobs:'Aufträge',handover:'Übergaben',invoice:'Rechnungen',outbox:'Testausgang',bank:'Bankumsätze',paid:'Zugeordnet',mail:'Posteingang',public:'TED',partners:'Fachbetriebe',history:'Verhandlungsverlauf',prices:'Preise',checks:'Signaturen',subscriptions:'Abonnements',seats:'Plätze',campaigns:'Werbekanäle',tasks:'Aufgaben'}
Object.assign(labels,{views:'Aufrufe',clicks:'Klicks',active:'Aktiv',closed:'Erledigt',memberid:'Mitarbeiter-ID',role:'Rolle',docid:'Dokument-ID',choice:'Prüfergebnis',title:'Titel',certificate:'Nachweis',phase:'Anfragestatus',rates:'Einzelpreise in EUR, getrennt durch ;',code:'Anzeigencode',stage:'Anzeigenstatus',value:'Auftragswert netto',fixed:'Grundbetrag EUR',rate:'Vereinbarter Satz in %',actor:'Bearbeiter',action:'Aktion',current:'Aktuelle Version',due:'Fällig',author:'Erstellt von',reviewer:'Geprüft von',version:'Version',total:'Gesamt',cost:'Kosten',lines:'Positionen'})
const choices={role:['Vertrieb','Buchhaltung','Marketing','Projektleitung'],choice:['Freigegeben','Abgelehnt'],phase:['Recherchiert','Kontaktiert','Rückfrage','Angebot','Absage'],stage:['Geplant','Aktiv','Pausiert','Beendet'],state:['Offen','Einigung','Abgelehnt'],status:['Geprüft']}
Object.assign(names,{docs:'Dokumente',contacts:'Kontakte und Nachweise',pipeline:'Kontaktverlauf',ads:'Anzeigen',referrals:'Zuordnungen',tenders:'Verzeichnisse',bids:'Angebote',awards:'Interne Entscheidungen',members:'Team',events:'Aktivitäten'})
screens.Team=[['Mitarbeiter anlegen · Schlüssel einmalig sichern','member','email role end'],['Zugang sofort sperren','revoke','memberid'],['Team und Verlauf','show','members events']]
screens.Dokumente=[['PDF ablegen · gleicher Titel erzeugt Folgeversion','upload','job title _file'],['Zweite Person prüft die aktuelle Version','review','docid choice note'],['Akte und Versionen','show','docs']]
screens.Dokumente.unshift(['Abschlussnachweis aus dieser ERP-Akte übernehmen','proof81',''])
screens.Vergabe.push(['Ansprechpartner und Nachweis erfassen','contact','firm name email certificate end'],['Kontaktverlauf mit Wiedervorlage','pipeline','job firm phase note date'],['Betriebsakte','show','contacts pipeline'])
screens.Ausschreibung.push(['LV anlegen · je Zeile Leistung;Menge;Einheit','tender','job end text'],['Angebot je Betrieb','bid','job firm rates'],['Preisspiegel · Beträge in EUR','compare','job'],['Interne Auswahl · reserviert einen Platz','award','job firm note'],['Vergabestand','show','tenders bids awards'])
screens.Marketing.push(['Anzeigenreichweite aktualisieren','metrics','code views clicks'],['Anzeige erfassen oder aktualisieren','ad','source code title stage end'],['Anfrage zu aktiver Anzeige zuordnen','attribution','code job'],['Ergebnisse je Anzeige','show','ads referrals'])
screens.Postfach.splice(2,0,['Wiedervorlage einplanen','followup','id date note'],['Wiedervorlage abschließen','resolve','id'],['PDF-Anhänge in die bestätigte Akte übernehmen','archive','id'])
screens.Finanzen.unshift(['Testprovision · freigegebener „Abschlussnachweis“ und Übergabe erforderlich','commission','job docid value fixed rate date note'],['Rechnungsjournal als CSV','statement',''])
const euro=c=>new Intl.NumberFormat('de-DE',{style:'currency',currency:'EUR'}).format(c/100)
function download(data,name){
 const link=e('a');link.href=URL.createObjectURL(new Blob([data]));link.download=name;link.click();setTimeout(()=>URL.revokeObjectURL(link.href),10000)
}
async function request(op,data={}){
 const r=await fetch('/api',{method:'POST',headers:{Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify({op,data})})
 const v=await r.json();if(v.error)throw Error(v.error);return v.ok
}
async function act(op,data){
 $('#error').textContent='';$('#result').replaceChildren()
 try{
 const v=await request(op,data)
 if(op==='compare')for(const row of v)row.total=euro(row.total)
 if(v.file){download(Uint8Array.from(atob(v.file),x=>x.charCodeAt(0)),op==='statement'?'Rechnungsjournal.csv':data.type==='docs'?'Dokument.pdf':op==='gaeb'?'Pruefentwurf.x84':data.type==='pdf'?data.key+'.pdf':data.type==='invoice'?data.key+'.xml':'Nachricht.eml');return}
 if(['award','commission','revoke','review'].includes(op))for(const k of Object.keys(chosen))delete chosen[k]
 if(op!=='snapshot')state=await request('snapshot');else state=v
 $('#key').value='';$('#login').hidden=true;$('#inside').hidden=false
 draw()
 if(op!=='snapshot'){
 const box=$('#result');box.append(e('h2','Ergebnis'),e('pre',typeof v==='string'?'Gespeichert · '+v:JSON.stringify(v,null,2)))
 const rows=op==='analysis'?v.Positionen:op==='gaeb'?v:null
 if(rows?.length){const b=e('button','Positionen für Gewerkora exportieren');b.onclick=()=>download(JSON.stringify({schema:'gw-lv-80',lines:rows.map(({name,qty,unit})=>({name,qty,unit}))}),'Unterlagen.json');box.append(b)}
 box.scrollIntoView({block:'nearest'})
 }
 }catch(err){$('#error').textContent=err.message;$('#error').scrollIntoView({block:'nearest'})}
}
function show(root,table){
 const rows=Object.entries(state[table]);root.append(e('small',names[table]+' · '+rows.length))
 for(const [k,v] of rows){
 const details=e('details');details.append(e('summary',[k.length>35?k.slice(0,10)+'…':k,v.subject||v.name||v.status||v.action||v.firm||v.title,v.total?euro(v.total):''].filter(Boolean).join(' · ')))
 details.dataset.search=(k+' '+JSON.stringify(v)).toLowerCase()
 if(table==='docs'&&v.current)details.className=v.status==='Freigegeben'?'ok':'pending'
 const pre=e('pre');pre.textContent=Object.entries({Kennung:k,...v}).filter(([field])=>!['group','checksum'].includes(field)).map(([field,val])=>(labels[field]||field)+'   '+(['net','tax','total','amount','cost','received','balance'].includes(field)?euro(val):typeof val==='boolean'?(val?'Ja':'Nein'):val)).join('\n')
 details.append(pre)
 if(table==='mail'||table==='bank'){
 const b=e('button',table==='mail'?'Nachricht auswählen':'Buchungs-ID übernehmen')
 b.onclick=()=>{const fields=document.querySelectorAll(table==='mail'?'input[name=id]':'input[name=booking]');for(const f of fields)f.value=k
 if(table==='mail'&&v.job)$('#view input[name=job]').value=v.job
 fields[0]?.focus()};details.append(b)
 }
 if(['docs','members','jobs','partners','ads','invoice'].includes(table)){
 const b=e('button','In Formulare übernehmen')
 b.onclick=()=>{const fields={docs:{docid:k,job:v.job},members:{memberid:k},jobs:{job:k},partners:{firm:v.firm},ads:{code:k,source:v.source},invoice:{number:k,job:v.job}}[table]
 for(const [name,value] of Object.entries(fields)){for(const f of document.querySelectorAll('#view input[name='+name+']'))f.value=value;chosen[name]=value}
 b.textContent='Übernommen'};details.append(b)}
 if(table==='docs'){const b=e('button','PDF öffnen');b.onclick=()=>act('download',{type:'docs',key:k});details.append(b)}
 if(table==='invoice'){const b=e('button','PDF herunterladen');b.onclick=()=>act('download',{type:'pdf',key:k});details.append(b)}
 if(['invoice','mail','outbox','drafts'].includes(table)){const b=e('button',table==='invoice'?'UBL-Testdatei':'EML herunterladen');b.onclick=()=>act('download',{type:table,key:k});details.append(b)}
 root.append(details)
 }
 root.append(e('p'))
}
const chosen={}
function draw(){
 const visible=keys=>keys.split(' ').filter(k=>state.visible.includes(k))
 const tabs=Object.keys(screens).filter(name=>screens[name].some(([,op,keys])=>op==='show'?visible(keys).length:state.allowed.includes(op)))
 if(!tabs.includes(page))page=tabs[0]
 $('#bar h1').textContent=state.role+' · Übersicht'
 const p=state.profile.self||{}
 $('#brand').textContent=p.name||'Gewerkora';$('#logo').hidden=!p.logo;if(p.logo)$('#logo').src='data:image/png;base64,'+p.logo
 document.body.style.setProperty('--accent',p.color||'#116b61')
 const stats=$('#stats');stats.replaceChildren()
 const open=Object.values(state.invoice).filter(v=>v.status!=='Bezahlt').reduce((n,x)=>n+x.balance,0)
 for(const [label,value] of [['Aufträge',Object.keys(state.jobs).length],['Offen brutto',euro(open)],['Aufgaben',Object.keys(state.tasks).length],['Werbebudget übrig',state.budget+' €']]){
 if(!state.visible.includes({'Aufträge':'jobs','Offen brutto':'invoice','Aufgaben':'tasks','Werbebudget übrig':'campaigns'}[label]))continue
 const box=e('div');box.className='tile';box.append(e('small',label),e('b',value));stats.append(box)}
 const alerts=$('#alerts');alerts.replaceChildren()
 const date=new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Berlin'}).format(new Date())
 for(const [name,table,filter,title] of [
 ['Dokumente','docs',v=>v.current&&v.status==='Zur Prüfung','Dokumente zur Prüfung'],
 ['Vergabe','contacts',v=>v.status!=='Gültig','Nachweise prüfen'],
 ['Vergabe','pipeline',v=>v.Wiedervorlage,'Rückmeldungen fällig'],
 ['Finanzen','invoice',v=>v.status==='Überfällig','Überfällige Rechnungen'],
 ['Postfach','mail',v=>v.status!=='Bestätigt'||(!v.closed&&v.due<=date),'Nachrichten prüfen'],
 ['Marketing','ads',v=>v.status==='Aktiv'&&v.end<date,'Anzeigen abgelaufen']]){
 const n=Object.values(state[table]).filter(filter).length
 if(n){const b=e('button',n+' · '+title);b.onclick=()=>navigate(name);alerts.append(b)}
 }
 function navigate(name){page=name;$('#error').textContent='';$('#result').replaceChildren();draw()}
 const nav=$('nav');nav.replaceChildren()
 for(const name of tabs){const b=e('button',name);if(name===page)b.setAttribute('aria-current','page')
 b.onclick=()=>navigate(name);nav.append(b)}
 const root=$('#view');root.replaceChildren()
 const search=e('input');search.type='search';search.placeholder='Einträge in diesem Bereich suchen …';search.setAttribute('aria-label',search.placeholder)
 search.oninput=()=>{for(const r of root.querySelectorAll('details[data-search]'))r.hidden=!r.dataset.search.includes(search.value.toLowerCase().trim())}
 root.append(search)
 nav.querySelector('[aria-current]')?.scrollIntoView({block:'nearest',inline:'nearest'})
 for(const [title,op,keys] of screens[page]){
 if(op==='show'?!visible(keys).length:!state.allowed.includes(op))continue
 const box=e('section');root.append(box);box.append(e('h2',title))
 if(op==='show'){for(const k of visible(keys))show(box,k);continue}
 const form=e('form');box.append(form)
 for(const k of keys.split(' ').filter(Boolean)){
 const id=k.replace('?',''),label=e('label',labels[id]),sel=Object.hasOwn(choices,id),input=e(sel?'select':['text','prices','proof','note'].includes(id)?'textarea':'input')
 if(sel){for(const x of (['',...choices[id]]))input.add(new Option(x,x))}
 else if(input.tagName==='INPUT')input.type=['signature','_file'].includes(id)?'file':['date','start','end'].includes(id)?'date':id==='email'?'email':id==='color'?'color':'text'
 input.name=id;input.required=!k.endsWith('?');if(id==='color')input.value=p.color||'#116b61'
 if(chosen[id])input.value=chosen[id]
 if(id==='fixed')input.value='200'
 if(id==='job')input.placeholder='AU-2026-000001'
 label.append(input);form.append(label)
 if(id==='role'){const help=e('small');help.className='wide';form.append(help);input.onchange=()=>{
 const list=state.recommendations[input.value]||[]
 help.textContent=Object.values(screens).flat().filter(([,action])=>list.includes(action)).map(([t])=>t.split(' · ')[0]).join(' • ')}}}
 const submit=e('button',op==='cancel'?'Abo beenden':op==='analysis'?'Analysieren':op==='tick'?'Jetzt prüfen':op==='match'||op==='median'?'Auswerten':op==='gaeb'?'Verarbeiten':'Übernehmen')
 form.append(submit);form.onsubmit=async ev=>{ev.preventDefault();if(op==='cancel'&&!confirm('Testabo endgültig beenden?'))return
 if(['award','commission','review','revoke'].includes(op)&&!confirm(title+' · Eingaben geprüft?'))return
 submit.disabled=true
 try{const values={};for(const [k,v] of new FormData(form)){if(v instanceof File){if(!v.size)continue;if(v.size>10000000)throw Error('Maximal 10 MB')
 const bytes=new Uint8Array(await v.arrayBuffer());let data='';for(let i=0;i<bytes.length;i+=16000)data+=String.fromCharCode(...bytes.slice(i,i+16000));values[k]=btoa(data)}else values[k]=v}
 await act(op,values)}catch(err){$('#error').textContent=err.message}finally{submit.disabled=false}}
 }
}
$('#unlock').onsubmit=ev=>{ev.preventDefault();key=$('#key').value.trim();act('snapshot')}
$('#lock').onclick=()=>location.reload()
function reset(){clearTimeout(clock);clock=setTimeout(()=>location.reload(),900000)}
for(const event of ['pointerdown','keydown'])document.addEventListener(event,reset)
reset()
