// R431–480. Pure calculations. Money in cents except the existing campaign snapshot.
const logic480=(()=>{
 const check=(v,m)=>{if(!v)throw Object.assign(Error(m),{hub480:true})}
 const clean=s=>String(s??'').trim().replace(/\s+/g,' ').toLowerCase()
 const cents=x=>Math.round(Number(x||0)*100)
 const shift=(d,n)=>new Date(Date.parse(d)+86400000*n).toISOString().slice(0,10)
 const date=d=>/^\d{4}-\d\d-\d\d$/.test(d)&&Number.isFinite(Date.parse(d))&&shift(d,0)===d
 function period(day,mode){
  check(date(day),'Bitte gültigen Stichtag wählen.')
  let from=day.slice(0,7)+'-01',to=day
  if(mode==='week'||mode==='prevweek'){
   from=shift(day,-(new Date(day).getUTCDay()+6)%7)
   if(mode==='prevweek'){to=shift(from,-1);from=shift(from,-7)}
  }else if(mode==='prevmonth'){to=shift(from,-1);from=to.slice(0,7)+'-01'}
  return {from,to}
 }
 function csv(text){
  check(text.length<=500000,'CSV auf 500 KB begrenzen.')
  text=text.replace(/^\uFEFF/,'').trim()
  const header=text.split(/[\r\n]/).find(s=>/ad id|anzeigen.id|anzeigenkennung/i.test(s))||''
  check(header,'Kopfzeile mit Anzeigen-ID fehlt.')
  const sep=header.includes(';')?';':header.includes('\t')?'\t':','
  const rows=[];let row=[],value='',inside=false
  for(let i=text.indexOf(header);i<=text.length;i++){
   const c=text[i]??'\n'
   if(c==='"'){
    if(inside&&text[i+1]==='"'){value+='"';i++}
    else inside=!inside
   }else if(!inside&&(c===sep||c==='\n'||c==='\r')){
    row.push(value.trim());value=''
    if(c!==sep){if(row.some(Boolean))rows.push(row);row=[]}
   }else value+=c
  }
  check(!inside&&rows.length>1&&rows.length<=1001,'CSV-Zitate und Anzahl prüfen (1–1.000 Datenzeilen).')
  return rows
 }
 function costs(text,state,provider){
  check(['Google','Meta'].includes(provider),'Quelle fehlt.')
  const [header,...rows]=csv(text)
  const index=(re,required=true)=>{
   const hits=header.map((v,i)=>re.test(clean(v))?i:-1).filter(i=>i>=0)
   check(hits.length<=1&&(!required||hits.length===1),'Spalten prüfen. Benötigt werden Tag, Anzeigen-ID und Kosten in EUR.')
   return hits[0]
  }
  const id=index(/^(ad id|anzeigen.id|anzeigenkennung)$/),day=index(/^(day|date|tag|datum|reporting starts|berichtsanfang|berichtszeitraum beginnt)$/)
  const cost=index(/^(kosten|cost|amount spent|ausgegebener betrag|ausgaben)( \(eur\)| in eur)?$/)
  const currency=index(/^(währung|currency|currency code|währungscode)$/,false)
  const end=index(/^(reporting ends|berichtsende|berichtszeitraum endet)$/,false)
  const all=state.costs.slice(),added=[];let skipped=0
  for(const [i,row] of rows.entries()){
   const err='Zeile '+(i+2)+' · '
   check(row.length===header.length&&(currency===undefined||row[currency].toUpperCase()==='EUR'),err+'Spalten oder Währung prüfen. Nur EUR.')
   check(end===undefined||row[end]===row[day],err+'Tageswerte exportieren.')
   const d=row[day].replace(/^(\d\d)\.(\d\d)\.(\d{4})$/,'$3-$2-$1')
   const code=row[id],matches=state.ads.filter(a=>code&&(a.external===code||a.id===code))
   check(matches.length===1&&code.length<=70,err+'Externe Anzeigen-ID fehlt oder ist mehrdeutig.')
   const ad=matches[0].id,channel=state.channels.find(c=>c.id===matches[0].channel)
   check((provider==='Google'?/google ads/i:/facebook|instagram|meta/i).test(channel?.name),err+'Kanal und Anbieter stimmen nicht überein.')
   const raw=row[cost].replace(/\s*(€|EUR)$/i,'')
   check(date(d)&&/^\d{1,7}([.,]\d{1,2})?$/.test(raw),err+'Datum oder Betrag ungültig. Keine Tausendertrennzeichen.')
   const amount=Number(raw.replace(',','.')),bill=provider+'-'+code+'-'+d
   const prev=all.find(c=>c.ad===ad&&c.date===d&&clean(c.bill).startsWith(clean(provider)+'-'))
   if(prev){check(cents(prev.amount)===cents(amount),err+'Abweichender Tageswert. Zuerst bisherige Ausgabe prüfen.');skipped++;continue}
   const x={name:provider+' · '+d,date:d,ad,amount,bill}
   all.push(x);added.push(x)
  }
  return {added,skipped}
 }
 function paid(b){
  if(b.state!=='sent'||b.dispute||b.delivery280==='sent')return 0
  return Math.max(0,Math.min(+b.paid||0,b.gross-(+b.credit||0)))
 }
 function report(state,cases,bills,range,today){
  const windowed=d=>d>=range.from&&d<=range.to
  const byJob=new Map(cases.map(c=>[c.id,c])),seen=new Set(),alerts=[],leads=[]
  const add=lead=>{
   const job=byJob.get(lead.job)
   if(lead.job&&seen.has(lead.job))return
   if(lead.job)seen.add(lead.job)
   const ad=job?.ad||lead.ad
   if(job?.ad&&lead.ad&&job.ad!==lead.ad)alerts.push('Quellenkonflikt · '+(job.ord||job.inquiry)+' · Anzeigenlink hat Vorrang')
   const day=job?.created?new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Berlin'}).format(new Date(job.created)):lead.date
   if(!windowed(day))return
   const paidCents=lead.job?bills.filter(x=>x.job===lead.job).reduce((s,b)=>s+paid(b),0):0
   const won=!!(paidCents||lead.status==='Gewonnen'||(job?.ord&&lead.status!=='Verloren'))
   leads.push({...lead,ad,day,won,paid:paidCents,qualified:won||lead.status==='Qualifiziert',code:job?.ord||job?.inquiry||lead.name})
  }
  state.leads.forEach(add)
  cases.forEach(c=>add({job:c.id,ad:c.ad,status:'Neu'}))
  const rows=state.ads.map(a=>{
   const entries=leads.filter(l=>l.ad===a.id),q=entries.filter(l=>l.qualified).length,w=entries.filter(l=>l.won).length
   const expense=state.costs.filter(c=>c.ad===a.id&&windowed(c.date))
   const cost=expense.reduce((s,c)=>s+cents(c.amount),0),income=entries.reduce((s,l)=>s+l.paid,0)
   const variable=entries.reduce((s,l)=>s+cents(l.variable),0)
   if(a.status==='Online'&&a.end&&a.end<=shift(today,7))alerts.push(a.name+' · '+(a.end<today?'abgelaufen':'endet am '+a.end))
   if(cost>0&&!q&&expense.some(c=>+c.amount>0&&c.date<=shift(range.to,-14)))alerts.push(a.name+' · seit mindestens 14 Tagen Kosten ohne qualifizierte Anfrage')
   return {...a,channelName:state.channels.find(c=>c.id===a.channel)?.name||'Ohne Kanal',cost,income,variable,balance:income-cost-variable,n:entries.length,q,w,cac:w?Math.round(cost/w):null,cpl:entries.length?Math.round(cost/entries.length):null,roas:cost?income/cost:null}
  })
  const budget=cents(state.config[0].budget)
  const spent=state.costs.filter(c=>c.date>=today.slice(0,7)+'-01'&&c.date<=today).reduce((s,c)=>s+cents(c.amount),0)
  if(spent>0&&spent>=budget*.8)alerts.push(spent>=budget?'Monatsbudget ausgeschöpft':'Mindestens 80 % des Monatsbudgets verplant')
  const missing=leads.filter(l=>!rows.some(r=>r.id===l.ad))
  if(missing.length)alerts.push(missing.length+' Anfragen ohne bekannte Anzeige')
  return {rows,alerts,missing,leads,spent,budget}
 }
 function variants(rows){
  const pairs=[]
  for(const a of rows)for(const b of rows){
   if(a.id>=b.id||!a.plan||a.plan!==b.plan||a.channel!==b.channel||!a.variant||!b.variant||a.variant===b.variant)continue
   const ratio=x=>x.n?(100*x.q/x.n).toFixed(1)+' %':'–'
   pairs.push([a.channelName,a.name+' · '+a.variant,ratio(a),b.name+' · '+b.variant,ratio(b),Math.min(a.n,b.n)<20?'Kleine Stichprobe':'Nur deskriptiver Vergleich'])
  }
  return pairs
 }
 const units=['m²','m³','m','Stk','h','psch']
 const unit=u=>({'m2':'m²','m3':'m³','stk.':'Stk','stück':'Stk','st':'Stk','stk':'Stk','std':'h','pauschal':'psch'}[clean(u)]||clean(u))
 const lineKey=l=>clean(l.name)+'|'+unit(l.unit)
 function validate(lines){
  const seen=new Set(),errors=[]
  if(!lines.length||lines.length>100)errors.push('1 bis 100 Positionen erforderlich')
  lines.forEach((l,i)=>{
   const add=x=>errors.push('Position '+(i+1)+' · '+x)
   const key=clean(l.name)
   if(key.length<3||key.length>150)add('Leistung präzisieren')
   if(seen.has(key))add('doppelte Leistung')
   seen.add(key)
   if(!units.includes(l.unit))add('Einheit prüfen')
   if(!/^\d{1,6}(\.\d{1,3})?$/.test(String(l.qty))||Number(l.qty)<=0)add('Menge prüfen')
   if(l.price!=null&&l.price!==''&&!/^\d{1,7}([.,]\d{1,6})?$/.test(l.price))add('Preis prüfen')
  })
  return errors
 }
 function extract(text){
  const lines=[]
  for(const s of text.split(/\r?\n/)){
   const m=s.trim().match(/^(.*?)\s*(\d{1,6}(?:[.,]\d{1,3})?)\s*(m²|m2|m³|m3|m|Stk\.?|Stück|h|Std|psch)(?=\s|$)\s*(.*)$/i)
   if(!m)continue
   const price=m[4].match(/(?:^|\s)(\d+(?:[.,]\d{1,6})?)\s*(?:€|EUR)\s*$/i)
   const name=(m[1]+' '+m[4].slice(0,price?.index)).trim().replace(/^\d+(?:[.]\d+)*[.)]?\s+/,'')
   if(name)lines.push({name,qty:m[2].replace(',','.'),unit:unit(m[3]),price:price?.[1].replace(',','.')||''})
  }
  return lines
 }
 const xml=s=>String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;')
 function write(lines,title,phase='83'){
  check(['83','84'].includes(phase)&&!validate(lines).length,'LV und Phase prüfen.')
  check(phase==='83'||lines.every(x=>Number(x.price)>0),'X84 benötigt alle Einheitspreise.')
  return '<?xml version="1.0" encoding="UTF-8"?><GAEB xmlns="http://www.gaeb.de/GAEB_DA_XML/DA'+phase+'/3.3"><GAEBInfo><Version>3.3</Version></GAEBInfo><PrjInfo><NamePrj>'+xml(title)+'</NamePrj></PrjInfo><Award><DP>'+phase+'</DP><BoQ ID="LV1"><BoQBody><Itemlist>'+
   lines.map((l,i)=>'<Item ID="I'+(i+1)+'" RNoPart="'+(i+1)+'"><Qty>'+l.qty+'</Qty><QU>'+xml(l.unit)+'</QU>'+(phase==='84'?'<UP>'+String(l.price).replace(',','.')+'</UP>':'')+'<Description><OutlineText><OutlTxt><TextOutlTxt><span>'+xml(l.name)+'</span></TextOutlTxt></OutlTxt></OutlineText></Description></Item>').join('')+
   '</Itemlist></BoQBody></BoQ></Award></GAEB>'
 }
 function diff(original,lines){
  const changes=[]
  for(const l of original){
   const b=lines.find(x=>clean(x.name)===clean(l.name))
   if(!b)changes.push(l.name+' fehlt')
   else if(+l.qty!==+b.qty||l.unit!==b.unit)changes.push(l.name+' · Menge oder Einheit geändert')
  }
  for(const l of lines)if(!original.some(x=>clean(x.name)===clean(l.name)))changes.push(l.name+' neu')
  return changes
 }
 const median=a=>{const b=a.filter(x=>x>0).sort((a,b)=>a-b),i=Math.floor(b.length/2);return b.length?(b.length%2?b[i]:(b[i-1]+b[i])/2):null}
 const valid=(b,t,today)=>b.state==='Angebot'&&b.valid>=today&&b.total>0&&b.prices?.length===t.lines.length&&b.prices.every(x=>Number.isSafeInteger(x)&&x>0)
 function compare(lot,lots,today){
  return lot.lines.map((l,i)=>{
   const past=lots.filter(t=>!t.cancelled&&t.id!==lot.id&&clean(t.trade)===clean(lot.trade)&&clean(t.region)===clean(lot.region)).flatMap(t=>
    t.lines.flatMap((x,k)=>lineKey(x)===lineKey(l)?(t.bids||[]).filter(b=>b.state==='Angebot').map(b=>b.prices?.[k]).filter(x=>x>0):[]))
   const current=lot.bids.filter(b=>valid(b,lot,today)).map(b=>b.prices[i])
   const ref=past.length>=3?median(past):current.length>=3?median(current):null
   return {name:l.name,ref,count:past.length>=3?past.length:current.length,source:past.length>=3?'Region':'Los',prices:lot.bids.map(b=>{const amount=b.prices?.[i];return {amount,flag:!!(amount&&ref&&Math.abs(amount/ref-1)>.25)}})}
  })
 }
 function score(d,trade,region,today,metrics={}){
  const reasons=[]
  const match=String(d.trade||'').split(',').some(t=>clean(t)===clean(trade))
  if(!match)reasons.push('Gewerk')
  if(!d.verified||!d.valid||d.valid<today||d.blocked||d.hold)reasons.push('Nachweis oder Sperre')
  if(!d.account)reasons.push('Portalzugang')
  if(!(d.slots>0))reasons.push('Kapazität')
  const facts=[['Gewerk',25,match?1:0],['Preis',20,metrics.price],['Verlässlichkeit',15,metrics.reliability],
   ['Region',10,d.region&&region?Number(clean(d.region)===clean(region)):null],['Kapazität',10,d.slots>0?1:0],
   ['Bewertung',10,metrics.review],['Antwortzeit',5,metrics.speed],['Nachweis',5,d.verified&&d.valid>=today?1:0]]
  let points=0,coverage=0;const missing=[]
  for(const [label,w,v] of facts)if(Number.isFinite(v)&&v>=0&&v<=1){points+=w*v;coverage+=w}else missing.push(label)
  return {eligible:!reasons.length,points:Math.round(points),coverage,missing,reasons}
 }
 function classify(subject,body){
  const s=clean(subject+' '+body)
  return /storno|reklamation|beschwerde/.test(s)?'Reklamation':/rechnung|gutschrift/.test(s)?'Rechnung':/angebot|leistungsverzeichnis|preisspiegel/.test(s)?'Angebot':/termin|besichtigung/.test(s)?'Termin':/rückfrage|frage|\?/.test(s)?'Rückfrage':'Sonstiges'
 }
 function draft(m,mode,signature){
  const forward=mode==='forward'
  const first={Angebot:'Vielen Dank für Ihr Angebot. Wir prüfen die Positionen und melden uns bei Rückfragen.',Reklamation:'Wir haben Ihre Nachricht erhalten und prüfen den Vorgang.',Termin:'Vielen Dank für Ihren Terminvorschlag. Bitte nennen Sie uns auch eine Alternative.',Rechnung:'Vielen Dank für die Unterlagen. Wir prüfen diese intern.'}
  return {address:forward?'':m.address,subject:(forward?'WG: ':'AW: ')+m.subject,body:'Guten Tag,\n\n'+(forward?'bitte prüfen Sie die folgende Nachricht.':first[classify(m.subject,m.body)]||'vielen Dank für Ihre Nachricht. Wir melden uns nach der Prüfung.')+'\n\n'+signature+(forward?'\n\n'+m.body:'')}
 }
 function segment(m,filter,today){
  switch(filter){
   case 'offen':return m.kind==='in'&&['Geprüft','Eingang'].includes(m.state)
   case 'ausgang':return m.kind==='out'
   case 'anlagen':return !!(m.attachment||m.files?.length)
   case 'fehler':return m.state==='Testfehler'
   case 'termin':return m.due_on&&m.due_on<=today&&!m.done_at&&m.state!=='Erledigt'
   case 'bieter':return !!m.partner
   case 'kunde':return !m.partner&&m.kind==='in'
   default:return true
  }
 }
 return {check,date,shift,period,costs,paid,report,variants,unit,units,validate,extract,write,diff,median,valid,compare,score,classify,draft,segment}
})()
