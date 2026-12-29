// R601–620. Only the existing staging ledgers may receive confirmed test events.
const errors620={
 'R620 duplicate':'Doppelter Eintrag. Bitte den aktuellen Stand laden.',
 'R620 changed':'Beleg oder Bearbeitung hat sich geändert. Neu laden und Zuordnung prüfen.',
 'R620 contact':'Empfänger und Akte stimmen nicht überein.',
 'R620 closed':'Bitte offene Testakte wählen.',
 'R620 input':'Vermerk und Wiedervorlage innerhalb der nächsten 730 Tage prüfen.'
}
function match620(bank,rows,used,today){
 const result=bank.map(tx=>{
  const tokens=tx.note.toUpperCase().split(/[^A-Z0-9-]+/)
  const choices=rows.filter(b=>b.num&&tokens.includes(b.num.toUpperCase()))
  const b=choices[0]
  const reason=used.includes(tx.ref)?'Bereits verbucht':tx.date>today?'Zukunft':tx.amount<0?'Rückzahlung prüfen':
   choices.length!==1?'Keine eindeutige Nummer':b.dispute||b.locked||b.state!=='sent'||b.delivery280==='sent'?'Gesperrt oder nicht zugestellt':
   f100Due(b)!==tx.amount?'Restbetrag weicht ab':tx.amount>999999999?'Betragsgrenze':''
  return {tx,b,reason}
 })
 const doubles=result.filter(z=>!z.reason&&result.some(y=>y!==z&&y.b===z.b&&!y.reason))
 for(const z of doubles)z.reason='Mehrere Treffer derselben Rechnung'
 return result
}
function csv620(data){
 const cell=x=>{
  let s=String(x??'')
  if(/^[\s\u0000-\u001f]*[=+@-]/.test(s))s="'"+s
  return '"'+s.replaceAll('"','""')+'"'
 }
 return new Blob(['\ufeff'+data.map(row=>row.map(cell).join(';')).join('\r\n')],{type:'text/csv;charset=utf-8'})
}
function create620(ctx){
 const {paint,h,card,grid,bar,field,btn,area,sel,table,call,safe,el,val,get,discard,jobLabel,dlg}=ctx
 const button=(k,label,v='',primary=false)=>btn('c-'+k,label,v,primary)
 const rpc=(op,p={})=>call(op,p,'gw_control620')
 const label=id=>jobLabel(ctx.jobs.find(j=>j.id===id))
 let mode,rows=[],used=[],pending=0,q='',filter='',current,selected=[],sheet=[],draft,templates=[],preview,day
 const flag=x=>x.actions.find(e=>e.event!=='draft')?.data||{}
 const follow=x=>flag(x).flag==='Erledigt'?null:flag(x).due||(!x.done_at&&x.due_on)
 const status=x=>x.history[0]?.state||'Offen'
 const age=x=>x.due?Math.round((Date.parse(day)-Date.parse(x.due))/86400000):null
 const sent=x=>x.state==='sent'&&x.delivery280!=='sent'
 const due=x=>sent(x)?Math.max(f100Due(x),0):0
 const refund=x=>['sent','cancelled'].includes(x.state)?Math.max(0,-f100Due(x)):0
 const eur=money600
 const totals=(a,fn)=>a.reduce((s,x)=>s+fn(x),0)
 const date=x=>x?new Date(x).toLocaleString('de-DE',{timeZone:'Europe/Berlin'}):'–'
 const locale=n=>(n/100).toFixed(2).replace('.',',')
 const finance=()=>mode==='finance'
 const note=x=>[flag(x).flag,day560(follow(x)),flag(x).note].filter(Boolean).join(' · ')
 const links=()=>bar(button('list','Zur Übersicht')+button('print','Verlauf als PDF'))
 const followup=x=>card('Interne Wiedervorlage',grid(sel('flag','Bearbeitung',['Normal','Wichtig','Warten','Erledigt'].map(l=>[l,l]),flag(x).flag)+field('next','Nächste Prüfung',follow(x)||'','date','min="'+day+'"')+field('memo','Vermerk · 3–500 Zeichen','','text','maxlength="500"'))+
  bar(button('track','Vermerk speichern'))+'<p>Diese Notiz ändert weder Zahlungsziel noch Zustellstatus.</p>'+
  x.actions.filter(e=>e.event!=='draft').map(e=>'<p>'+h([date(e.at),e.data.flag,e.data.due,e.data.note].filter(Boolean).join(' · '))+'</p>').join(''))
 async function open(next,id){
  mode=next;selected=[];draft=null;current=null;preview=null;q=filter=''
  const d=await rpc(next,{job:ctx.job||null})
  rows=d.rows;day=d.today;used=d.used||[];pending=d.pending||0
  if(id&&rows.some(x=>x.id===id))detail(rows.find(x=>x.id===id))
  else list()
 }
 function toolbar(names){
  return bar(field('cq',finance()?'Nummer, Akte, Empfänger':'Volltext, Betreff, Adresse',q,'search')+sel('cf','Auswahl',[['','Alle'],...names.map(k=>[k,k])],filter)+button('filter','Filtern','',true)+button('csv','Auswahl als CSV'))
 }
 function list(){
  current=null
  const contains=s=>String(s).toLowerCase().includes(q.toLowerCase())
  const filtered=rows.filter(x=>contains([label(x.job),x.num,x.customer,x.address,x.subject,x.body,note(x)].join(' ')))
  const checks={'Heute prüfen':x=>follow(x)&&follow(x)<=day,'Wichtig':x=>flag(x).flag==='Wichtig'}
  if(finance()){
   const buckets=[['Noch nicht fällig',n=>n<0],['Heute',n=>n===0],['1–14 Tage',n=>n>=1&&n<=14],['15–30 Tage',n=>n>14&&n<=30],['31–60 Tage',n=>n>30&&n<=60],['Über 60 Tage',n=>n>60]]
   const open=rows.filter(x=>due(x)>0),future=days=>totals(open.filter(x=>!x.dispute&&age(x)!=null&&age(x)<=0&&age(x)>=-days),due)
   const head=card('Zahlungsübersicht · Testdaten',grid([['Offen',totals(rows,due)],['Überfällig',totals(open.filter(x=>age(x)>0),due)],['Strittig offen',totals(open.filter(x=>x.dispute),due)],['Guthaben',totals(rows,refund)],['Zahlungsstand',totals(rows,x=>x.paid)]].map(([l,n])=>'<div>'+l+'<h3>'+eur(n)+'</h3></div>').join(''))+
    table(['Fälligkeit','Anzahl','Offen'],buckets.map(([s,fn])=>{const a=open.filter(x=>age(x)!=null&&fn(age(x)));return [s,a.length,eur(totals(a,due))]}))+
    '<p>Ab heute fällige, unstrittige Testbeträge kumuliert · '+[30,60,90].map(n=>n+' Tage '+eur(future(n))).join(' / ')+'</p><p>Ohne Fälligkeitsdatum · '+eur(totals(open.filter(x=>!x.due),due))+'. Kennzahlen für die gesamte Aktenauswahl. Listenfilter wirken nur auf Tabelle und CSV.</p>')
   Object.assign(checks,{'Offen':due,'Überfällig':x=>due(x)&&age(x)>0,'Guthaben':refund,'Strittig':x=>x.dispute,'Teilzahlung':x=>x.paid>0&&due(x),'Ohne Fälligkeit':x=>due(x)&&!x.due,'Zustellung offen':x=>x.delivery280==='sent','Entwürfe':x=>x.state==='draft'})
   const list=filtered.filter(x=>!filter||checks[filter](x))
   sheet=[['Nummer','Akte','Empfänger','Status','Ziel','Brutto EUR','Korrekturen EUR','Bezahlt EUR','Rest EUR','Guthaben EUR','Mahnstufe','Notiz'],...list.map(x=>[x.num,label(x.job),x.customer,f100Status(x),x.due,locale(x.gross),locale(x.credit),locale(x.paid),locale(due(x)),locale(refund(x)),x.level,note(x)])]
   paint(head+card('Belege · '+list.length,toolbar(Object.keys(checks))+table(['Beleg','Empfänger','Stand','Ziel','Offen','Guthaben',''],list.map(x=>[h(x.num||'Entwurf'),h(x.customer),h(f100Status(x)+(x.dispute?' · strittig':'')),h(day560(x.due)),eur(due(x)),eur(refund(x)),button('detail','Prüfen',x.id)])))+
    card('Sammelabgleich · nur Simulation','<p>CSV mit ID;Datum;Betrag;Verwendungszweck oder camt.053. Eindeutige Rechnungsnummer und exakter Restbetrag erforderlich. Teilzahlungen und Rückgaben einzeln prüfen.</p>'+
     bar(field('bankFile','Testumsätze bis 1 MB','','file','accept=".csv,.xml"')+button('import','Abgleich vorbereiten')+button('single','Einzelabgleich öffnen'))+'<div id="matches620"></div>'))
  }else{
   Object.assign(checks,{'Eingang':x=>x.kind==='in','Ausgang':x=>x.kind==='out','Antwort offen':x=>x.kind==='in'&&status(x)!=='Erledigt'&&!rows.some(y=>y.parent===x.id&&status(y)==='Testzustellung'),
    'Entwürfe':x=>status(x)==='Entwurf','Testfehler':x=>status(x)==='Testfehler','Mit Anlage':x=>x.attachment||x.origin?.files?.length})
   const list=filtered.filter(x=>!filter||checks[filter](x))
   sheet=[['Datum','Akte','Richtung','Adresse','Betreff','Kategorie','Stand','Wiedervorlage'],...list.map(x=>[date(x.created),label(x.job),x.kind==='in'?'Eingang':'Ausgang',x.address,x.subject,logic480.classify(x.subject,x.body),status(x),note(x)])]
   paint(card('Interne Post · '+list.length,bar(button('compose','Neue Nachricht','',true)+button('intake','Eingänge zuordnen · '+pending)+button('templates','Vorlagen öffnen'))+
    '<p>'+rows.filter(checks['Antwort offen']).length+' Antworten offen · '+rows.filter(checks['Heute prüfen']).length+' Wiedervorlagen fällig · '+rows.filter(checks.Testfehler).length+' simulierte Zustellfehler</p>'+
    toolbar(Object.keys(checks))+table(['Zeit','Betreff','Kontakt','Status','Bearbeitung',''],list.map(x=>[h(date(x.created)),h(x.subject),h(x.address),h(status(x)),h(note(x)),button('detail','Lesen',x.id)])))+
    card('E-Mail übernehmen',bar(field('emlFile','EML mit Textinhalt','','file','accept=".eml"')+button('read','Vorschau'))+
    '<p>Abgleich über Kennung und Kontakt. Keine automatische Übernahme von Anhangsinhalten. Nur geprüfte Testdaten verwenden.</p><div id="eml620"></div>'))
  }
 }
 function thread(x){
  const chain=new Set([x.id])
  let size
  do{
   size=chain.size
   for(const y of rows)if(y.job===x.job&&y.address===x.address&&y.parent&&(chain.has(y.parent)||chain.has(y.id))){chain.add(y.id);chain.add(y.parent)}
  }while(size!==chain.size)
  return rows.filter(y=>chain.has(y.id)&&y.job===x.job&&x.address===y.address)
 }
 function detail(x){
  current=x
  let body=''
  if(finance()){
   body=card((x.num||'Entwurf')+' · '+label(x.job),'<p>'+h([x.customer,f100Status(x),'Mahnstufe '+x.level,day560(x.due),x.dispute?'Strittig':''].filter(Boolean).join(' · '))+'</p>'+
    table(['Brutto','Korrekturen','Bezahlt','Offen','Guthaben'],[[x.gross,x.credit,x.paid,due(x),refund(x)].map(eur)])+
    bar(button('invoice','Rechnung und Mahnprüfung')+(due(x)&&!x.dispute&&!x.locked&&x.email?button('compose','Zahlungsstand anfragen'):'')+button('docs','Akte öffnen'))+
    table(['Zeit','Schritt','Betrag','Referenz / Grund'],x.history.map(e=>[h(date(e.at)),h(f100Labels[e.op]||e.op),eur(e.amount),h(e.ref||e.reason)])))
  }else{
   const next=({'Eingang':['Geprüft','Erledigt'],'Geprüft':['Erledigt'],'Entwurf':['Intern geprüft','Verworfen'],'Intern geprüft':['Testversand','Verworfen'],'Testversand':['Testzustellung','Testfehler']})[status(x)]||[]
   const bill=x.actions.find(e=>e.event==='draft')?.data.num
   body=card(x.subject,'<p>'+h([label(x.job),x.address,logic480.classify(x.subject,x.body),status(x),x.origin?.match,bill].filter(Boolean).join(' · '))+'</p><pre>'+h(x.body)+'</pre>'+
    '<p>'+h(x.attachment?'Geprüfte Testanlage verknüpft':x.origin?.files?.map(f=>f.name).join(' · '))+'</p>'+
    bar(button('compose',x.kind==='in'?'Antwort vorbereiten':'Folgeentwurf')+button('docs','Dokumente'))+
    (next.length?bar(field('proof','Prüfvermerk · 3–500 Zeichen','','text','maxlength="500"')+next.map(s=>button('state',s,s)).join('')):'')+
    table(['Zeit','Stand','Vermerk'],x.history.map(e=>[h(date(e.at)),h(e.state),h(e.note)])))+
    card('Gesprächsverlauf',thread(x).map(y=>'<details><summary>'+h(date(y.created)+' · '+y.subject+' · '+status(y))+'</summary><pre>'+h(y.body)+'</pre>'+button('detail','Zur Nachricht',y.id)+'</details>').join(''))
  }
  paint(links()+body+followup(x))
 }
 async function compose(){
  const x=current,id=x?.job||ctx.job
  check600(id,'Für eine neue Nachricht oben eine einzelne Akte auswählen.')
  const d=await rpc('compose',{job:id}),bill=finance()?x:null
  const addresses=x?[bill?x.email:x.address]:d.addresses
  check600(addresses.length&&addresses[0],'Keine Kontaktadresse in dieser Akte.')
  templates=d.templates
  draft={job:id,parent:bill?null:x?.id,bill:bill?.id,billRev:bill?.rev,request:crypto.randomUUID()}
  const sub=bill?'Rückfrage zum Zahlungsstand · '+bill.num:x?'Re: '+x.subject.replace(/^Re:\s*/i,''):label(id)
  const text=bill?'Guten Tag,\n\nzu '+bill.num+' ist in unserer Übersicht noch ein Betrag von '+eur(due(bill))+' offen. Können Sie uns den Zahlungsstand kurz bestätigen?\n\nVielen Dank.':x?.kind==='in'?logic480.draft(x,'reply','').body:x?.body||''
  paint(card('Interner Entwurf · '+label(id),grid(sel('to','Empfänger',addresses.map(a=>[a,a]))+field('sub','Betreff',sub.slice(0,200),'text','maxlength="200"'))+
   bar(sel('template','Freigegebene Vorlage',[['','Bitte wählen'],...templates.map((t,i)=>[i,t.title])])+button('use','Einsetzen'))+area('text','Nachricht',text,30000)+
   grid(field('due','Aufgabe zur Wiedervorlage','','date','min="'+day+'"')+sel('fileId','Geprüfte Postanlage',[['','Ohne Anlage'],...d.files.map(f=>[f.id,f.name])]))+
   bar(button('preview','Vorschau')+button('draft','Als Entwurf ablegen','',true)+button('list','Zurück'))+'<pre id="preview620"></pre><p>Kein Versand. Statusänderungen werden nur im Testpostfach protokolliert.</p>'))
 }
 async function run(k,v){
  if(['list','invoice','single','intake','docs','templates','detail','compose'].includes(k)&&!discard())return
  const x=current
  if(k==='filter'){filter=val('cf');q=val('cq');return list()}
  if(k==='list')return open(mode)
  if(k==='csv')return download400(csv620(sheet),finance()?'Finanzuebersicht.csv':'Postregister.csv')
  if(k==='single'){dlg.close();start220('finance');return}
  if(k==='intake'){dlg.close();start480('mail');return}
  if(k==='templates'||k==='docs'){dlg.close();dlg.remove();studio600(k,x?.job||ctx.job);return}
  if(k==='detail')return detail(rows.find(y=>y.id===v))
  if(k==='invoice'){
   const data=await f100RPC(x.job,'read',Number(x.id));safe()
   await f100Show(data);dlg.close();return
  }
  if(k==='print'){
   const file=await print600(finance()?'Finanzverlauf':'Kommunikationsprotokoll',[[label(x.job),JSON.stringify(finance()?x:thread(x),null,2)]])
   safe();download400(file,'Pruefverlauf-'+x.id+'.pdf');return
  }
  if(k==='track'){
   check600(val('memo').length>=3,'Bitte einen internen Vermerk eingeben.')
   await rpc('track',{confirm:'yes',job:x.job,...(finance()?{bill:x.id,billRev:x.rev}:{msg:x.id}),flag:val('flag'),note:val('memo'),due:val('next'),rev:x.actions[0]?.id||'0'})
   await open(mode,x.id);return 'Vermerk gespeichert.'
  }
  if(k==='import'){
   const f=el('bankFile').files[0];selected=[];get('#matches620').replaceChildren()
   check600(f?.size&&f.size<=1000000,'Eine Testdatei bis 1 MB wählen.')
   const bank=bank220(await f.text());safe()
   selected=match620(bank,rows,used,day)
   get('#matches620').innerHTML=table(['Referenz','Buchungstag','Betrag','Beleg','Prüfung'],selected.map(({tx,b,reason},i)=>[h(tx.ref),h(tx.date),eur(tx.amount),h(b?.num),reason?h(reason):'<label class="opt600"><input type="checkbox" name="match" value="'+i+'">Exakt · übernehmen</label>']))+bar(button('batch','Markierte Testeingänge buchen'))
   return selected.filter(s=>!s.reason).length+' eindeutige Treffer. Höchstens 25 gleichzeitig bestätigen.'
  }
  if(k==='batch'){
   const items=[...dlg.querySelectorAll('[name=match]:checked')].map(e=>{
    const {b,tx}=selected[+e.value];return {bill:b.id,num:b.num,rev:b.rev,amount:tx.amount,date:tx.date,ref:tx.ref}
   })
   check600(items.length&&items.length<=25,'1 bis 25 eindeutige Treffer markieren.')
   if(!confirm(items.length+' Testbuchungen über '+eur(totals(items,i=>i.amount))+' speichern? Kein Geldfluss.'))return
   const result=await rpc('batch',{job:ctx.job||null,confirm:'yes',items})
   await open('finance');return result.applied+' Testbuchungen gespeichert.'
  }
  if(k==='read'){
   preview=null;get('#eml620').replaceChildren()
   const m=await eml480(el('emlFile').files[0])
   const files=await Promise.all(m.files.map(async f=>({name:f.name,size:f.size,digest:await gwFileHash(new Uint8Array(await f.arrayBuffer()))})))
   safe();preview={...m,files}
   get('#eml620').innerHTML='<p>'+h(m.address+' · '+m.subject)+'</p><pre>'+h(m.body)+'</pre><p>'+h(files.map(f=>f.name).join(' · '))+'</p>'+button('receive','Text und Anlagenliste übernehmen')
   return 'Automatische Zuordnung über Kontakt und Kennung, unabhängig vom Listenfilter.'
  }
  if(k==='receive'){
   if(!preview||!confirm('Testeingang anhand von Kennung und Kontakt zuordnen? Nur Text und Anlagenliste.'))return
   const result=await call('receive',{...preview,confirm:'yes'},'gw_hub480')
   ctx.select('mail','');await open('mail',result.msg)
   return result.duplicate?'Bereits erfasst.':result.msg?'Zur Testakte übernommen.':'Zur manuellen Zuordnung vorgemerkt.'
  }
  if(k==='compose')return compose()
  if(k==='use'){
   const j=ctx.jobs.find(z=>z.id===draft.job)
   check600(val('template')!=='','Bitte eine Vorlage wählen.')
   const data={Projekt:j.title,Ort:j.region,Aktennummer:j.numbers?.order_number||j.numbers?.inquiry_number,Datum:day560(day)}
   if(!val('text')||confirm('Bisherigen Entwurfstext ersetzen?'))el('text').value=templates[+val('template')].body.replace(/\{\{(\w+)\}\}/g,(all,k)=>data[k]||all)
   return
  }
  if(k==='preview'||k==='draft'){
   const data={...draft,confirm:'yes',address:val('to'),subject:val('sub'),body:val('text'),file:val('fileId'),due:val('due')}
   check600(data.body.length>=2&&data.body.length<=30000&&data.subject.length>=2&&data.address&&!/\{\{\w+\}\}/.test(data.body),'Empfänger, Betreff, Platzhalter und Text bis 30.000 Zeichen prüfen.')
   get('#preview620').textContent=[data.address,data.subject,el('fileId').selectedOptions[0].textContent,'',data.body].join('\n')
   if(k==='preview'||!confirm('Entwurf für '+data.address+' in der Testakte speichern? Kein Versand.'))return
   const {id}=await rpc('draft',data)
   ctx.select('mail',data.job);await open('mail',id);return 'Entwurf abgelegt. Interne Prüfung steht aus.'
  }
  if(k==='state'){
   check600(val('proof').length>=3,'Prüfvermerk mit mindestens drei Zeichen eingeben.')
   if(!confirm(v+' protokollieren? Ausschließlich interne Simulation.'))return
   await rpc('state',{confirm:'yes',job:x.job,msg:x.id,state:v,rev:x.history[0].id,note:val('proof')})
   await open('mail',x.id);return 'Gespeichert · '+v
  }
 }
 return {open,run}
}
