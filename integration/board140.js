;/* R121–140. Session-scoped management reporting, no writes to the ledger. */
const b140Tabs=['Übersicht','Finanzen','Vertrieb','Betrieb','Team','Marketing','Fachbetriebe','Analyse']
const b140Date=new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Berlin'})
const b140Day=t=>t&&Number.isFinite(Date.parse(t))?b140Date.format(new Date(t)):''
const b140Diff=(a,b)=>Math.round((Date.parse(a)-Date.parse(b))/86400000)
const b140Euro=new Intl.NumberFormat('de-DE',{style:'currency',currency:'EUR'})
const b140Money=v=>Number.isFinite(v)?b140Euro.format(v/100):'–'
const b140Pct=(n,d)=>d>0&&Number.isFinite(n)?(100*n/d).toLocaleString('de-DE',{maximumFractionDigits:1})+' %':'–'
const b140Sum=(xs,fn)=>xs.reduce((s,x)=>s+Number(fn(x)),0)
const b140Group=(xs,fn)=>{
 const m=new Map()
 for(const x of xs){const k=fn(x)||'Ohne Angabe';if(!m.has(k))m.set(k,[]);m.get(k).push(x)}
 return [...m].sort((a,b)=>b[1].length-a[1].length)
}
function b140Period(day,f){
 let a=day,b=day
 if(f.unit==='Woche')a=w110Day(day,-((new Date(day).getUTCDay()+6)%7))
 if(f.unit==='Monat')a=day.slice(0,7)+'-01'
 if(f.unit==='Quartal')a=day.slice(0,5)+String(Math.floor((+day.slice(5,7)-1)/3)*3+1).padStart(2,'0')+'-01'
 if(f.unit==='Jahr')a=day.slice(0,4)+'-01-01'
 if(f.unit==='Individuell'){a=f.from;b=f.to}
 const n=b140Diff(b,a)+1
 if(!a||!b||!Number.isFinite(n)||n<1||b>day)return null
 const prior=t=>t.slice(5)==='02-29'?String(+t.slice(0,4)-1)+'-02-28':String(+t.slice(0,4)-1)+t.slice(4)
 return [a,b,...(f.compare==='Vorjahr'?[prior(a),prior(b)]:[w110Day(a,-n),w110Day(a,-1)])]
}
// Nearest neighbours from older cases at the same age. Only use fully observed horizons.
function b140Forecast(history,pending,horizon){
 const groups=new Map(),out=[]
 for(const j of pending){
  const key=JSON.stringify([j.age,j.kind,j.region,j.sector])
  if(!groups.has(key)){
   const sample=history.filter(h=>h.age>=j.age+horizon&&(h.first===null||h.first>j.age))
    .map(h=>({h,d:Number(h.kind!==j.kind)+Number(!j.region||h.region!==j.region)+2*Number(!j.sector||h.sector!==j.sector)}))
    .sort((a,b)=>a.d-b.d).slice(0,40)
   const won=sample.filter(({h})=>h.first>j.age&&h.first<=j.age+horizon)
   const weights=xs=>b140Sum(xs,x=>1/(1+x.d))
   const valid=sample.length>=10&&won.length>=3
   const rate=valid?weights(won)/weights(sample):null
   groups.set(key,{n:sample.length,rate,amount:valid?Math.round(b140Sum(won,x=>x.h.value/(1+x.d))/weights(sample)):null})
  }
  out.push({...groups.get(key),j})
 }
 return out
}
let b140=null
function b140Reset(){b140=null}
function b140Staff(open,due){
 return '<div class="b140 staff140">'+[['Offene Aufgaben',open.length,'all'],['Fällig',due.length,'due'],['Termine','Kalender','calendar']].map(([label,n,id])=>'<button type="button" data-action="erp_staff_app" data-id="'+id+'">'+label+'<b>'+n+'</b></button>').join('')+'</div>'
}
function b140Start(db,ledger,journal){
 const day=berlinDate()
 const prev=b140?.user===profile?b140:null
 b140={user:profile,db,ledger,lab:journal?.test_only===true&&!journal.locked?journal.data:null,day,stamp:new Date().toLocaleTimeString('de-DE',{timeZone:'Europe/Berlin'}),tab:prev?.tab||0,
 f:prev?.f||{unit:'Monat',from:day.slice(0,7)+'-01',to:day,compare:'Vorperiode',region:'',sector:'',person:'',target:'',orders:'',budget:'500',idle:'7'},
 layout:prev?.layout||{},hidden:prev?.hidden||new Set(),wide:prev?.wide||new Set()}
 return '<section class="b140" id="board140">'+b140Render()+'</section>'
}
function b140Render(){
 const s=b140,{db,ledger,day,tab,f}=s
 s.origin=null
 s.details=[]
 const e=x=>esc(String(x??'')),money=b140Money,pct=b140Pct,sum=b140Sum
 const note=x=>'<small>'+e(x)+'</small>'
 const app=(name,id)=>opButton(name,'erp_app',id,true)
 const action=(act,label,attr='')=>'<button type="button" data-b140="'+act+'" '+attr+'>'+label+'</button>'
 const select=(k,label,options)=>'<label>'+label+'<select data-f140="'+k+'">'+options.map(x=>{
  const [v,t]=Array.isArray(x)?x:[x,x];return '<option value="'+e(v)+'" '+(f[k]===v?'selected':'')+'>'+e(t)+'</option>'
 }).join('')+'</select></label>'
 const field=(k,label,type='number')=>'<label>'+label+'<input data-f140="'+k+'" type="'+type+'" '+(type==='date'?'max="'+day+'"':'min="0" step="any"')+' value="'+e(f[k])+'"></label>'
 const top='<div class="b140-top"><div><small>GESCHÄFTSFÜHRUNG · R670</small><h1>Unternehmenscockpit</h1></div><div class="b140-links">'+note('Stand '+s.stamp+' Uhr · Berlin')+shortcut350()+shortcut390('team','Prüfzentrale')+link480()+launch520()+orderLink540()+crmLink550()+queueButton560()+link600('docs')+link600('lots')+link600('finance')+link600('mail')+link600('sales')+link600('rules')+link580('firms')+link580('roster')+app('Aktualisieren','erp_dashboard')+'</div></div>'
 const jobs=db?.hub?.cases
 const navigation='<nav aria-label="Dashboardansichten">'+b140Tabs.map((t,i)=>action('tab:'+i,e(t),'aria-pressed="'+(i===tab)+'"')).join('')+'</nav>'
 if(!Array.isArray(jobs)){
  const routes=['erp_home','approval_review','erp_pipeline','orders','r26_team','erp_marketing','erp_directory','erp_reports']
  return top+navigation+'<article><h2>'+e(b140Tabs[tab])+'</h2><p role="alert">Unternehmensdaten fehlen. Die Abfrage der Betriebsdaten ist fehlgeschlagen. Bitte aktualisieren oder die Inhabersitzung prüfen.</p>'+app('Erneut laden','erp_dashboard')+app('Bereich direkt öffnen',routes[tab])+app('Zugang prüfen','security_review')+'</article>'
 }
 const members=db.members||[],records=(db.records||[]).filter(x=>x.data&&x.data.state!=='Verworfen')
 const options=k=>[['','Alle'],...[...new Set(jobs.map(j=>j[k]).filter(Boolean))].sort().map(v=>[v,k==='sector'?t(v):v])]
 if(f.region&&!jobs.some(j=>j.region===f.region))f.region=''
 if(f.sector&&!jobs.some(j=>j.sector===f.sector))f.sector=''
 if(f.person&&!members.some(m=>m.uid===f.person))f.person=''
 const advanced=f.region||f.sector||f.person
 const filters='<div class="b140-tools">'+select('unit','Zeitraum',['Heute','Woche','Monat','Quartal','Jahr','Individuell'])+(f.unit==='Individuell'?field('from','Von','date')+field('to','Bis','date'):'')+select('compare','Vergleich',['Vorperiode','Vorjahr'])+
 select('region','Region',options('region'))+select('sector','Gewerk',options('sector'))+select('person','Zuständig',[['','Alle'],...members.map(m=>[m.uid,m.name])])+action('clear','Zurücksetzen')+'</div>'
 const bar=top+navigation+filters
 const range=b140Period(day,f)
 if(!range)return bar+'<p role="alert">Bitte einen gültigen Zeitraum bis einschließlich heute wählen.</p>'
 const [a,b,c,d]=range,inside=t=>t>=a&&t<=b,before=t=>t>=c&&t<=d
 const selection=new Set((db.assigned||[]).filter(x=>x.person===f.person).map(x=>x.job))
 const all=jobs.filter(j=>(!f.region||j.region===f.region)&&(!f.sector||j.sector===f.sector)&&(!f.person||selection.has(j.id))).map(j=>({...j,start:b140Day(j.created_at),stage:j.stage||'new',last:b140Day(j.activity||j.created_at)}))
 const indexed=new Map(all.map(j=>[j.id,j])),now=all.filter(j=>inside(j.start)),prev=all.filter(j=>before(j.start))
 const billsOK=Array.isArray(ledger?.rows)||Array.isArray(db.hub.bills)
 const bills=(Array.isArray(ledger?.rows)?ledger.rows: (db.hub.bills||[]).map(t=>({...t,state:'sent',credit:0,legacyOnly:true})))
  .filter(t=>!t.peer&&(!advanced||indexed.has(t.job))).map(t=>({...t,date:t.doc?.date||t.issued,value:+t.gross-Number(t.credit||0),balance:Math.max(0,+t.gross-Number(t.credit||0)-t.paid)}))
 const valid=bills.filter(t=>['approved','sent'].includes(t.state)),issued=valid.filter(t=>inside(t.date)),prior=valid.filter(t=>before(t.date))
 const revenue=xs=>billsOK?sum(xs,x=>x.value):null
 const debt=valid.filter(t=>t.state==='sent'&&t.balance>0),late=debt.filter(t=>t.due&&t.due<day)
 const costs=records.filter(x=>x.kind==='ledger'&&(!advanced||indexed.has(x.job)))
 const expenses=(fn)=>Array.isArray(db.records)?sum(costs.filter(x=>fn(x.data.date)),x=>x.data.cents):null
 const active=all.filter(j=>j.stage!=='done'),orders=now.filter(j=>j.ord),tasks=(db.tasks||[]).filter(t=>indexed.has(t.job)&&t.due&&t.due<day)
 const unowned=active.filter(j=>!j.assignee),idle=active.filter(j=>j.last&&b140Diff(day,j.last)>=Math.max(1,+f.idle||7))
 const offers=new Set((db.offers||[]).map(x=>x.job)),paid=new Set(valid.filter(t=>t.state==='sent'&&t.value>0&&!t.balance).map(t=>t.job))
 const invoiced=new Set(valid.map(t=>t.job)),unbilled=all.filter(j=>billsOK&&j.ord&&j.stage==='done'&&!invoiced.has(j.id))
 const review=bills.filter(x=>x.state==='review'),ready=valid.filter(t=>t.state==='approved')
 const list=(title,rows,render,html,attr='')=>{
  const id=s.details.push({title,rows,render})-1
  return action('detail:'+id,html,attr)
 }
 const job=j=>'<div><b>'+e(j.ord||j.ref||j.title||'Vorgang')+'</b>'+note([j.title,j.region,j.assignee||'Ohne Zuordnung',opsStages[j.stage],j.next_action].filter(Boolean).join(' · '))+'</div>'+opButton('Akte öffnen','ops_case',j.id,true)
 const bill=t=>'<div><b>'+e(t.num||'Entwurf')+' · '+money(t.value)+'</b>'+note((t.date||'–')+' · Rest '+money(t.balance)+' · Fällig '+(t.due||'–'))+'</div>'+(t.legacyOnly?app('Finanzen','finance'):f100Btn('record','Beleg öffnen',t.job+'|'+t.id,true))
 const task=t=>'<div>'+e(t.title)+note(t.due)+'</div>'+opButton('Akte','ops_case',t.job,true)
 const row=(title,xs,fn=job,value=xs.length)=>list(title,xs,fn,'<span>'+e(title)+'</span><b>'+e(value)+'</b>','class="b140-row"')
 const delta=(v,z)=>z>0?((v/z-1)*100).toLocaleString('de-DE',{maximumFractionDigits:1,signDisplay:'always'})+' % zum Vergleich':'Vergleich '+(z??'–')
 const stat=(title,n,sub,xs,fn=job)=>list(title,xs,fn,'<span>'+e(title)+'</span><b>'+e(n)+'</b>'+note(sub),'class="b140-stat"')
 const cards=[]
 const card=(title,body,desc='')=>cards.push({title,body,desc})
 const progress=(v,max)=>'<progress max="'+Math.max(1,Number(max)||1)+'" value="'+Math.max(0,Number(v)||0)+'"></progress>'
 const bars=(pairs,fn=job,max=Math.max(1,...pairs.map(x=>x[1].length)))=>pairs.map(([label,xs])=>list(label,xs,fn,'<span>'+e(label)+'</span>'+progress(xs.length,max)+'<b>'+xs.length+'</b>','class="b140-bar"')).join('')||note('Keine passenden Einträge.')
 const settings='<details class="b140-goals"><summary>Ziele & Schwellenwerte</summary><div class="b140-tools">'+field('target','Testbelege brutto (€)')+field('orders','Aufträge')+field('budget','Werbebudget (€)')+field('idle','Inaktiv ab Tagen')+'</div>'+note('Je Auswahl · nur für diese Sitzung. Das Budget ist mit 500 € vorbelegt.')+'</details>'
 const heading=bar+'<div class="b140-note">'+note(gwCaseDate(a)+' – '+gwCaseDate(b)+' · Vergleich '+gwCaseDate(c)+' – '+gwCaseDate(d)+' · Bestände beziehen sich auf heute.')+note('Testumgebung · Belege und Zahlungen simuliert. Akten können Testfälle enthalten. Keine produktive Buchhaltung.')+(!billsOK?'<b>Rechnungsdaten nicht verfügbar</b>':!ledger?'<b>Nur Altbelege verfügbar · aktuelle Finanzdaten fehlen</b>':'')+'</div>'+settings
 let stats=''
 if(tab===0){
  stats='<div class="g90-stats b140-kpis">'+stat('Eingänge',now.length,delta(now.length,prev.length),now)+stat('Mit Auftrag',orders.length,delta(orders.length,prev.filter(j=>j.ord).length),orders)+stat('Auftragsquote',pct(orders.length,now.length),'Eingänge mit Nummer',orders)+stat('Testbelege brutto',money(revenue(issued)),prior.length?delta(revenue(issued),revenue(prior)):'Vergleich '+money(revenue(prior)),issued,bill)+stat('Offene Testforderungen',billsOK?money(sum(debt,t=>t.balance)):'–','Heute · nur versendet',debt,bill)+stat('Überfällige Aufgaben',db.tasks?tasks.length:'–','Heute · alle Akten',tasks,task)+'</div>'
 }
 const expense=x=>'<div>'+e(x.data.title||x.data.category||'Ausgabe')+note(x.data.date+' · '+money(+x.data.cents))+'</div>'+app('Ausgaben','erp_expenses')
 const goal=(title,n,target,fmt)=>'<div class="b140-goal"><div>'+e(title)+'<b>'+fmt(n)+' / '+(target>0?fmt(target):'Ziel offen')+'</b></div>'+(target>0&&n!=null?progress(n,target)+note(pct(n,target)):'')+'</div>'
 const groups=b140Group(active,j=>opsStages[j.stage]||j.stage)
 if(tab===0||tab===1){
  const n=b140Diff(b,a)+1,slots=Math.min(6,n),parts=Array.from({length:slots},(_,i)=>{
   const from=w110Day(a,Math.floor(i*n/slots)),to=w110Day(a,Math.floor((i+1)*n/slots)-1),within=t=>t>=from&&t<=to
   const docs=issued.filter(t=>within(t.date))
   return {from,to,docs,x:revenue(docs),y:expenses(within),out:costs.filter(x=>within(x.data.date))}
  })
  const high=Math.max(1,...parts.flatMap(x=>[x.x||0,x.y||0]))
  card('Testbelege und Ausgaben','<div class="b140-key">● Brutto nach Korrekturen <span>Erfasste Ausgaben</span></div>'+parts.map(x=>'<div class="b140-pair"><small>'+gwCaseDate(x.from).slice(0,5)+' – '+gwCaseDate(x.to).slice(0,5)+'</small><div>'+list('Belege',x.docs,bill,progress(x.x,high)+money(x.x))+list('Ausgaben',x.out,expense,progress(x.y,high)+money(x.y))+'</div></div>').join(''),'Nach Belegdatum · keine Gewinnermittlung')
 }
 if(tab===0||tab===2){
  const qualified=now.filter(j=>+j.firms>0||offers.has(j.id)),proposals=qualified.filter(j=>offers.has(j.id)),won=proposals.filter(j=>j.ord),docs=won.filter(j=>invoiced.has(j.id))
  card('Vertriebstrichter',bars([['Eingänge',now],['Betrieb erfasst',qualified],['Angebot erhalten',proposals],['Auftragsnummer',won],['Testbeleg',docs],['Testzahlung vollständig',docs.filter(j=>paid.has(j.id))]],job,now.length),'Gleiche Eingänge · nur durchgehend belegte Stufen. Direktaufträge können Stufen überspringen.')
 }
 if(tab===0||tab===3||tab===7){
  card('Handlungsbedarf',row('Aufgaben überfällig',tasks,task,db.tasks?tasks.length:'–')+row('Ohne Gesamtzuweisung',unowned)+row('Inaktiv seit ≥ '+Math.max(1,+f.idle||7)+' Tagen',idle)+row('Abschluss ohne freigegebenen Testbeleg',unbilled,job,billsOK?unbilled.length:'–')+row('Rechnungen zur Prüfung',review,bill,ledger?review.length:'–')+row('Freigegeben, Versand offen',ready,bill,ledger?ready.length:'–')+row('Testforderungen überfällig',late,bill,billsOK?money(sum(late,t=>t.balance)):'–'),'Aktueller Bestand · Akten können mehrfach auffallen')
  if(tab!==7)card('Aktive Vorgänge',bars(groups)+'<div class="b140-links">'+app('Kanban','erp_pipeline')+'<button type="button" data-w110="dates">Termine öffnen</button></div>','Heute · '+active.length+' offene Akten')
 }
 if(tab===0){
  const events=w110.user===profile&&w110.data?.owner?w110.data.rows.filter(x=>x.k==='dates'&&x.day===day&&w110Open(x)).sort((x,y)=>(x.time||'').localeCompare(y.time||'')):null
  card('Termine heute',(events?.length?events.slice(0,5).map(x=>'<button type="button" class="b140-row" data-w110="dates"><span>'+e(x.title)+'</span><b>'+e(x.time||'Ganztägig')+'</b></button>').join(''):note(events?'Keine offenen Termine heute.':'Terminstand im Kalender abrufen.'))+'<button type="button" data-w110="dates">Kalender öffnen</button>','Kalender bei Seitenaufruf · ohne Aktenfilter')
 }
 if(tab===0||tab===2)card('Soll und Ist',goal('Testbelege',revenue(issued),Math.round(f.target*100),money)+goal('Aufträge',orders.length,+f.orders,String),'Zielwerte oben bearbeiten')
 if(tab===1){
  const lab=s.lab
  if(Array.isArray(lab?.balances)&&Array.isArray(lab?.rows)){
   const saldo=k=>Number(lab.balances.find(x=>x.account===k)?.balance||0)
   const inc=-saldo('income'),exp=saldo('expense')
   const booking=x=>'<div>'+e(x.reference)+' · '+money(+x.cents)+note([x.booked_on,mgAccounts[x.debit],mgAccounts[x.credit]].join(' · '))+'</div>'+app('Testjournal','erp_lab_journal')
   const ledgerRow=(title,keys,value)=>row(title,lab.rows.filter(x=>keys.includes(x.debit)||keys.includes(x.credit)),booking,money(value))
   card('Ergebnis · Testjournal',ledgerRow('Erträge',['income'],inc)+ledgerRow('Aufwendungen',['expense'],exp)+ledgerRow('Ergebnis',['income','expense'],inc-exp)+note('Ergebnisquote '+pct(inc-exp,inc))+app('Journal öffnen','erp_lab_journal'),'Gesamtsalden · separates Testjournal ohne Filter. Klick zeigt gelieferte Einzelbuchungen.')
   const flow=lab.rows.filter(x=>inside(x.booked_on)&&(x.debit==='cash_test'||x.credit==='cash_test'))
   const cashIn=flow.filter(x=>x.debit==='cash_test'),cashOut=flow.filter(x=>x.credit==='cash_test')
   const value=xs=>sum(xs,x=>x.cents)
   card('Liquidität · Testjournal',ledgerRow('Zahlungsmittel gesamt',['cash_test'],saldo('cash_test'))+row('Zuflüsse',cashIn,booking,money(value(cashIn)))+row('Abflüsse',cashOut,booking,money(value(cashOut)))+row('Cashflow',flow,booking,money(value(cashIn)-value(cashOut)))+ledgerRow('Verbindlichkeiten gesamt',['payable'],-saldo('payable')),'Bewegungen im Zeitraum aus geladenen Journalzeilen · keine Aktenfilter, keine Bankanbindung')
  }else card('Ergebnis und Liquidität',note('Testjournal nicht verfügbar. Freigabe und Sitzung prüfen.')+app('Testjournal öffnen','erp_lab_journal'))
  const bands=[['Nicht fällig',x=>x<=0],['1–7 Tage',x=>x>0&&x<=7],['8–14 Tage',x=>x>7&&x<=14],['15–30 Tage',x=>x>14&&x<=30],['Über 30 Tage',x=>x>30],['Ohne Fälligkeit',Number.isNaN]]
  const total=sum(debt,t=>t.balance)
  card('Forderungen nach Fälligkeit',billsOK?bands.map(([label,fn])=>{
   const xs=debt.filter(t=>fn(t.due?b140Diff(day,t.due):NaN)),v=sum(xs,t=>t.balance)
   return list(label,xs,bill,'<span>'+label+'</span>'+progress(v,total)+'<b>'+money(v)+'</b>','class="b140-bar"')
  }).join(''):note('Keine Belegdaten'),'Versendete Testbelege · heute')
  const cash=advanced?null:ledger?.cash,flow=cash?.filter(t=>inside(t.date)),out=costs.filter(t=>inside(t.data.date))
  const incoming=flow?sum(flow,t=>t.cents):null
  card('Zahlungen und Kosten',(flow?row('Testzahlungen abzüglich Erstattungen',flow,x=>'<div>'+gwCaseDate(x.date)+' · '+money(+x.cents)+'</div>'+app('Journal','approval_review'),money(incoming)):note(advanced?'Zahlungsjournal ohne Aktenbezug · nur ohne Detailfilter verfügbar.':'Zahlungsjournal fehlt.'))+row('Erfasste Ausgaben',out,expense,money(expenses(inside)))+
   row('Stornierte Testbelege',bills.filter(t=>t.state==='cancelled'&&inside(t.date)),bill,ledger?bills.filter(t=>t.state==='cancelled'&&inside(t.date)).length:'–')+
   row('Erstattungen offen · heute',bills.filter(t=>t.paid>t.value),bill,ledger?money(sum(bills,t=>Math.max(0,t.paid-t.value))):'–')+app('Rechnungen & Freigaben','approval_review'),'Für Liquidität, Gewinn und echten Cashflow fehlen bestätigte Bank- und Buchhaltungsdaten.')
  card('Geplante Testeingänge',[30,60,90].map(days=>{
   const xs=debt.filter(t=>t.due>=day&&t.due<=w110Day(day,days)&&!t.dispute)
   return row('Bis '+gwCaseDate(w110Day(day,days)),xs,bill,billsOK?money(sum(xs,t=>t.balance)):'–')
  }).join(''),'Kumuliert ab heute · nach Fälligkeit, ohne strittige Posten')
 }
 if(tab===2||tab===7||tab===0){
  const first=new Map()
  for(const t of valid)if(t.date&&t.date<=day&&t.value>0&&(!first.has(t.job)||first.get(t.job).date>t.date))first.set(t.job,t)
  const history=all.filter(j=>j.start&&j.start<=day).map(j=>({...j,age:b140Diff(day,j.start),first:first.has(j.id)?b140Diff(first.get(j.id).date,j.start):null,value:first.get(j.id)?.value}))
  const pending=history.filter(j=>j.stage!=='done'&&j.first===null)
  const scenarios=[]
  const forecast=[30,60,90].map(h=>{
   const results=billsOK&&history.length>=10?b140Forecast(history,pending,h):[],usable=results.filter(x=>x.amount!=null)
   if(tab===2&&usable.length){
    const focus=usable.slice().sort((x,y)=>y.amount-x.amount).slice(0,5)
    scenarios.push(row(h+' Tage · aussichtsreiche Akten prüfen',focus.map(x=>x.j),j=>job(j)+note('Gewichteter Belegwert '+money(focus.find(x=>x.j===j).amount)+' · Nächster Schritt: '+(j.next_action||'Rückmeldung einholen'))))
    const base=sum(usable,x=>x.amount)
    scenarios.push('<div class="b140-goal"><b>'+h+' Tage</b>'+note('Vorsichtig '+money(Math.round(base*.8))+' · Basis '+money(base)+' · Optimistisch '+money(Math.round(base*1.2)))+'</div>')
   }
   return row(h+' Tage · '+usable.length+'/'+pending.length+' modellierbar',results,x=>'<div>'+note(x.n+' Vergleichsfälle · '+(x.rate==null?'Datenbasis zu klein':pct(x.rate,1)+' · '+money(x.amount)))+'</div>'+job(x.j),usable.length?money(sum(usable,x=>x.amount)):'–')
  })
  card('Prognose · erste Testbelege',forecast.join('')+note('Lokales k-Nächste-Nachbarn-Modell nach Art, Region und Gewerk. Je Akte 10–40 ältere Vergleichsfälle, mindestens 3 mit Beleg. Fenster ab heute, nicht addieren.'),'Experimentell · heutiger Bestand · Brutto, kein Zahlungseingang')
 if(tab===2)card('Szenarien',scenarios.join('')||note('Zu wenige ältere Vergleichsfälle für eine belastbare Basis.'),'Rechenbeispiel · ±20 % Belegwert bei gleicher Wahrscheinlichkeit. Kein statistisches Konfidenzintervall.')
 }
 if(tab===2||tab===6){
  const regions=b140Group(now,j=>j.region)
  const zones=['2','1','4','3','0','5','6','9','7','8']
  const buckets=zones.map(k=>[k,now.filter(j=>new RegExp("(^|\\D)"+k+"\\d{4}(?!\\d)").test(j.region||''))])
  const peak=Math.max(1,...buckets.map(x=>x[1].length))
  card('Regionale Nachfrage','<div class="b140-map">'+buckets.map(([k,xs])=>list('PLZ '+k+'…',xs,job,'PLZ '+k+'…<b>'+xs.length+'</b>','class="zone z'+k+' q'+Math.ceil(xs.length*4/peak)+'"')).join('')+'</div>'+note('Schematische PLZ-Zonen · nur fünfstellige Angaben im Regionsfeld. Alle Regionen unten.')+bars(regions),'Eingänge im Zeitraum')
  card('Nachfrage nach Gewerk',bars(b140Group(now,j=>j.sector?t(j.sector):null)) +row('Noch kein Betrieb erfasst',now.filter(j=>!+j.firms&&!offers.has(j.id)&&j.stage!=='done')))
 }
 if(tab===3){
  card('Übergaben prüfen',row('Angebot fehlt trotz Kontaktphase',active.filter(j=>['contact','offer_review'].includes(j.stage)&&!offers.has(j.id)))+row('Wiedervorlage überfällig',active.filter(j=>j.followup_on&&j.followup_on<day))+row('Kein nächster Schritt',active.filter(j=>!j.next_action))+row('SOS offen',active.filter(j=>j.kind==='sos')),'Heutiger Bestand')
  card('Inaktivität nach Phase',groups.map(([name,xs])=>{
   const dated=xs.filter(j=>j.last)
   return row(name,dated.sort((a,b)=>a.last.localeCompare(b.last)),j=>'<b>'+b140Diff(day,j.last)+' T.</b>'+job(j),dated.length?Math.round(sum(dated,j=>b140Diff(day,j.last))/dated.length)+' Tage':'–')
  }).join('')||note('Keine offenen Akten.'),'Mittel seit letzter Aktivität · keine gemessene Phasendauer')
 }
 if(tab===4){
  const people=members.filter(m=>!f.person||m.uid===f.person)
  card('Kapazität heute',people.map(m=>{
   const cap=records.find(x=>x.kind==='capacity'&&x.data.person===m.uid)?.data.slots
   const away=records.some(x=>x.kind==='absence'&&x.data.person===m.uid&&!['Erledigt','Abgenommen'].includes(x.data.state)&&x.data.date<=day&&x.data.due>=day)
   const status=!m.active?'Gesperrt':!m.released?'Freigabe fehlt':away?'Abwesend':cap==null?'Kapazität fehlt':Math.max(0,cap-m.assigned)+' frei'
   return '<div class="b140-goal"><div>'+e(m.name)+'<b>'+e(m.assigned)+' / '+e(cap??'–')+' · '+status+'</b></div>'+(cap!=null?progress(m.assigned,cap):'')+'</div>'
  }).join('')+app('Team öffnen','r26_team'),'Phasenzuweisungen gesamt · unabhängig von Region und Zeitraum')
  card('Zugeordnete Eingänge',people.map(m=>{
   const ids=new Set((db.assigned||[]).filter(x=>x.person===m.uid).map(x=>x.job)),xs=now.filter(j=>ids.has(j.id))
   return row(m.name,xs,job,xs.length+' · '+pct(xs.filter(j=>j.ord).length,xs.length)+' mit Auftrag')
  }).join('')||note('Keine Zuordnung verfügbar.'),'Mehrere Mitarbeitende je Akte möglich')
 }
 if(tab===5){
  const m=db.marketing
  if(!m?.ads||!m.costs)card('Marketing',note('Noch keine Kampagnendaten verfügbar.')+app('Marketing öffnen','erp_marketing'))
  else{
   const spend=m.costs.filter(x=>inside(x.date))
   const cost=sum(spend,x=>Math.round(x.amount*100))
   const fixed=new Map((db.ads||[]).map(x=>[x.job,x.ad])),link=new Map(fixed)
   for(const l of m.leads||[])if(l.job&&!fixed.has(l.job))link.set(l.job,link.has(l.job)&&link.get(l.job)!==l.ad?null:l.ad)
   const channels=b140Group(m.ads,x=>(m.channels||[]).find(c=>c.id===x.channel)?.name||x.channel)
   const linked=now.filter(j=>link.get(j.id))
   card('Kampagnenbudget',goal('Gesamtausgaben',cost,Math.round(f.budget*100),money)+row('Eingänge mit Zuordnung',linked)+row('Ohne eindeutige Anzeige',now.filter(j=>!link.get(j.id)))+app('Marketing öffnen','erp_marketing'),'Kosten im Zeitraum über alle Regionen, Gewerke und Mitarbeitenden')
   card('Kanäle',channels.map(([name,ads])=>{
    const ids=new Set(ads.map(x=>x.id)),xs=linked.filter(j=>ids.has(link.get(j.id))),jobs=new Set(xs.map(j=>j.id))
    const v=sum(spend.filter(x=>ids.has(x.ad)),x=>Math.round(x.amount*100)),r=revenue(valid.filter(t=>jobs.has(t.job)))
    const cash161=ledger?.rows?.filter(t=>!t.peer&&jobs.has(t.job)&&t.state==='sent'&&!t.dispute)
   const received=cash161?sum(cash161,t=>Math.min(+t.paid,+t.gross-Number(t.credit||0))):null
   return note('Testzahlungen brutto nach Korrekturen '+money(received)+(advanced||received==null?'':' · abzgl. Anzeigenkosten '+money(received-v)))+row(name,xs,job,xs.length+' · '+xs.filter(j=>j.ord).length+' Aufträge')+note('Kosten '+money(v)+' · Testbelege '+money(r)+(advanced?'':' · je Eingang '+money(xs.length?v/xs.length:null)+' · Test-ROAS '+(v&&r!=null?(r/v).toFixed(2)+'×':'–')))
   }).join('')||note('Keine Anzeigen.'),'Testbelege der gewählten Eingänge bis heute. Kosten nur kanalweit, daher Kennzahlen je Euro nur ohne Detailfilter.')
  }
 }
 if(tab===6){
  const partners=(db.partners||[]).map(x=>({...x,r:records.find(y=>y.kind==='partner'&&y.data.partner===x.id)?.data}))
  const show=p=>'<div>'+e(p.name)+note([p.r?.region,p.r?.trades,p.expired+' abgelaufene Nachweise'].filter(Boolean).join(' · '))+'</div>'+app('Verzeichnis','erp_directory')
  const pool=partners.filter(p=>(!f.region||p.r?.region===f.region)&&(!f.sector||p.r?.trades?.split(',').map(x=>x.trim()).includes(f.sector)))
  card('Netzwerk heute',db.partners?row('Erfasste Betriebe',pool,show)+row('Verifiziert laut Profil',pool.filter(p=>p.r?.verified==='Ja'),show)+row('Bereits eingesetzt',pool.filter(p=>p.uses>0),show)+row('Nachweise abgelaufen',pool.filter(p=>p.expired>0),show)+row('Als gesperrt markiert',pool.filter(p=>p.r?.blocked==='Ja'),show):note('Betriebsdaten fehlen.'),'Profildaten · ohne Mitarbeiterfilter')
  card('Angebotsabdeckung',row('Eingänge mit Angebot',now.filter(j=>offers.has(j.id)))+row('Noch ohne Angebot',now.filter(j=>!offers.has(j.id)))+note('Anteil mit Angebot '+pct(now.filter(j=>offers.has(j.id)).length,now.length)),'Erhaltene Angebote je Eingang, unabhängig vom Angebotsdatum')
 }
 if(tab===7){
  const flags=[['SOS zuerst prüfen',active.filter(j=>j.kind==='sos'),job],['Zahlung und Frist prüfen',late,bill],['Zuständigkeit vergeben',unowned,job],['Nächsten Kontakt planen',idle,job],['Abrechnung klären',unbilled,job],['Versand simulieren',ready,bill]]
  card('Tagesbericht',note(now.length+' Eingänge · '+prev.length+' im Vergleich. '+orders.length+' mit Auftragsnummer. '+active.length+' aktuell in Bearbeitung.')+flags.filter(x=>x[1].length).map(x=>row(...x)).join('')+note('Regelbasierte Hinweise · keine automatischen Änderungen oder Nachrichten.'))
  card('Datenqualität',row('Region fehlt',now.filter(j=>!j.region))+row('Gewerk fehlt',now.filter(j=>!j.sector))+row('Eingangsdatum fehlt · Bestand',all.filter(j=>!j.start))+row('Fälligkeit fehlt',debt.filter(t=>!t.due),bill,billsOK?debt.filter(t=>!t.due).length:'–')+note('Analyse im Browser. Keine Datenübertragung an einen KI-Anbieter.'))
 }
 const layout=s.layout[tab]??=cards.map((_,i)=>i)
 const customize='<details class="b140-config"><summary>Ansicht anpassen</summary>'+layout.map((id,i)=>{
  const key=tab+'-'+id
  return '<div><label><input type="checkbox" data-show140="'+key+'" '+(!s.hidden.has(key)?'checked':'')+'>'+e(cards[id].title)+'</label>'+action('wide:'+key,s.wide.has(key)?'Halb':'Breit')+action('up:'+i,'↑','aria-label="Nach oben" '+(!i?'disabled':''))+action('down:'+i,'↓','aria-label="Nach unten" '+(i===layout.length-1?'disabled':''))+'</div>'
 }).join('')+note('Pro Ansicht für die laufende Sitzung.')+'</details>'
 const grid=layout.filter(id=>!s.hidden.has(tab+'-'+id)).map(id=>{
  const x=cards[id]
  return '<article class="'+(s.wide.has(tab+'-'+id)?'wide140':'')+'"><h2>'+e(x.title)+'</h2>'+note(x.desc)+x.body+'</article>'
 }).join('')
 const priority=tab===0?'<details class="gw161" open><summary>Frühwarnung · nächste Aktionen</summary>'+row('SOS zuerst disponieren',active.filter(x=>x.kind==='sos'))+row('Überfällige Zahlung prüfen',late,bill)+row('Überfällige Aufgaben',tasks,task)+row('Bearbeitung zuweisen',unowned)+row('Kontakt wieder aufnehmen',idle)+note('Aktueller Bestand im gewählten Bereich. Ein Vorgang kann mehrere Hinweise haben.')+'</details>':''
 return heading+priority+stats+customize+'<div class="b140-grid">'+(grid||note('Alle Diagramme ausgeblendet. Unter „Ansicht anpassen“ wieder einblenden.'))+'</div>'
}
function b140Draw(root,keep=''){
 const ids=['.b140-config','.b140-goals'].filter(k=>root.querySelector(k)?.open)
 root.innerHTML=b140Render()
 for(const k of ids){const d=root.querySelector(k);if(d)d.open=true}
 if(keep)root.querySelector(keep)?.focus({preventScroll:true})
}
function b140Allowed(){return b140&&b140.user===profile&&profile?.owner&&!profile.staff_role&&gwWorkspace()}
function b140Detail(root,id,start=0){
 const item=b140.details[id]
 if(!item)return
 root.querySelector('.b140-list')?.remove()
 const box=document.createElement('section')
 box.className='b140-list'
 const count=item.rows.length
 box.innerHTML='<header><b>'+esc(item.title)+' · '+count+'</b><button type="button" data-b140="back">Zurück</button></header>'+
 (item.rows.slice(start,start+20).map(x=>'<div>'+item.render(x)+'</div>').join('')||'<p>Keine passenden Einträge.</p>')+
 (start?'<button type="button" data-b140="detail:'+id+':'+(start-20)+'">Vorige</button>':'')+
 (start+20<count?'<button type="button" data-b140="detail:'+id+':'+(start+20)+'">Weitere</button>':'')
 root.querySelector('.b140-note').after(box)
 box.querySelector('button').focus()
 box.scrollIntoView({block:'start'})
}
document.addEventListener('change',ev=>{
 const el=ev.target,root=el.closest('#board140')
 if(!root||!b140Allowed())return
 if(el.dataset.show140){
  b140.hidden[el.checked?'delete':'add'](el.dataset.show140)
  b140Draw(root,'[data-show140="'+el.dataset.show140+'"]')
 }else if(el.dataset.f140){
  const k=el.dataset.f140
  if(el.type==='number'&&!el.checkValidity()){el.reportValidity();return}
  b140.f[k]=el.value
  b140Draw(root,'[data-f140="'+k+'"]')
 }
})
document.addEventListener('click',ev=>{
 const btn=ev.target.closest('#board140 [data-b140]')
 if(!btn||!b140Allowed())return
 const root=btn.closest('#board140'),s=b140,[k,v,offset]=btn.dataset.b140.split(':')
 if(k==='detail'){if(!offset)s.origin=btn;return b140Detail(root,+v,+offset||0)}
 if(k==='back'){root.querySelector('.b140-list')?.remove();s.origin?.focus();return}
 if(k==='tab')s.tab=+v
 if(k==='clear')Object.assign(s.f,{unit:'Monat',region:'',sector:'',person:'',compare:'Vorperiode'})
 if(k==='wide')s.wide[s.wide.has(v)?'delete':'add'](v)
 if(k==='up'||k==='down'){
  const l=s.layout[s.tab],i=+v,j=i+(k==='up'?-1:1)
  if(j>=0&&j<l.length)[l[i],l[j]]=[l[j],l[i]]
 }
 b140Draw(root,'[data-b140="'+btn.dataset.b140+'"]')
})
