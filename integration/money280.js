// R221–280 • simulation only. All amounts inside the model are integer EUR cents.
const action280={policy:'Regeln gespeichert',limit:'Freigabelimit',expense:'Kosten erfasst',accept:'Kosten freigegeben',payable:'Ausgleich simuliert',undo:'Ausgleich zurückgenommen',reverse:'Kosten storniert',rates:'Ratenplan',pause:'Mahnsperre',resume:'Mahnwesen fortsetzen',import:'Übernahme'}
const errors280={
 tax:'Gültige Besteuerung und Steuersatz in den Unternehmensstammdaten hinterlegen.',
 date:'Belegdatum und Buchungstag prüfen. Zahlungen müssen zwischen Rechnungsdatum und heute liegen.',
 locked:'Die Periode ist gesperrt. Offene Periode verwenden und Korrekturen gesondert dokumentieren.',
 peer:'Ab dieser Summe eine zweite berechtigte Person zur Freigabe auswählen.',
 cap:'Freigabelimit überschritten. Prüfung zurückziehen und eine berechtigte Person auswählen.',
 delivery:'Zuerst den Testversand und die Zustellung im Rechnungsfenster bestätigen.',
 hold:'Mahnfrist, heutigen Mahnlauf, Supportfälle, Ratenplan und Mahnsperre in den offenen Posten prüfen.',
 finished:'Zuerst den Auftrag mit Begründung wieder öffnen.',
 excess:'Überzahlung prüfen und das Guthaben ausdrücklich bestätigen.',
 refund:'Vor dem Ersatzbeleg zuerst den offenen Betrag zurückzahlen.',
 dispute:'Streitfall klären und danach den Streitstatus ändern.',
 receipt:'Geprüften XML-Beleg auswählen. Lieferant, Nummer, Betrag und Datum müssen übereinstimmen.',
 rates:'Zwei bis 36 Raten mit mindestens einem Cent je Rate und Beginn frühestens heute wählen.',
 fields:'Lieferant, Nummer, Konto und Kostenstelle prüfen. Steuer und Brutto brauchen dasselbe Vorzeichen. Zahlungsziel ab Belegdatum.',
 policy:'Vier aufsteigende Fristen von 1 bis 999 Tagen und ein nicht negatives Freigabelimit angeben.',
 reason:'Eine Begründung mit 4 bis 500 Zeichen angeben.'}
