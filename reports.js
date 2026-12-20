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
 if(!m)return []
 const jobs=new Map(d.ads.map(a=>[a.job,a.ad])),ambiguous=new Set()
 for(const l of m.leads.filter(x=>x.job&&!d.ads.some(a=>a.job===x.job))){
 if(jobs.has(l.job)&&jobs.get(l.job)!==l.ad)ambiguous.add(l.job)
 else jobs.set(l.job,l.ad)
 }
 for(const j of ambiguous)jobs.delete(j)
 const result=m.ads.map(a=>{
 const cost=gwGross(m.costs.filter(c=>c.ad===a.id),x=>Math.round(Number(x.amount)*100))
 const ids=[...jobs].filter(([j,id])=>id===a.id).map(([j])=>j)
 const paid=gwGross(d.hub.bills.filter(b=>ids.includes(b.job)),x=>x.paid)
 const wins=d.hub.cases.filter(j=>ids.includes(j.id)&&j.ord).length
 return {...a,cost,paid,wins,count:ids.length,net:paid-cost,rate:ids.length?wins/ids.length:0}
 })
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
