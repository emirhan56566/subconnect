// R191–220 • owner-only staging views. No transport or bank credentials.
const D220={
 tender:'Vergabeprüfung',mail:'Posteingang & Antworten',finance:'Zahlungsabgleich & E-Rechnungen',
 question:'Rückfrage',negotiate:'Verhandlung',shortlist:'Vorauswahl',recommend:'Vergabeempfehlung',withdraw:'Empfehlung zurückziehen',reminder:'Erinnerungsentwurf',
 reviewed:'Intern geprüft',rejected:'Zurückgewiesen',receive:'Eingangsbeleg',reconcile:'Testabgleich'}
function check220(ok,msg){if(!ok)throw Object.assign(Error(msg),{local220:true})}
function cents220(v){
 const s=String(v??'').trim().replace(',','.')
 check220(/^-?\d{1,10}(\.\d{1,2})?$/.test(s),'Betrag in Euro ohne Tausendertrennzeichen eingeben.')
 return Math.round(Number(s)*100)
}
function date220(s){
 const d=new Date(s+'T12:00:00Z')
 check220(/^\d{4}-\d\d-\d\d$/.test(s)&&Number.isFinite(+d)&&d.toISOString().slice(0,10)===s,'Ungültiges Datum. JJJJ-MM-TT verwenden.')
 return s
}
function xml220(s){
 check220(s.length<=1000000&&!/<!DOCTYPE|<!ENTITY/i.test(s),'XML zu groß oder nicht zugelassene Deklaration.')
 const doc=new DOMParser().parseFromString(s,'application/xml')
 check220(!doc.getElementsByTagNameNS('*','parsererror').length,'XML nicht lesbar.')
 return doc.documentElement
}
const all220=(n,k)=>Array.from(n?.getElementsByTagNameNS('*',k)||[])
const node220=(n,k)=>all220(n,k)[0]
const val220=(n,k)=>node220(n,k)?.textContent.trim()||''
function invoice220(xml){
 const root=xml220(xml),format=root.localName,c=format==='CrossIndustryInvoice'
 check220(c||['Invoice','CreditNote'].includes(format),'Nur UBL Invoice, CreditNote oder CII als XML.')
 const doc=c?node220(root,'ExchangedDocument'):root
 const direct=(n,k)=>Array.from(n?.children||[]).find(x=>x.localName===k)?.textContent.trim()||''
 const number=direct(doc,'ID')
 const supplier=node220(root,c?'SellerTradeParty':'AccountingSupplierParty')
 const seller=val220(supplier,'RegistrationName')||val220(supplier,'Name')
 const cur=val220(root,c?'InvoiceCurrencyCode':'DocumentCurrencyCode')
 const sum=node220(root,c?'SpecifiedTradeSettlementHeaderMonetarySummation':'LegalMonetaryTotal')
 const gross=cents220(val220(sum,c?'GrandTotalAmount':'TaxInclusiveAmount'))
 const cents=cents220(val220(sum,c?'DuePayableAmount':'PayableAmount'))
 const date=date220(c?val220(doc,'DateTimeString').replace(/^(\d{4})(\d\d)(\d\d)$/,'$1-$2-$3'):direct(doc,'IssueDate'))
 const credit=format==='CreditNote'||(c&&val220(doc,'TypeCode')==='381')
 check220(number&&seller&&number.length+seller.length<198&&cur==='EUR','Belegnummer, Verkäufer oder Währung EUR fehlt.')
 const count=all220(root,c?'IncludedSupplyChainTradeLineItem':credit?'CreditNoteLine':'InvoiceLine').length
 check220(count>0,'Keine Rechnungsposition gefunden.')
 return {xml,format,seller,number,ref:seller+'|'+number,date,gross,cents,count,credit}
}
function bank220(s){
 const rows=s.trim().startsWith('<')?all220(xml220(s),'Ntry').map(n=>{
 const amt=Array.from(n.children).find(e=>e.localName==='Amt')
 const state=val220(n,'Sts'),sign=val220(n,'CdtDbtInd')
 check220(amt?.getAttribute('Ccy')==='EUR'&&['CRDT','DBIT'].includes(sign)&&state==='BOOK'&&all220(n,'TxDtls').length<=1,'Nur gebuchte EUR-Einzeleinträge mit eindeutiger Richtung.')
 const value=cents220(amt.textContent)
 check220(value>0,'Betrag im Kontoauszug prüfen.')
 return [val220(n,'AcctSvcrRef')||val220(n,'NtryRef'),val220(node220(n,'BookgDt'),'Dt')||val220(node220(n,'BookgDt'),'DtTm').slice(0,10),value*(sign==='DBIT'?-1:1),all220(n,'Ustrd').map(x=>x.textContent).join(' ')]
 }):s.trim().split(/\r?\n/).filter((l,i)=>i||!/^ID;Datum;Betrag;Verwendungszweck$/i.test(l)).map(l=>{
 const [id,date,value,...note]=l.split(';')
 return [id,date,cents220(value),note.join(';')]
 })
 check220(rows.length&&rows.length<=250,'1 bis 250 Transaktionen pro Datei.')
 const seen=new Set()
 return rows.map(([ref,date,amount,note])=>{
 ref=ref.trim()
 check220(ref&&ref.length<=160&&!seen.has(ref)&&!/^NOTPROVIDED$/i.test(ref)&&amount,'Doppelte oder fehlende Referenz oder Nullbetrag.')
 seen.add(ref);return {ref,date:date220(date),amount,note}
 })
}
function gaeb220(text){
 const root=xml220(text),phase=val220(root,'DP')
 check220(root.localName==='GAEB'&&['83','84'].includes(phase),'GAEB XML X83 oder X84 erforderlich.')
 const items=all220(root,'Item')
 check220(items.length&&items.length<=100,'1 bis 100 Positionen erforderlich.')
 const rows=items.map((item,index)=>{
 const name=val220(item,'OutlineText')||val220(item,'TextOutlTxt')||val220(item,'CompleteText')
 const qty=val220(item,'Qty').replace(',','.'),unit=val220(item,'QU'),price=val220(item,'UP').replace(',','.')
 const valid=/^\d{1,7}(\.\d{1,3})?$/.test(qty)&&+qty>0&&/^\d{1,7}(\.\d{1,6})?$/.test(price)
 const sum=valid?Number((BigInt(qty.replace('.','').padEnd(qty.split('.')[0].length+3,'0'))*BigInt(price.replace('.','').padEnd(price.split('.')[0].length+6,'0'))+5000000n)/10000000n):null
 return {pos:item.getAttribute('ID')||item.getAttribute('RNoPart')||String(index+1),name,qty,unit,price,sum}
 })
 return {phase,rows}
}
const h220=v=>esc(String(v??''))
const button220=(key,title,i='')=>'<button type="button" data-do="'+key+'" data-index="'+h220(i)+'">'+h220(title)+'</button>'
const input220=(name,label,type='text',extra='')=>'<label>'+h220(label)+'<input name="'+name+'" type="'+type+'" '+extra+'></label>'
const choice220=(name,label,rows)=>'<label>'+h220(label)+'<select name="'+name+'">'+rows.map(([k,v])=>'<option value="'+h220(k)+'">'+h220(v)+'</option>').join('')+'</select></label>'
const table220=rows=>'<div class="scroll220"><table>'+rows.map((row,i)=>'<tr>'+row.map(v=>i?'<td>'+h220(v)+'</td>':'<th>'+h220(v)+'</th>').join('')+'</tr>').join('')+'</table></div>'
const download220=(rows,name)=>save29(gwWorkbook(rows),name+'.xlsx')
function match220(tx,bills){
 const ids=tx.note.toUpperCase().split(/[^A-Z0-9-]+/)
 return bills.filter(b=>ids.includes(b.num.toUpperCase())&&!b.locked&&!b.dispute&&(tx.amount>0?b.state==='sent'&&b.delivery280!=='sent'&&f100Due(b)>=tx.amount:['sent','cancelled'].includes(b.state)&&b.paid>=-tx.amount))
}
async function request220(path,data){
 check220(profile?.owner&&gwWorkspace(),'Inhabersitzung erforderlich.')
 await ownerSessionCheck()
 const s=token,answer=await http('/rest/v1/rpc/'+path,data)
 check220(token===s&&profile?.owner&&gwWorkspace(),'Sitzung abgelaufen. Bitte erneut anmelden.')
 return answer
}
function start220(section,focus='',transfer350=null){
 if(!profile?.owner||!gwWorkspace())return
 const el=document.createElement('dialog')
 el.id='desk220'
 el.innerHTML='<header><b>'+D220[section]+'</b>'+(section!=='finance'&&!document.getElementById('hub480')&&typeof link480==='function'?link480(section==='mail'?'mail':'lots','Vertriebszentrale'):'')+button220('refresh','Aktualisieren')+button220('exit','Schließen')+'</header><aside>Testbetrieb · Nur fiktive Daten. Keine externe Vergabe, Zustellung oder Geldbewegung.</aside><nav></nav><output role="status"></output><main><span data-loading660>Wird geladen …</span></main>'
 document.body.append(el);el.showModal()
 const $=s=>el.querySelector(s),root=$('main'),nav=$('nav'),hint=$('output')
 let data,items=[],page='',index=0,offset=0,q='',busy=false,dirty=false,bank=[],receipt=null,sheet=[],thread=null
 const rpc=(op,p={})=>request220('gw_desk220',{op,p:{section,...p}})
 const mail=(j,op,p)=>request220('gw_post29',{p_job:j,p_op:op,p_data:p})
 const discard=()=>!dirty||confirm('Ungespeicherte Eingaben verwerfen?')
 el.oncancel=e=>{if(busy||!discard())e.preventDefault()}
 el.onclose=()=>el.remove()
 el.oninput=e=>{if(e.target.closest('form'))dirty=true}
 async function safe(fn){
 if(busy)return
 busy=true;el.setAttribute('aria-busy','true');hint.textContent=''
 try{await fn()}catch(err){
 const pendingView=root.querySelector('[data-loading660]')
 if(pendingView)pendingView.textContent='Mit „Aktualisieren“ erneut versuchen.'
 hint.textContent=/^R280 /.test(err.message)?error280(err):err.local220?err.message:/Duplicate220/.test(err.message)?'Referenz bereits erfasst. Kein zweiter Eintrag.':/Conflict220|Version changed/.test(err.message)?'Der Stand hat sich geändert oder die Aktion ist gesperrt. Bitte aktualisieren.':'Aktion nicht bestätigt. Bitte Sitzung, Freigabe, Beträge und aktuellen Status prüfen.'
 hint.scrollIntoView({block:'nearest'})
 }finally{busy=false;el.removeAttribute('aria-busy')}
 }
 async function load(msg=''){
 const res=await rpc('read',{query:q,offset})
 if(!el.isConnected)return
 check220(res?.test&&Array.isArray(res.rows),'Daten nicht verfügbar.')
 data=res;items=data.rows.slice(0,section==='mail'?200:undefined)
 const mailFocus=section==='mail'&&focus?items.findIndex(t=>t.id===focus):-1
 if(focus){index=Math.max(0,items.findIndex(t=>t.id===focus));focus=''}
 dirty=false;thread=null;hint.textContent=msg
 if(section==='tender')tenders()
 if(section==='mail'){
  inbox()
  if(mailFocus>=0&&!transfer350)await showThread(mailFocus)
  if(transfer350){
   const source=transfer350;transfer350=null
   const target=items.findIndex(m=>m.id===source.message&&m.job===source.job&&['Eingang','Geprüft'].includes(m.state))
   check220(target>=0,'Nachricht auf dieser Seite nicht mehr offen. Bitte im Posteingang nach der Akte suchen.')
   await showThread(target)
   const area=root.querySelector('[data-act=reply] textarea[name=body]')
   check220(area,'Die Nachricht ist nicht mehr verfügbar. Bitte direkt in der Akte prüfen.')
   area.value=source.note;dirty=true;area.focus()
   hint.textContent='Interner Text übernommen. Vor dem Speichern Empfänger und Antwort prüfen.'
  }
 }
 if(section==='finance')finance()
 }
 function tenders(){
 nav.innerHTML=choice220('lot','Ausschreibung',items.map((t,i)=>[i,t.title+' · '+t.deadline]))+button220('xml','GAEB prüfen')
 if(!items.length){root.innerHTML='<p>Noch kein aktives Los. In der Ausschreibungszentrale erstellen oder hier eine GAEB-Datei prüfen.</p>';return}
 index=items[index]?index:0
 $('select[name=lot]').value=index
 const t=items[index],events=t.trail||[],latest=events[0]
 const valid=t.bids.filter(b=>b.state==='Angebot'&&b.valid>=data.today&&b.total>0)
 const floor=Math.min(...valid.map(b=>b.total))
 const selected=latest?.action==='recommend'
 const table=[['Bieter','Stand','Brutto','Abstand zum günstigsten gültigen Angebot','Gültig bis'],...t.bids.map(b=>[b.name,b.state==='Offen'?(t.deadline<data.today?'Frist vorbei':b.seen?'Gelesen':'Eingeladen'):b.state,b.total?f100Money(b.total):'–',valid.includes(b)?f100Money(b.total-floor):'–',b.valid||'–'])]
 const lines=[['Position','Menge',...valid.map(b=>b.name)],...t.lines.map((l,i)=>[l.name,l.qty+' '+l.unit,...valid.map(b=>f100Money(b.prices?.[i]))])]
 sheet=[...table,[],...lines]
 const history=events.map(e=>[new Date(e.at).toLocaleString('de-DE'),D220[e.action],t.bids.find(b=>b.partner===e.data.partner)?.name,e.data.note,e.data.target?f100Money(e.data.target):'–'])
 sheet.push([],['Zeit','Aktion','Betrieb','Begründung','Zielpreis'],...history)
 root.innerHTML='<h3>'+h220(t.trade+' · '+t.region)+'</h3><p>'+valid.length+' gültig · '+t.bids.filter(b=>b.state==='Offen').length+' ohne Antwort · Abgabefrist '+h220(t.deadline)+'</p>'+table220(table)+'<details><summary>Einzelpreise brutto vergleichen</summary>'+table220(lines)+'</details>'+button220('excel','Vergabeprotokoll herunterladen')+
 (selected?'<strong>Interne Empfehlung · '+h220(history[0][2])+'</strong>':'')+
 (t.bids.length?'<form data-act="decision">'+choice220('partner','Fachbetrieb',t.bids.filter(b=>!selected||latest.data.partner===b.partner).map(b=>[b.partner,b.name]))+
 choice220('action','Nächster Schritt',(selected?['withdraw']:['question','reminder','negotiate','shortlist','recommend']).map(k=>[k,D220[k]]))+
 input220('target','Verhandlungsziel brutto in € · nur bei Verhandlung')+'<label>Begründung oder Nachricht<textarea name="note" required minlength="4" maxlength="500"></textarea></label><p>Empfehlung nur nach Vorauswahl und bei gültigem Angebot. Erinnerungen bleiben interne Entwürfe.</p><button>Intern dokumentieren</button></form>':'')+
 (history.length?table220(sheet.slice(-history.length-1)):'')
 }
 function gaeb(){
 nav.innerHTML=button220('refresh','Zur Vergabe')
 root.innerHTML='<h3>GAEB X83 / X84 · Positionsprüfung</h3><p>Teilimport von Mengen und Einheitspreisen. Keine automatische Preisübernahme und keine Schemafreigabe. Positionen vor der Verwendung abgleichen.</p>'+input220('gaeb','XML auswählen','file','accept=".xml,.x83,.x84"')+'<section></section>'
 }
 function incoming(){
 root.innerHTML=button220('refresh','Zurück zur Liste')+'<form data-act="incoming"><h3>Eingang einer Akte zuordnen</h3><p>Nur fiktive Testpost. Optional eine unverschlüsselte UTF-8-Klartextdatei ohne Anlagen einlesen. HTML, Anhänge oder kodierte Nachrichten über die Auftragsakte prüfen.</p>'+
 input220('eml','Klartextnachricht','file','accept=".eml"')+input220('address','Absender','email','required maxlength="254"')+
 input220('subject','Betreff mit Anfrage- oder Auftragsnummer','text','required minlength="2" maxlength="200"')+input220('ref','Eindeutige Nachrichten-ID','text','required minlength="3" maxlength="254"')+
 '<label>Text<textarea name="body" minlength="2" maxlength="30000" required></textarea></label>'+input220('due','Wiedervorlage · optional','date','min="'+data.today+'"')+
 button220('suggest','Absender und Nummer abgleichen')+'<section></section></form>'
 const form=root.querySelector('form')
 form.oninput=e=>{if(['address','subject','eml'].includes(e.target.name))form.querySelector('section').replaceChildren()}
 }
 async function suggest(){
 const f=root.querySelector('form'),v=f.elements
 check220(v.address.value&&v.address.validity.valid&&v.subject.value.trim().length>=2,'Absender und Betreff prüfen.')
 const res=await rpc('suggest',{address:v.address.value,subject:v.subject.value})
 const codes=res.matches.filter(x=>x.exact),possible=(codes.length?codes:res.matches).filter(x=>x.sender)
 f.querySelector('section').innerHTML=possible.length?'<p>'+ (codes.length?'Nummer und Absender stimmen überein.':'Nur der Absender passt. Zugehörigkeit bitte gesondert prüfen.')+'</p>'+
 choice220('job','Aktive Akte bestätigen',[...(codes.length===1&&possible.length===1?[]:[['','Bitte wählen']]),...possible.map(x=>[x.id,(x.numbers?.order_number||x.numbers?.inquiry_number||'')+' · '+x.title])])+
 '<button>In Akte speichern</button>':'<p>Kein sicherer Treffer. Bei abweichendem Absender die Nachricht direkt in der geprüften Auftragsakte erfassen.</p>'
 }
 function inbox(){
 nav.innerHTML=button220('incoming','Eingang zuordnen')+'<form data-act="find">'+input220('term','Alle aktiven Akten durchsuchen','search','maxlength="100" value="'+h220(q)+'"')+'<button>Suchen</button></form>'+
 choice220('filter','Auf dieser Seite',[['all','Alle'],['in','Eingang'],['due','Heute fällig oder überfällig'],['draft','Entwürfe'],['failed','Testfehler'],['attachments','Mit Anlage']])+
 (offset?button220('prev','Zurück'):'')+(data.rows.length>200?button220('next','Weiter'):'')
 mailList()
 }
 function mailList(){
 const due=m=>m.due_on&&m.due_on<=data.today&&!m.done_at
 const test={all:()=>true,in:m=>m.kind==='in',due,draft:m=>m.state==='Entwurf',failed:m=>m.state==='Testfehler',attachments:m=>m.attachment}
 const filter=$('[name=filter]').value
 const list=items.map((m,i)=>!test[filter](m)?'':'<article><b>'+h220(m.subject)+'</b><p>'+h220([m.numbers?.order_number||m.numbers?.inquiry_number,m.address,m.state,new Date(m.created).toLocaleDateString('de-DE'),m.attachment?'Anlage':'',due(m)?'Wiedervorlage fällig':''].filter(Boolean).join(' · '))+'</p>'+button220('thread','Verlauf öffnen',i)+'</article>').join('')
 root.innerHTML='<p>'+items.filter(m=>m.state==='Eingang').length+' ungeprüft · '+items.filter(due).length+' fällig auf dieser Seite · Interne Aktenpost</p>'+(list||'Keine passenden Nachrichten.')
 }
 async function showThread(i){
 const m=items[i],ctx=await mail(m.job,'list',{})
 const byId=new Map(ctx.messages.map(x=>[x.id,x]))
 const origin=x=>{const seen=new Set();while(x.parent&&byId.has(x.parent)&&!seen.has(x.id)){seen.add(x.id);x=byId.get(x.parent)}return x.id}
 const msg=byId.get(m.id)
 thread=m
 root.innerHTML=button220('back','Zur Liste')+button220('case','Auftragsakte · Kommunikation')+
 (!msg?'<p>Ältere Nachricht. Bitte direkt in der Akte prüfen.</p>':ctx.messages.filter(x=>origin(x)===origin(msg)).reverse().map(x=>'<article><b>'+h220(x.subject)+'</b><p>'+h220(x.address+' · '+new Date(x.created).toLocaleString('de-DE')+' · '+x.history[0].state)+'</p><pre>'+h220(x.body)+'</pre>'+ (x.attachment?'<p>Anlage · '+h220(ctx.files.find(f=>f.id===x.attachment)?.filename||'In Akte prüfen')+'</p>':'')+'</article>').join('')+
 '<form data-act="reply"><h3>Antwort an '+h220(m.address)+'</h3>'+input220('subject','Betreff','text','required maxlength="200" value="'+h220(('Re: '+m.subject.replace(/^Re:\s*/i,'')).slice(0,200))+'"')+'<label>Antwortentwurf<textarea name="body" minlength="2" maxlength="30000" required></textarea></label>'+input220('due','Wiedervorlage als Aufgabe · optional','date','min="'+data.today+'"')+'<button>Antwort als Entwurf speichern</button></form>'+
 (['Eingang','Geprüft','Entwurf','Intern geprüft','Testversand'].includes(m.state)?'<form data-act="status">'+choice220('state','Statuswechsel',({'Eingang':['Geprüft','Erledigt'],'Geprüft':['Erledigt'],'Entwurf':['Intern geprüft','Verworfen'],'Intern geprüft':['Testversand','Verworfen'],'Testversand':['Testzustellung','Testfehler']})[m.state].map(k=>[k,k]))+input220('note','Prüfvermerk','text','required minlength="3" maxlength="500"')+'<button>Teststatus speichern</button></form>':''))
 }
 function finance(){
 nav.innerHTML=button220('open','Offene Posten')+button220('bank','Kontoauszug')+button220('bills','E-Rechnungseingang')+button220('history','Abgleichprotokoll')
 const events=data.events
 if(page==='bank'){
 root.innerHTML='<p>Gebuchte Einzelumsätze aus camt.053 oder einfache CSV mit Semikolon. Positive Beträge sind Eingänge, negative sind Rückzahlungen. Keine Bankverbindung.</p>'+button220('sample','CSV-Beispiel')+input220('bank','Testauszug wählen','file','accept=".csv,.xml"')+'<section></section>'
 bankList();return
 }
 if(page==='bills'){
 root.innerHTML='<p>UBL und CII · UTF-8-XML bis 550 KB. Technische Vorprüfung, keine vollständige EN-16931-Validierung. Nur Testdaten.</p>'+input220('receipt','E-Rechnung öffnen','file','accept=".xml"')+'<section></section><h3>Eingangsbelege · letzte 500 Vorgänge</h3>'+events.filter(e=>e.action==='receive').map(e=>{
 const a=events.find(x=>x.ref===e.ref&&['reviewed','rejected'].includes(x.action))
 return '<article><b>'+h220(e.data.seller+' · '+e.data.number)+'</b><p>'+h220((e.data.credit?'Gutschrift':'Rechnung')+' · '+e.data.date+' · '+f100Money(e.data.cents))+'</p>'+button220('original','Original-XML',e.id)+(a?'<p>'+h220(D220[a.action]+' · '+a.data.note)+'</p>':'<form data-act="review" data-id="'+e.id+'">'+choice220('decision','Interne Prüfung',[['reviewed','Geprüft'],['rejected','Zurückweisen']])+input220('note','Begründung','text','required minlength="4" maxlength="500"')+'<button>Prüfung speichern</button></form>')+'</article>'
 }).join('')
 return
 }
 const active=items.filter(x=>x.state==='sent'&&x.delivery280!=='sent'&&f100Due(x)>0)
 const sum=a=>f100Money(a.reduce((n,x)=>n+f100Due(x),0))
 if(page==='history'){
 sheet=[['Datum','Transaktion','Rechnung','Zahlung in EUR'],...events.filter(e=>e.action==='reconcile').flatMap(e=>e.data.items.map(x=>[e.data.date,e.ref,x.num,f100Money(Math.sign(e.data.amount)*x.cents)]))]
 }else{
 const overdue=active.filter(x=>x.due<data.today)
 sheet=[['Rechnung','Empfänger','Fällig','Restbetrag','Status'],...active.sort((a,b)=>a.due.localeCompare(b.due)).map(x=>[x.num,x.customer,x.due,f100Money(f100Due(x)),f100Status(x)])]
 root.innerHTML='<h3>Offen '+sum(active)+' · überfällig '+sum(overdue)+'</h3>'
 }
 root.innerHTML=(page==='history'?'<p>Testzahlungen aus den letzten 500 Vorgängen</p>':root.innerHTML)+button220('excel','Excel herunterladen')+table220(sheet)
 }
 function bankList(){
 root.querySelector('section').innerHTML=bank.map((t,i)=>{
 const used=data.events.some(e=>e.action==='reconcile'&&e.ref===t.ref),matches=match220(t,items)
 return '<article><b>'+h220(t.date+' · '+t.ref+' · '+f100Money(t.amount))+'</b><p>'+h220(t.note)+'</p>'+(used?'Bereits abgeglichen':button220('split',matches.length===1?'Vorschlag prüfen · '+matches[0].num:'Manuell aufteilen',i))+'</article>'
 }).join('')
 }
 function split(i){
 const t=bank[i],matches=match220(t,items),pos=t.amount>0
 const list=items.filter(b=>!b.locked&&!b.dispute&&(pos?b.state==='sent'&&b.delivery280!=='sent'&&f100Due(b)>0:['sent','cancelled'].includes(b.state)&&b.paid>0))
 const fields=list.map(b=>input220('b'+b.id,b.num+' · '+(b.customer||'')+(pos?' · offen ':' · maximal ')+f100Money(pos?f100Due(b):b.paid),'text','inputmode="decimal" value="'+(matches.length===1&&matches[0]===b?(Math.abs(t.amount)/100).toFixed(2):'')+'"')).join('')
 root.innerHTML=button220('bank','Zurück zum Auszug')+'<h3>'+h220(t.ref+' · '+f100Money(t.amount))+'</h3><p>'+h220(t.note)+'</p><p>Positive Teilbeträge in Euro eintragen. Leere Felder bleiben unberührt.</p>'+(fields?'<form data-act="book" data-id="'+i+'">'+fields+'<button>'+(pos?'Testzahlung':'Testrückzahlung')+' verbuchen</button></form>':'Keine passenden offenen oder rückzahlbaren Belege.')
 }
 el.onchange=e=>safe(async()=>{
 const n=e.target,f=n.files?.[0]
 if(!f&&!['filter','lot'].includes(n.name))return
 if(n.name==='filter'&&discard()){dirty=false;mailList();return}
 if(n.name==='lot'){if(!discard()){n.value=index;return}dirty=false;index=+n.value;tenders();return}
 if(!f)return
 const area=root.querySelector('section');area.replaceChildren();receipt=null
 check220(f.size>0&&f.size<=(n.name==='receipt'?550000:1000000),'Dateigröße überschreitet das Limit.')
 const bytes=await f.arrayBuffer()
 const s=new TextDecoder('utf-8',{fatal:true,ignoreBOM:true}).decode(bytes)
 if(n.name==='eml'){
 const parts=s.replace(/\r\n/g,'\n').split('\n\n'),head=parts.shift().replace(/\n[ \t]+/g,' ')
 const get=k=>head.split('\n').find(l=>l.toLowerCase().startsWith(k+':'))?.split(':').slice(1).join(':').trim()||''
 check220((!get('content-type')||/^text\/plain\b/i.test(get('content-type')))&&/^(|7bit|8bit)$/i.test(get('content-transfer-encoding'))&&!head.includes('=?')&&!get('content-disposition')&&parts.length&&parts.join('\n\n').length<=30000,'Nur einfache Klartext-EML ohne Kodierung und Anlagen. Bitte manuell prüfen.')
 const f=n.form.elements
 f.address.value=get('from').match(/<([^>]+)>/)?.[1]||get('from')
 f.subject.value=get('subject');f.ref.value=get('message-id');f.body.value=parts.join('\n\n')
 dirty=true
 }else if(n.name==='gaeb'){
 const {phase,rows}=gaeb220(s)
 sheet=[['ID','Text','Menge','Einheit','EP laut Datei','Positionswert'],...rows.map(x=>[x.pos,x.name||'Text prüfen',x.qty||'–',x.unit||'–',x.price||'–',x.sum===null?'offen':f100Money(x.sum)])]
 area.innerHTML='<p>X'+phase+' · '+rows.length+' Positionen · '+(rows.every(x=>x.sum!=null)?'Summe vor Zu-/Abschlägen '+f100Money(rows.reduce((n,x)=>n+x.sum,0)):'Mengen oder Preise unvollständig')+'</p>'+button220('excel','Positionen exportieren')+table220(sheet)
 }else if(n.name==='bank'){bank=bank220(s);bankList()}
 else if(n.name==='receipt'){
 receipt=invoice220(s)
 const t=receipt
 area.innerHTML=table220([['Typ','Lieferant','Nr.','Datum','Positionen','Brutto','Zahlbetrag'],[t.credit?'Gutschrift':'Rechnung',t.seller,t.number,t.date,t.count,f100Money(t.gross),f100Money(t.cents)]])+button220('receive','XML zur internen Prüfung ablegen')
 }
 })
 el.onclick=e=>{
 const b=e.target.closest('button[data-do]')
 if(!b)return
 const k=b.dataset.do,i=Number(b.dataset.index)
 if(k==='exit'){if(discard())el.close();return}
 safe(async()=>{
 if(k==='suggest')return suggest()
 if(k==='excel')return download220(sheet,section==='tender'?'Vergabeprüfung':'Testbuchhaltung')
 if(k==='sample')return save29(new Blob(['ID;Datum;Betrag;Verwendungszweck\nTEST-001;'+data.today+';12,50;GW-TEST-2026-1\n'],{type:'text/csv'}),'Testumsatz.csv')
 if(k==='original'){
 const res=await rpc('original',{id:i})
 return save29(new Blob([res.xml],{type:'application/xml'}),'Testbeleg-'+i+'.xml')
 }
 if(!discard())return
 dirty=false
 if(k==='incoming')return incoming()
 if(k==='refresh')return load()
 if(k==='xml')return gaeb()
 if(k==='thread')return showThread(i)
 if(k==='back')return mailList()
 if(k==='prev'||k==='next'){offset+=k==='prev'?-200:200;return load()}
 if(k==='case'){
 el.close()
 return run(async()=>{opsCase=thread.job;opsTab=thread.numbers?.order_number?'orders':'cases';erpCaseTab='communication';return ''})
 }
 if(k==='receive'&&receipt){
 await rpc('receive',{...receipt,confirm:'yes'});receipt=null;return load('Eingangsbeleg gespeichert. Fachliche Prüfung offen.')
 }
 if(k==='split')return split(i)
 if(['bank','bills','history','open'].includes(k)){page=k;finance()}
 })
 }
 el.onsubmit=e=>{
 e.preventDefault()
 safe(async()=>{
 const f=e.target,v=Object.fromEntries(new FormData(f)),op=f.dataset.act
 if(op==='find'){q=v.term.trim();offset=0;return load()}
 if(op==='incoming'){
 check220(v.job,'Bitte eine Akte auswählen.')
 const {address,subject,ref,body,due,job}=v
 await rpc('incoming',{address,subject,ref,body,due,job,confirm:'yes'})
 q='';offset=0
 }else if(op==='decision'){
 const t=items[index],p={ref:t.id,partner:v.partner,note:v.note,rev:t.trail?.[0]?.id||0,confirm:'yes'}
 if(v.action==='negotiate')p.target=cents220(v.target)
 if(v.action==='recommend'&&!confirm('Empfehlung intern festhalten? Es erfolgt keine Beauftragung.'))return
 await rpc(v.action,p)
 }else if(op==='reply'||op==='status'){
 const m=thread
 await mail(m.job,op==='reply'?'out':'state',op==='reply'?{address:m.address,parent:m.id,...v,confirmed:true}:{id:m.id,rev:m.rev,...v,confirmed:true})
 }else if(op==='review'){
 const rec=data.events.find(x=>x.id===Number(f.dataset.id))
 await rpc(v.decision,{ref:rec.ref,note:v.note,confirm:'yes'})
 }else if(op==='book'){
 const tx=bank[Number(f.dataset.id)]
 const parts=items.filter(x=>v['b'+x.id]?.trim()).map(x=>({bill:x.id,num:x.num,rev:x.rev,cents:cents220(v['b'+x.id])}))
 check220(parts.length>0&&parts.every(x=>x.cents>0)&&parts.reduce((s,x)=>s+x.cents,0)===Math.abs(tx.amount),'Die Teilbeträge müssen positiv sein und zusammen dem Umsatz entsprechen.')
 if(!confirm(f100Money(tx.amount)+' im Test auf '+parts.map(p=>p.num).join(', ')+' buchen?'))return
 const over=tx.amount>0?parts.filter(p=>p.cents>f100Due(items.find(b=>b.id===p.bill))):[]
 if(over.length&&!confirm('Überzahlung für '+over.map(p=>p.num).join(', ')+' erfassen? Bis zur Rückzahlung bleibt der Abschluss offen.'))return
 await rpc('reconcile',{excess:over.length?'yes':'no',ref:tx.ref,date:tx.date,amount:tx.amount,items:parts,confirm:'yes'})
 }
 await load(op==='reply'?'Antwortentwurf gespeichert. Kein Versand.':'Intern gespeichert.')
 })
 }
 safe(()=>load())
}
document.addEventListener('click',e=>{
 if(e.target.closest('[data-open220=finance]'))start220('finance')
})