for(const [k,v] of Object.entries(errors280))gwFix('R280 '+k,'Finanzschritt gesperrt.',v)
gwFix('Duplicate280','Beleg bereits erfasst.','Nummer und Lieferant in den Kosten prüfen.')
function error280(err){
 const msg=String(err?.message||'')
 if(err.local220)return msg
 const known=Object.keys(errors280).find(k=>msg.includes('R280 '+k))
 if(known)return errors280[known]
 if(msg.includes('Duplicate280'))return 'Lieferant und Belegnummer sind bereits erfasst.'
 if(/Version changed|Conflict220/.test(msg))return 'Stand geändert oder Vorgang gesperrt. Bitte aktualisieren und erneut prüfen.'
 return 'Keine Bestätigung vom Server. Sitzung und Eingaben prüfen, dann den aktuellen Stand laden.'
}
const eur280=c=>(Number(c)/100).toFixed(2)
const date280=(day,months=0,days=0)=>{
 const d=new Date(day+'T00:00:00Z'),n=d.getUTCDate()
 d.setUTCDate(1);d.setUTCMonth(d.getUTCMonth()+months)
 const end=new Date(d);end.setUTCMonth(end.getUTCMonth()+1,0)
 d.setUTCDate(Math.min(n,end.getUTCDate())+days)
 return d.toISOString().slice(0,10)
}
const sum280=(rows,fn)=>rows.reduce((n,x)=>n+fn(x),0)
function instalments280(b,rule){
 let due=Math.max(0,f100Due(b))
 if(!due)return []
 if(rule?.mode!=='rates')return [{day:b.due,cents:due}]
 const rows=[],base=Math.floor(rule.balance/rule.count)
 for(let i=rule.count-1;i>=0&&due;i--){
  const cents=i===0?due:Math.min(due,i===rule.count-1?rule.balance-i*base:base)
  rows.unshift({day:date280(rule.start,i),cents});due-=cents
 }
 return rows
}
function model280(d){
 const log=new Map(),bills=new Map(d.bills.map(b=>[b.id,b])),costs=[],journal=[],due=[],flows=[],notices=[]
 for(const e of d.logs)if(!log.has(e.ref))log.set(e.ref,e)
 const line=(day,num,label,account,center,net=0,vat=0,cash=0,kind='',bill=null,source='')=>journal.push({day,num,label,account,center,net,vat,cash,kind,bill,source})
 for(const e of d.logs.filter(e=>e.action==='expense')){
  const last=log.get(e.ref),p=e.payload,record={...p,ref:e.ref,rev:last.id,state:last.action}
  costs.push(record)
  if(['accept','undo'].includes(last.action))flows.push({day:p.due,cents:-Number(p.gross),cost:true})
 }
 const costMap=new Map(costs.map(c=>[c.ref,c]))
 for(const e of d.logs){
  const p=costMap.get(e.ref)
  if(!p)continue
  const sign=['reverse','undo'].includes(e.action)?-1:1,book=['accept','reverse'].includes(e.action)
  if(e.action==='expense'||(e.action==='reverse'&&e.payload.from==='expense'))continue
  line(e.action==='accept'?p.date:e.day,p.number,action280[e.action]+' · '+p.seller,p.account,p.center,book?sign*(p.gross-p.vat):0,book?sign*Number(p.vat):0,book?0:-sign*Number(p.gross),'cost',null,'K'+e.id)
 }
 const events=new Map()
 for(const e of d.events){
  if(!events.has(e.bill))events.set(e.bill,[])
  events.get(e.bill).push(e)
 }
 for(const b of d.bills){
  const hist=events.get(b.id)||[],doc=b.doc,rule=log.get('bill:'+b.id)?.payload
  if(['approved','sent','cancelled'].includes(b.state)){
   const calc=f100Calc(doc),known=calc.gross===b.gross&&b.gross>0
   if(!known)notices.push((b.num||b.id)+' ohne eindeutige Steueraufteilung')
   const vat=known?calc.vat:0
   const issue=hist.find(e=>['approve','import'].includes(e.op))
   const put=(day,num,label,net,tax,cash,src)=>line(day,num,label,'Provision',doc.order||doc.project,net,tax,cash,known?'sale':'legacy',b,src)
   put(doc.date||issue?.day||d.today,b.num,'Ausgangsrechnung',b.gross-vat,vat,0,issue?'B'+issue.id:'Altbeleg')
   let credited=0,taxCredited=0
   for(const e of hist.slice().reverse()){
    const amount=Number(e.amount||0)
    if(['credit','cancel'].includes(e.op)){
     credited+=amount
     const correction=Math.round(vat*credited/b.gross)-taxCredited
     taxCredited+=correction
     put(e.day,e.number,f100Labels[e.op],-amount+correction,-correction,0,'B'+e.id)
    }
    if(['pay','refund','import'].includes(e.op)&&amount)put(e.day,b.num,action280[e.op]||f100Labels[e.op],0,0,(e.op==='refund'?-1:1)*amount,e.ref||'B'+e.id)
   }
  }
  if(['sent','approved','cancelled'].includes(b.state)&&f100Due(b)!==0){
   const parts=instalments280(b,rule),first=parts[0]?.day||b.due
   const age=first?Math.max(0,Math.floor((Date.parse(d.today)-Date.parse(first))/86400000)):0
   const available=b.state==='sent'&&b.delivery280!=='sent'&&!b.dispute
   const next=b.level<4&&b.due?date280(b.due,0,Number((d.policy.days||[1,7,14,30])[b.level])):null
   const status=f100Due(b)<0?'Rückzahlung offen':!available?f100Status(b):rule?.mode==='pause'?'Mahnsperre':rule?.mode==='rates'?'Ratenplan':!next?'Letzte Mahnstufe':hist.some(e=>e.op==='remind'&&e.day===d.today)?'Heute gemahnt':next<=d.today?'Mahnung prüfen':'Nächste Prüfung '+next
   due.push({b,rule,parts,first,age,status,available})
   if(f100Due(b)<0)flows.push({day:d.today,cents:f100Due(b),cost:true})
   else if(available&&rule?.mode!=='pause')flows.push(...parts)
  }
 }
 journal.sort((a,b)=>b.day.localeCompare(a.day))
 const balance=Number(d.policy.opening||0)+sum280(journal,l=>l.cash)
 const forecast=[30,60,90].map(days=>{
  const range=flows.filter(f=>f.day&&f.day<=date280(d.today,0,days))
  const incoming=sum280(range,x=>Math.max(0,x.cents)),outgoing=sum280(range,x=>Math.min(0,x.cents))
  return {days,incoming,outgoing,total:balance+incoming+outgoing}
 })
 return {log,bills,costs,due,journal,notices,balance,forecast}
}
// Local UBL test object. No upload, routing, signature or official validation.
function xml280(b){
 const d=b.doc,c=f100Calc(d),x=s=>String(s??'').replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;')
 check220(b.num&&['approved','sent'].includes(b.state)&&!b.credit&&b.gross===c.gross&&d.date&&d.destination&&d.taxId,'Nur freigegebene, unkorrigierte Rechnungen mit vollständigen Positionen und Stammdaten sind exportierbar.')
 const party=(k,n,a)=>'<cac:Accounting'+k+'Party><cac:Party><cac:PostalAddress><cbc:StreetName>'+x(a)+'</cbc:StreetName></cac:PostalAddress><cac:PartyLegalEntity><cbc:RegistrationName>'+x(n)+'</cbc:RegistrationName></cac:PartyLegalEntity></cac:Party></cac:Accounting'+k+'Party>'
 const amount=(k,v)=>'<cbc:'+k+' currencyID="EUR">'+eur280(v)+'</cbc:'+k+'>'
 const tax=(k,t)=>'<cac:'+k+'><cbc:ID>'+(+t?'S':'Z')+'</cbc:ID><cbc:Percent>'+x(t)+'</cbc:Percent><cac:TaxScheme><cbc:ID>VAT</cbc:ID></cac:TaxScheme></cac:'+k+'>'
 const groups=new Map()
 const rows=d.lines.map((l,i)=>{
  const v=f100Calc({lines:[l]}),g=groups.get(l.tax)||{net:0,vat:0};g.net+=v.net;g.vat+=v.vat;groups.set(l.tax,g)
  return '<cac:InvoiceLine><cbc:ID>'+(i+1)+'</cbc:ID><cbc:InvoicedQuantity unitCode="C62">'+x(l.qty)+'</cbc:InvoicedQuantity>'+amount('LineExtensionAmount',v.net)+'<cac:Item><cbc:Name>'+x(l.title+' · '+(l.unit||''))+'</cbc:Name>'+tax('ClassifiedTaxCategory',l.tax)+'</cac:Item><cac:Price>'+amount('PriceAmount',Math.round(Number(l.price)*100))+'</cac:Price></cac:InvoiceLine>'
 }).join('')
 const xml='<?xml version="1.0" encoding="UTF-8"?><Invoice xmlns="urn:oasis:names:specification:ubl:schema:xsd:Invoice-2" xmlns:cac="urn:oasis:names:specification:ubl:schema:xsd:CommonAggregateComponents-2" xmlns:cbc="urn:oasis:names:specification:ubl:schema:xsd:CommonBasicComponents-2"><cbc:ID>'+x(b.num)+'</cbc:ID><cbc:IssueDate>'+x(d.date)+'</cbc:IssueDate><cbc:DueDate>'+x(b.due)+'</cbc:DueDate><cbc:InvoiceTypeCode>380</cbc:InvoiceTypeCode><cbc:Note>TEST · Keine Forderung · '+x(d.notice190)+'</cbc:Note><cbc:DocumentCurrencyCode>EUR</cbc:DocumentCurrencyCode>'+party('Supplier',d.issuer,d.address)+party('Customer',d.customer,d.destination)+'<cac:TaxTotal>'+amount('TaxAmount',c.vat)+[...groups].map(([t,g])=>'<cac:TaxSubtotal>'+amount('TaxableAmount',g.net)+amount('TaxAmount',g.vat)+tax('TaxCategory',t)+'</cac:TaxSubtotal>').join('')+'</cac:TaxTotal><cac:LegalMonetaryTotal>'+amount('LineExtensionAmount',c.net)+amount('TaxExclusiveAmount',c.net)+amount('TaxInclusiveAmount',c.gross)+amount('PayableAmount',c.gross)+'</cac:LegalMonetaryTotal>'+rows+'</Invoice>'
 const parsed=invoice220(xml)
 check220(parsed.cents===b.gross&&parsed.gross===b.gross&&parsed.number===b.num&&parsed.count===d.lines.length,'Abweichung bei XML-Rückprüfung. Beleg prüfen.')
 return xml
}
function start280(){
 if(!profile?.owner||!gwWorkspace()||document.getElementById('money280'))return
 const el=document.createElement('dialog'),btn=button220,h=h220,m=f100Money
 el.id='money280'
 el.innerHTML='<header><b>Finanzübersicht · R280</b>'+btn('reload','Aktualisieren')+btn('exit','Schließen')+'</header><aside>Testbetrieb · Nur fiktive Daten. Kein Echtversand, keine Bankbewegung und keine produktive Rechnung.</aside><nav></nav><output role="status"></output><main>Finanzdaten werden geladen …</main>'
 document.body.append(el);el.showModal()
 const $=s=>el.querySelector(s),root=$('main'),nav=$('nav'),hint=$('output')
 let d,a,page='overview',filter='',group='trade',month='',sheet=[],busy=false,dirty=false,source=null
 const rpc=(op,p={})=>request220('gw_money280',{op,p})
 const discard=()=>!dirty||confirm('Nicht gespeicherte Eingaben verwerfen?')
 el.oncancel=e=>{if(busy||!discard())e.preventDefault()}
 el.onclose=()=>el.remove()
 el.oninput=e=>{if(e.target.closest('form'))dirty=true}
 async function safe(fn){
  if(busy)return
  busy=true;el.setAttribute('aria-busy','true');hint.textContent=''
  try{await fn()}catch(err){hint.textContent=error280(err);hint.scrollIntoView({block:'nearest'})}
  finally{busy=false;el.removeAttribute('aria-busy')}
 }
 async function load(message=''){
  const result=await rpc('read')
  if(!el.isConnected)return
  check220(result?.test_only&&Array.isArray(result.bills),'Testdaten nicht verfügbar.')
  d=result;a=model280(d);dirty=false;source=null;draw();hint.textContent=message
 }
 const field=(k,l,v='',type='text',extra='required')=>input220(k,l,type,'value="'+h(v)+'" '+extra)
 const reason=()=>field('reason','Begründung','','text','required minlength="4" maxlength="500"')
 const form=(k,body,label)=>'<form data-op="'+k+'"><div class="grid280">'+body+'</div><button type="submit">'+h(label)+'</button></form>'
 const cards=rows=>'<div class="grid280">'+rows.map(([t,v,link])=>'<article><small>'+h(t)+'</small><strong>'+h(v)+'</strong>'+(link?btn('page','Details',link):'')+'</article>').join('')+'</div>'
 const heading=(t,n)=>'<h3>'+h(t)+(n==null?'':' · '+n)+'</h3>'
 const xlsx=rows=>{sheet=rows;return table220(rows)+(rows.length>1?btn('xlsx','Excel exportieren'):'<p>Keine passenden Buchungen.</p>')}
 const book=b=>btn('bill',b.num||'Entwurf #'+b.id,b.id)
 const period=()=>field('period','Buchungsmonat · leer für alle',month,'month','')
 const journal=()=>a.journal.filter(x=>x.day.startsWith(month))
 function overview(){
  const lines=journal(),sales=lines.filter(x=>x.kind==='sale'),cost=lines.filter(x=>x.kind==='cost')
  const net=sum280(sales,x=>x.net),expense=sum280(cost,x=>x.net),tax=sum280(sales,x=>x.vat),input=sum280(cost,x=>x.vat)
  const open=a.due.filter(x=>x.b.state==='sent'&&x.b.delivery280!=='sent'&&f100Due(x.b)>0)
  const groups={trade:'Gewerk',company:'Fachbetrieb',channel:'Werbekanal',employee:'Mitarbeiter'}
  const buckets=new Map()
  for(const x of sales){
   const key=x.bill.doc[group]||'Ohne Zuordnung'
   buckets.set(key,(buckets.get(key)||0)+x.net)
  }
  const max=Math.max(1,...buckets.values())
  const ages=[0,1,31,61,91].map((v,i,arr)=>[i?i===4?'Über 90 Tage':v+'–'+(arr[i+1]-1)+' Tage':'Noch nicht fällig',m(sum280(open.filter(x=>x.age>=v&&x.age<(arr[i+1]||Infinity)),x=>f100Due(x.b)))])
  return (d.rate==null?'<aside>Steuersatz fehlt. Bitte zuerst die Unternehmensstammdaten prüfen.</aside>':'')+
   heading('Abrechnung und Geldfluss')+period()+cards([
    ['Provisionen netto',m(net),'plans'],['Kosten netto',m(expense),'costs'],['Differenz vor weiteren Kosten',m(net-expense)],
    ['Zahlungen abzüglich Erstattungen',m(sum280(lines.filter(x=>x.kind!=='cost'),x=>x.cash)),'journal'],
    ['Umsatzsteuer aus Belegen',m(tax)],['Erfasste Vorsteuer',m(input)],['Steuersaldo · Vorschau',m(tax-input)],['Geldfluss inkl. Ausgaben',m(sum280(lines,x=>x.cash))]])+
   '<p>Belegbasierte Vorschau. Teilkorrekturen anteilig verteilt. Keine Steueranmeldung. Altbelege ohne Aufteilung zählen nur zum Geldfluss.</p>'+
   (a.notices.length?'<details><summary>'+a.notices.length+' Belege prüfen</summary>'+a.notices.map(h).join('<br>')+'</details>':'')+
   heading('Aufteilung der Nettoprovisionen')+choice220('group','Gruppieren nach',Object.entries(groups))+
   ([...buckets].sort((a,b)=>b[1]-a[1]).map(([k,v])=>'<div class="bar280"><span>'+h(k)+'</span><progress max="'+max+'" value="'+Math.max(0,v)+'"></progress><b>'+m(v)+'</b></div>').join('')||'<p>Noch keine aufgeschlüsselten Umsätze.</p>')+
   heading('Offene Posten und Liquidität · Stand '+d.today)+cards([['Offene Forderungen',m(sum280(open,x=>f100Due(x.b))),'due'],['Davon überfällig',m(sum280(open.filter(x=>x.age),x=>f100Due(x.b)))],['Rückzahlungen offen',m(sum280(a.due,x=>Math.max(0,-f100Due(x.b))))],['Startbestand + Geldfluss',m(a.balance),'policy']])+
   table220([['Fälligkeit des nächsten Postens','Offener Saldo'],...ages])+
   heading('Liquiditätsvorschau')+table220([['Zeitraum','Zuflüsse','Abflüsse','Planbestand'],...a.forecast.map(x=>['Bis '+x.days+' Tage',m(x.incoming),m(x.outgoing),m(x.total)])])+
   '<p>Kumuliert ab heute inklusive überfälliger Beträge. Nur zugestellte, unstrittige Forderungen ohne Mahnsperre, fällige Raten, freigegebene Kosten und offene Erstattungen. Unabhängig vom Monatsfilter.</p>'+
   btn('bank','Kontoauszug oder E-Rechnung einlesen')
 }
 function bills(){
  const matches=d.bills.filter(b=>[b.num,b.doc.customer,b.doc.project,b.doc.order,f100Status(b)].join(' ').toLowerCase().includes(filter.toLowerCase()))
  return heading('Rechnungen und Freigaben',matches.length)+field('find','Nummer, Empfänger, Auftrag oder Status',filter,'search','')+
   '<p>Entwürfe in der Auftragsakte anlegen. XML-Testdateien werden auf Nummer, Positionsanzahl und Summen zurückgelesen. Keine amtliche XRechnung-Prüfung.</p>'+
   matches.map(b=>'<article>'+book(b)+' <b>'+h(f100Status(b))+' · '+m(b.gross-b.credit)+'</b><p>'+h([b.doc.order,b.doc.project,b.doc.customer].filter(Boolean).join(' · '))+'</p>'+(['approved','sent'].includes(b.state)&&!b.credit&&!b.legacy?btn('xml','Test-XML prüfen & speichern',b.id):'')+'</article>').join('')
 }
 function plans(){
  const rows=d.plans.map(t=>{
   const b=d.bills.find(x=>x.job===t.job),gap=t.recommended_net_cents==null||t.actual_net_cents==null?null:t.actual_net_cents-t.recommended_net_cents
   return [b?.doc.order||t.numbers?.order_number||t.numbers?.inquiry_number||t.job,t.payer==='supplier'?'Fachbetrieb':t.payer==='buyer'?'Kunde':t.payer,t.tariff_id,...[t.order_net_cents,t.recommended_net_cents,t.actual_net_cents,gap,t.gross].map(n=>n==null?'–':m(n)),!b?'Beleg fehlt':b.state==='cancelled'?'Storniert':b.gross-b.credit!==t.gross?'Abweichung':b.settled?'Abgerechnet':f100Status(b),t.success_condition,t.due_condition]
  })
  return heading('Provisionen und Planabweichungen',rows.length)+xlsx([['Auftrag','Zahler','Tarif','Auftrag netto','Empfohlen netto','Vereinbart netto','Differenz','Plan brutto','Status','Erfolg','Fälligkeit'],...rows])+btn('page','Zu den Rechnungen','bills')
 }
 function outstanding(){
  return heading('Offene Posten und Mahnwesen',a.due.length)+btn('bank','Kontoauszug abgleichen')+
   '<p>Rechnungsnummer anklicken für Versand, Zahlung, Erstattung oder Mahnung. Ratenpläne pausieren Mahnungen bis zur manuellen Fortsetzung.</p>'+
   (a.due.slice().sort((x,y)=>y.age-x.age).map(({b,rule,parts,first,status,available})=>{
    const active=['pause','rates'].includes(rule?.mode),val=f100Due(b)
    return '<article>'+book(b)+' <b>'+h(status)+' · '+m(Math.abs(val))+'</b><p>'+h(b.doc.customer)+' · '+h(first||'–')+' · Mahnstufe '+b.level+'</p>'+
    (active?'<p>'+h(rule.reason)+'</p>':'')+(rule?.mode==='rates'&&val>0?table220([['Fällig','Rest je Rate'],...parts.map(r=>[r.day,m(r.cents)])]):'')+
    (available&&val>0?'<details><summary>Raten und Mahnsperre bearbeiten</summary>'+form('terms',choice220('mode','Maßnahme',[[active?'resume':'pause',active?'Vereinbarung beenden und Mahnwesen fortsetzen':'Mahnungen pausieren'],['rates','Monatliche Raten vereinbaren']])+field('count','Anzahl bei Raten',2,'number','min="2" max="36"')+field('start','Erste Rate',d.today,'date','min="'+d.today+'"')+input220('id','','hidden','value="'+b.id+'"')+reason(),'Vereinbarung speichern')+'</details>':'')+'</article>'
   }).join('')||'<p>Keine offenen Beträge.</p>')
 }
 function expenses(){
  const available=d.receipts.filter(r=>!a.log.has('expense:'+r.ref))
  const p=source||{},gross=p.cents!=null?eur280(p.credit==='true'?-Math.abs(p.cents):p.cents):''
  return heading('Eingangsrechnungen und Ausgaben')+btn('bank','XML einlesen und prüfen')+
   available.map(t=>btn('source',t.seller+' · '+t.number,t.id)).join('')+(source?btn('manual','Manuell erfassen'):'')+
   '<p>Geprüfte Eingangsbelege übernehmen oder Kosten manuell erfassen. Gutschriften mit negativem Vorzeichen angeben.</p>'+
   form('expense',field('seller','Lieferant',p.seller)+field('number','Belegnummer',p.number)+field('date','Belegdatum',p.date||d.today,'date')+field('due','Zahlungsziel',d.today,'date')+field('gross','Brutto in €',gross)+field('vat','Anrechenbare Vorsteuer in €')+field('category','Kategorie')+field('account','Sachkonto')+field('center','Kostenstelle')+
   choice220('job','Auftrag',[['','Ohne Zuordnung'],...d.plans.map(t=>[t.job,d.bills.find(b=>b.job===t.job)?.doc.order||t.numbers?.order_number||t.numbers?.inquiry_number||t.job])]),'Kosten zur Prüfung erfassen')+
   a.costs.map((t,i)=>'<article><b>'+h(t.seller)+' · '+h(t.number)+' · '+m(Number(t.gross))+'</b><p>'+h(action280[t.state])+' · '+h(t.category)+' · '+h(t.center)+' · Ziel '+h(t.due)+'</p>'+
   ({expense:[['accept','Freigeben'],['reverse','Stornieren']],accept:[['payable','Zahlung simulieren'],['reverse','Stornieren']],undo:[['payable','Zahlung simulieren'],['reverse','Stornieren']],payable:[['undo','Ausgleich rückgängig machen']],reverse:[]}[t.state]||[]).map(([k,l])=>btn(k,l,i)).join('')+'</article>').join('')
 }
 function rules(){
  const p=d.policy
  return heading('Freigabe und Buchungsperioden')+'<p>Ab der Grenze ist eine zweite berechtigte Person erforderlich. 0 deaktiviert die Pflicht. Eine Sperre gilt bis einschließlich des gewählten Tages und lässt sich hier nur verlängern. Sie betrifft neue Buchungen in vergangenen Perioden.</p>'+
   form('policy',field('threshold','Vier Augen ab brutto in €',eur280(p.threshold||0))+field('opening','Anfangsbestand in €',eur280(p.opening||0))+field('locked','Gesperrt bis',p.locked||'','date','max="'+date280(d.today,0,-1)+'"')+(p.days||[1,7,14,30]).map((v,i)=>field('d'+i,'Stufe '+(i+1)+' · Tage ab Fälligkeit',v,'number','min="1" max="999" required')).join('')+reason(),'Regeln speichern')+
   heading('Persönliche Freigabegrenzen')+'<p>Limite vergeben keine Zugriffsrechte. Die Person muss bereits für die Rechnungsprüfung zugelassen sein. 0 sperrt ihre Freigabe.</p>'+
   (d.reviewers?.length?form('limit',choice220('user','Prüfende Person',d.reviewers.map(t=>[t.id,t.name||t.id]))+field('cap','Maximaler Bruttobetrag in €')+reason(),'Limit speichern'):'<p>Keine aktive Person mit Freigaberecht vorhanden. Vor Aktivierung des Vier-Augen-Prinzips in der Teamverwaltung einrichten.</p>')+
   table220([['Prüfende Person','Limit'],...[...a.log].filter(([k])=>k.startsWith('limit:')).map(([k,l])=>[d.reviewers?.find(r=>r.id===k.substring(6))?.name||k.substring(6),m(l.payload.cap)])])
 }
 function ledger(){
  return heading('Buchungsjournal')+period()+'<p>Beträge in Euro. Erlöse und Kosten jeweils positiv, Korrekturen negativ. Kein DATEV-Buchungsstapel.</p>'+
   xlsx([['Datum','Beleg','Vorgang','Konto / Bereich','Kostenstelle / Auftrag','Netto','Steuer','Brutto','Geldfluss','Referenz'],...journal().map(l=>[l.day,l.num,l.label,l.account,l.center,...(l.kind==='legacy'?['–','–']: [eur280(l.net),eur280(l.vat)]),eur280(l.net+l.vat),eur280(l.cash),l.source])])
 }
 function audit(){
  const rows=[...d.events.map(e=>[e.at,a.bills.get(e.bill)?.num||'#'+e.bill,f100Labels[e.op]||action280[e.op]||e.op,e.actor,e.reason,e.ref||e.number]),
   ...d.logs.map(l=>[l.created,l.ref,action280[l.action],l.actor,l.payload.reason,'K'+l.id])]
  return heading('Änderungsprotokoll')+xlsx([['Zeit','Vorgang','Aktion','Benutzer','Begründung','Referenz'],...rows.sort((x,y)=>y[0].localeCompare(x[0]))])
 }
 function draw(){
  const pages={overview:'Übersicht',bills:'Rechnungen ('+d.bills.filter(b=>b.state==='review').length+' zur Prüfung)',plans:'Provisionen',due:'Offen ('+a.due.length+')',costs:'Kosten ('+a.costs.filter(c=>c.state==='expense').length+')',journal:'Journal',audit:'Protokoll',policy:'Regeln'}
  nav.innerHTML=Object.entries(pages).map(([k,v])=>btn('page',v,k)).join('')
  nav.querySelector('[data-index="'+page+'"]').setAttribute('aria-current','page')
  root.innerHTML=({overview,bills,plans,due:outstanding,costs:expenses,journal:ledger,audit,policy:rules})[page]()
  if($('[name=group]'))$('[name=group]').value=group
  el.scrollTop=0;dirty=false
 }
 el.onchange=e=>{
  const {name,value}=e.target
  if(name==='period')month=value
  else if(name==='find')filter=value
  else if(name==='group')group=value
  else return
  draw()
 }
 async function write(op,p){
  const res=await rpc(op,{...p,confirm:'yes'})
  check220(res?.test_only&&res.saved===op,'Speicherung nicht bestätigt. Bitte Ansicht aktualisieren.')
  dirty=false
  await load(action280[op]+' · Testbetrieb')
 }
 el.onsubmit=e=>{
  e.preventDefault()
  const formEl=e.target,op=formEl.dataset.op,v=Object.fromEntries(new FormData(formEl))
  safe(async()=>{
   if(op==='policy'){
    if(cents220(v.threshold)>0&&!d.reviewers?.length&&!confirm('Es gibt keine aktive zweite Person. Die Freigabe ab der Grenze wird blockiert. Regel trotzdem setzen?'))return
    if(v.locked&&v.locked!==d.policy.locked&&!confirm('Buchungen bis einschließlich '+v.locked+' dauerhaft sperren?'))return
    return write(op,{...v,opening:cents220(v.opening),threshold:cents220(v.threshold),days:[0,1,2,3].map(i=>Number(v['d'+i])),rev:a.log.get('policy')?.id||0})
   }
   if(op==='limit'){
    const user=v.user.trim().toLowerCase()
    check220(/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(user),'Eine gültige Benutzer-ID eingeben.')
    return write(op,{...v,user,cap:cents220(v.cap),rev:a.log.get('limit:'+user)?.id||0})
   }
   if(op==='expense')return write(op,{...v,source:source?.ref||'',gross:cents220(v.gross),vat:cents220(v.vat)})
   if(op==='terms')return write(v.mode,{...v,rev:a.bills.get(Number(v.id)).rev})
  })
 }
 el.onclick=e=>{
  const target=e.target.closest('button[data-do]')
  if(!target)return
  const {do:k,index:i}=target.dataset
  safe(async()=>{
   if(k==='xlsx')return download220(sheet,'Gewerkora-Test-'+page+'-'+d.today)
   if(!discard())return
   if(k==='exit')return el.close()
   if(k==='reload')return load('Aktualisiert')
   if(k==='page'){page=i;source=null;draw();return}
   if(k==='source'||k==='manual'){source=d.receipts.find(t=>t.id===Number(i));draw();return}
   if(k==='bank'){el.close();start220('finance');return}
   if(k==='bill'){
    const b=a.bills.get(Number(i)),r=await f100RPC(b.job,'read',b.id)
    if(el.isConnected){await f100Show(r);el.close()}
    return
   }
   if(k==='xml'){
    const b=a.bills.get(Number(i)),xml=xml280(b)
    save29(new Blob([xml],{type:'application/xml'}),'TEST-'+b.num+'.xml')
    hint.textContent='XML zurückgelesen. Nummer, Summen und Positionsanzahl stimmen überein. Keine offizielle Validierung.'
    return
   }
   if(['accept','reverse','undo','payable'].includes(k)){
    const c=a.costs[Number(i)]
    const why=['reverse','undo'].includes(k)?prompt('Begründung mit mindestens vier Zeichen'):''
    if(why===null||!confirm('Testvorgang für '+c.number+' über '+m(Number(c.gross))+' bestätigen?'))return
    return write(k,{ref:c.ref,rev:c.rev,reason:why})
   }
  })
 }
 safe(()=>load())
}
document.addEventListener('click',e=>{if(e.target.closest('[data-open280]'))start280()})
