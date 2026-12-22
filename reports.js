// Portable Excel workbook, uncompressed ZIP and explicit inline strings (no formulas).
function gwWorkbook(rows){
 const encoder=new TextEncoder(),files=[],parts=[],central=[]
 let pos=0
 const little=(n,len=4)=>Array.from({length:len},(_,i)=>(n>>>(8*i))&255),short=n=>little(n,2)
 const add=(path,body)=>{
 let data=encoder.encode(body),name=encoder.encode(path)
 let crc=0xffffffff
 for(const x of data){crc^=x;for(let i=0;i<8;i++)crc=(crc>>>1)^((crc&1)?0xedb88320:0)}
 const fields=[...short(20),...short(0),...short(0),...short(0),...short(33),...little(~crc),...little(data.length),...little(data.length),...short(name.length),...short(0)]
 const head=new Uint8Array([...little(0x04034b50),...fields,...name])
 central.push(new Uint8Array([...little(0x02014b50),...short(20),...fields,...short(0),...short(0),...short(0),...little(0),...little(pos),...name]))
 parts.push(head,data);pos+=head.length+data.length
 }
 const ns='http://schemas.openxmlformats.org/',sheet=ns+'spreadsheetml/2006/main',rel=ns+'officeDocument/2006/relationships'
 const link=(type,path)=>'<Relationships xmlns="'+ns+'package/2006/relationships"><Relationship Id="rId1" Type="'+rel+'/'+type+'" Target="'+path+'"/></Relationships>'
 add('[Content_Types].xml','<Types xmlns="'+ns+'package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>')
 add('_rels/.rels',link('officeDocument','xl/workbook.xml'))
 add('xl/workbook.xml','<workbook xmlns="'+sheet+'" xmlns:r="'+rel+'"><sheets><sheet name="Gewerkora" sheetId="1" r:id="rId1"/></sheets></workbook>')
 add('xl/_rels/workbook.xml.rels',link('worksheet','worksheets/sheet1.xml'))
 const xml=v=>String(v??'').replace(/[\x00-\x08\x0b\x0c\x0e-\x1f]/g,'').slice(0,32767).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;')
 add('xl/worksheets/sheet1.xml','<worksheet xmlns="'+sheet+'"><sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews><cols><col min="1" max="18" width="32" customWidth="1"/></cols><sheetData>'+rows.map((r,i)=>'<row r="'+(i+1)+'">'+r.map(v=>Number.isFinite(v)?'<c><v>'+v+'</v></c>':'<c t="inlineStr"><is><t xml:space="preserve">'+xml(v)+'</t></is></c>').join('')+'</row>').join('')+'</sheetData></worksheet>')
 const size=central.reduce((s,v)=>s+v.length,0)
 return new Blob([...parts,...central,new Uint8Array([...little(0x06054b50),...little(0),...short(central.length),...short(central.length),...little(size),...little(pos),...short(0)])],{type:'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet'})
}
function gwAdvice(d,query,day){
 const q=query.toLowerCase(),out=[]
 const add=(title,text,job)=>out.push({title,text,job})
 if(/frist|aufgab|dring|heute|problem/.test(q))for(const t of d.tasks.filter(x=>x.due&&x.due<=day))add('Fällige Aufgabe',t.title+' · '+t.due,t.job)
 if(/rechn|geld|zahl|provision|forder|mahn|problem/.test(q))for(const b of d.hub.bills.filter(x=>+x.gross>+x.paid&&x.due<day))add('Zahlung prüfen',b.num+' · '+((b.gross-b.paid)/100).toFixed(2)+' EUR offen seit '+b.due,b.job)
 if(/mitarbeiter|team|kapazit|auslast|vertret|problem/.test(q))for(const m of d.members){
 let cap=d.records.find(x=>x.kind==='capacity'&&x.data.person===m.uid&&x.data.state!=='Verworfen')
 if(m.assigned&&(!m.active||!m.released||cap&&m.assigned>+cap.data.slots))add('Zuweisung prüfen',m.name+' · '+m.assigned+' Phasenzuweisungen')
 }
 if(/angebot|betrieb|partner|problem/.test(q))for(const o of d.offers.filter(x=>x.valid_until&&x.valid_until<day))add('Angebot abgelaufen',o.name+' · '+o.reference+' · '+o.valid_until,o.job)
 if(/post|mail|antwort|problem/.test(q))for(const m of d.post.filter(x=>x.state==='Eingang'||/failed|bounced|Testfehler|unknown/.test(x.state)))add(m.state,m.subject,m.job)
 if(/datei|dokument|unterlag/.test(q))for(const f of d.docs.filter(x=>x.state==='open'))add('Ungeprüfte Datei',f.filename,f.job)
 if(/kunde|auftrag|sos|problem/.test(q))for(const j of d.hub.cases.filter(j=>j.stage!=='done'&&(!j.assignee||j.kind==='sos')))add(j.kind==='sos'?'SOS':'Zuständigkeit offen',j.title,j.id)
 return out
}
function gwCampaigns(d){
 const m=d.marketing
 if(!Array.isArray(m?.ads)||!Array.isArray(m?.costs)||!Array.isArray(m?.leads))return []
 const jobs=new Map(),fixed=new Set(),ambiguous=new Set()
 for(const x of d.ads||[]){jobs.set(x.job,x.ad);fixed.add(x.job)}
 for(const l of m.leads){
 if(!l.job||fixed.has(l.job))continue
 if(jobs.has(l.job)&&jobs.get(l.job)!==l.ad)ambiguous.add(l.job)
 else jobs.set(l.job,l.ad)
 }
 for(const j of ambiguous)jobs.delete(j)
 const result=m.ads.map(a=>({...a,cost:0,paid:0,count:0,wins:0}))
 const index=new Map(result.map(a=>[a.id,a]))
 for(const c of m.costs){const x=index.get(c.ad);if(x)x.cost+=Math.round(Number(c.amount)*100)}
 for(const ad of jobs.values()){const x=index.get(ad);if(x)x.count++}
 for(const b of d.hub.bills){const x=index.get(jobs.get(b.job));if(x)x.paid+=Number(b.paid||0)}
 for(const j of d.hub.cases){const x=index.get(jobs.get(j.id));if(x&&j.ord)x.wins++}
 for(const x of result){x.net=x.paid-x.cost;x.rate=x.count?x.wins/x.count:0}
 return result.sort((a,b)=>b.net-a.net)
}
function gwRisks(m,r){
 if(!r)return []
 let signals=[]
 if(r.scope==='Alle')signals.push('Unternehmensweite Sicht')
 if(!m.active&&m.assigned>0)signals.push('Zuweisungen trotz Sperre')
 if(m.released&&r.required&&!r.verified)signals.push('Nachweis fehlt oder abgelaufen')
 let direct=n=>r.rights?.[n-1]==='direct'
 if(r.mail==='true'&&(!direct(1)||!direct(3)))signals.push('Postzugriff unvollständig')
 if(r.finance==='true'&&![27,28,29,30].every(direct))signals.push('Teilfreigabe Testfinanzen')
 if(direct(27)&&direct(28)&&r.finance==='true')signals.push('Erstellung und Prüfung in einer Hand · Simulation')
 return signals
}
function gwStartChecks(records,sys){
 const confirmed=new Set(records.filter(r=>r.kind==='goal'&&r.data.state==='Abgenommen'&&r.data.proof?.trim().length>=10).map(r=>r.data.key))
 let issues=records.filter(r=>r.kind==='issue'&&r.data.priority==='Kritisch'&&!['Erledigt','Verworfen'].includes(r.data.state))
 let open=planGW.flatMap(g=>g.items).filter(i=>!confirmed.has(i.key))
 return [open.length+' Kriterien ohne Abnahme',issues.length+' offene kritische Fehler',!sys.accepted&&'Einladungsannahme offen',!sys.delivered&&'Testzustellung offen',!sys.imported&&'Posteingang offen',!sys.backups.length&&'Wiederherstellungsnachweis fehlt'].filter(Boolean)
}
function gwCashFile(text,bills,known=[]){
 const lines=text.replace(/^\uFEFF/,'').trim().split(/\r?\n/)
 if(lines.length<2||lines.length>1001||lines.shift().trim().toLowerCase()!=='datum;referenz;betrag')throw Error('Erwartet werden Datum;Referenz;Betrag und 1 bis 1.000 Buchungen.')
 const data=lines.map((l,i)=>{
 const parts=l.split(';').map(s=>s.trim())
 const [date,reference,amount]=parts
 if(parts.length!==3||!/^\d{4}-\d{2}-\d{2}$/.test(date)||!Number.isFinite(Date.parse(date))||new Date(date).toISOString().slice(0,10)!==date||!/^[a-zA-Z0-9._/-]{1,100}$/.test(reference)||!/^\d{1,9}([,.]\d{1,2})?$/.test(amount)||+amount.replace(',','.')<=0)throw Error('Formatfehler in Zeile '+(i+2)+'. Datum JJJJ-MM-TT, Rechnungsnummer, positiver Eurobetrag.')
 let [euros,cents='']=amount.split(/[,.]/)
 return {data:{date,reference,cents:Number(euros)*100+Number(cents.padEnd(2,'0'))}}
 })
 const matches=gwReconcile(data,bills),counts=new Map()
 for(let {data:r} of [...data,...known])counts.set(r.reference,(counts.get(r.reference)||0)+1)
 return data.map(({data:r},i)=>{
 let candidates=bills.filter(b=>b.num===r.reference),bill=candidates[0],rest=bill?Number(bill.gross)-Number(bill.paid):null
 let result=counts.get(r.reference)>1?'Referenz mehrfach erfasst':!bill?'Rechnung unbekannt':candidates.length>1?'Mehrdeutige Rechnung':rest<=0?'Bereits ausgeglichen':r.cents<rest?'Mögliche Teilzahlung':r.cents>rest?'Überzahlung prüfen':matches[i]?'Eindeutiger Vorschlag':'Manuell prüfen'
 return {...r,rest,result,job:candidates.length===1?bill.job:null}
 })
}
function gwDeadlines(d,day){
 const at=Date.parse(day),alerts=[]
 function push(date,title,detail,job){
 if(!date||!Number.isFinite(Date.parse(date)))return
 let days=Math.round((Date.parse(date)-at)/86400000)
 if(days<=7)alerts.push({days,date,title,detail,job})
 }
 for(const x of d.records)if(!['Verworfen','Erledigt','Abgenommen'].includes(x.data.state)&&x.kind!=='absence')push(x.data.due,x.data.title,x.data.topic||x.data.note,x.job)
 for(const x of d.members)if(x.active)push(x.expires,'Nachweis prüfen',x.name)
 for(const x of d.hub.checks||[])push(x.due,x.name,x.title)
 for(const x of d.hub.cases)if(x.stage!=='done')push(x.followup_on,'Wiedervorlage',x.title,x.id)
 for(const x of d.marketing?.ads||[])if(x.status==='Online')push(x.end,'Anzeigenlaufzeit',x.name)
 for(const x of d.offers)if(d.hub.cases.some(j=>j.id===x.job&&!j.ord&&j.stage!=='done'))push(x.valid_until,'Angebotsfrist',x.name+' · '+x.reference,x.job)
 return alerts.sort((a,b)=>a.days-b.days)
}
