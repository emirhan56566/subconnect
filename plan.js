const planGW=[
['29.1','Entwicklungszentrale','Roadmap und Status|Fehlerregister|Testnachweise|Kosten und Integrationen|Abnahmeprotokoll'],
['30.1','Geschäftsführung','Karten anordnen|Layout speichern|Kennzahlen aktualisieren|Tagesvergleich|Wochenvergleich|Monatsvergleich|Jahresvergleich|Umsatzprognose|Provisionsprognose|Warnungen und Maßnahmen|PDF-Bericht|Excel-Export'],
['30.2','Kundenportal','Eigene Anfragen|Dateien nachreichen|Informationen ergänzen|Angebotsentscheidung|Terminbestätigung|Statusverfolgung|Nachrichten|Reklamation|Bewertung'],
['30.3','Webseite','Mobile Formulare|Ladezeiten|Suchmaschinenoptimierung|Vollständigkeit|Spamabwehr|Conversion-Messung|Entwürfe'],
['30.4','Kundenverwaltung','Kundenakte|Dubletten erkennen|Geprüfte Zusammenführung|Ansprechpartner|Klassifizierung|Kundenwert|Wiedervorlagen|Einwilligungen|Auskunft und Export|Löschung'],
['31.1','Auftragsakte','Teilaufträge|Abhängigkeiten|Nachträge|Finanzauswirkung|Fristüberwachung|Eskalation|Archiv|Aktenexport|Wiedereröffnung'],
['31.2','Sonderfälle','Kunde antwortet nicht|Budget überschritten|Betrieb fällt aus|Angebot abgelaufen|Vertretung|Reklamation|Zahlungsverzug|Storno|Unterlagen fehlen|SOS'],
['31.3','Qualität','Fehlererkennung|Plausibilität|Pflichtnachweise|Abweichungen|Ursachenanalyse|Auswertung'],
['32.1','Personal','Einladung zustellen|Passwort zurücksetzen|Eintritt|Wechsel|Austritt|Übergabe|Dokumentenfristen|Historie'],
['32.2','Berechtigungen','Feldrechte|Rollenempfehlungen|Ansicht simulieren|Temporärer Zugriff|Vier-Augen-Prinzip|Konflikte|17 Rollen im Praxistest'],
['32.3','Team','Organigramm|Kapazitäten|Auslastung|Aufgabenverteilung|Urlaub|Vertretung|Teamkennzahlen|Arbeitszeit'],
['32.4','Akademie','Lernpfade|Einarbeitung|Prüfungen|Nachweise|Nachschulung|Kontexthilfe|Offene Fragen'],
['33','Fachbetriebe','Unternehmen|Ansprechpartner|Niederlassungen|Spezialisierungen|Regionen|Kapazitäten|Zertifikate|Versicherung|Preisentwicklung|Angebote|Reklamationen|Zuverlässigkeit|Matching|Partnerportal'],
['34','Auftragsbörse','Deutschland|Österreich|Schweiz|Frankreich|Niederlande|Belgien|Luxemburg|Polen|Tschechien|Dänemark|Aktualisierung|Dubletten|Umkreis|Karte|Suchaufträge|Benachrichtigungen|Quellenrechte|100.000 Treffer|1 Mio. Treffer'],
['35','Marketing','Werbekanäle|Anzeigen|Kalender|KI-Texte|Kampagnen|Kostenimport|Conversion|Herkunft|Provision|Rentabilität|Budgetempfehlung|A/B-Auswertung|Verlängerung|Plattformen'],
['36','Dokumente','OCR|Klassifizierung|E-Signatur|Versionierung|Vorlagen|Freigaben|Volltext|Zuordnung|Schadsoftwareprüfung|Aufbewahrung|Speicher|Archivierung'],
['37','Kommunikation','Zoho verbinden|Synchronisierung|Produktiver Versand|Auftragszuordnung|Kundenzuordnung|Fachbetriebszuordnung|Team-Postfach|Anhänge|Zustellung|Rückläufer|Vorlagen|KI-Antworten|Historie|Telefonnotizen|Wiedervorlagen|Kontaktsperren'],
['38','Finanzen','Ausgangsrechnungen|Eingangsrechnungen|XRechnung|ZUGFeRD|Bankanbindung|Zahlungsabgleich|Provisionen|Mahnwesen|Betriebskosten|Steuerkonfiguration|DATEV|Liquidität|Deckungsbeiträge|Steuerliche Prüfung'],
['39','Assistenz','Geschäftsführung|Kundenservice|Vertrieb|Recherche|Leistungsverzeichnis|Angebote|Kommunikation|Prozesse|Personal|Marketing|Finanzen|Qualität|Rechte und Kosten'],
['40','Betrieb','MFA|Datenbankrechte|Sitzungen|Protokollierung|Backups|Wiederherstellung|Datenschutz|Löschung|Aufbewahrung|Überwachung|Fehlermeldungen|Kapazität|Kosten|Notfallplan|Lasttest|Unabhängige Prüfung'],
['41','Praxistest','20 Standardfälle|5 SOS|5 Ablehnungen|5 Absagen|5 Dokumentenlücken|10 Reklamationen|5 Stornierungen|10 Zahlungsverzüge|5 Übergaben|10 Mehrgewerkefälle|5 Nachträge|5 Kommunikationsfehler|5 Berechtigungen|5 Unterbrechungen'],
['42','Freigabe','Kritische Fehler beseitigt|Pflichtfunktionen abgenommen|Schnittstellen geprüft|Rechtliche Prüfung|Finanzprüfung|Wiederherstellung belegt|Mitarbeiterzugänge|Produktivumgebung|Daten getrennt|Rückfallplan|Geschäftsführungsfreigabe'],
['43','Fachbetriebsdatenbank','Einzelanlage|Quellenangabe|CSV-Vorschau|Import|Bestandsverknüpfung'],
['44','Betriebsrecherche','Eigene Akten durchsuchen|Dubletten nach Name und Domain|Externe Quellenanbindung'],
['45','Bieterportal','Zugang beantragen|Identität und Freigabe|Angebot oder Absage|Kontosperre'],
['46','KI-Verwaltung','Gerätemodell prüfen|Lokale Ausführung|Modellqualität prüfen'],
['47','Anfrageanalyse','Mengenhinweise|Gewerkehinweise|Gesprächsfragen'],
['48','Leistungsverzeichnis','Gewerkevorlagen|Bearbeitbare Positionen|KI-Entwurf|Plananalyse'],
['49','Bietersuche','Eignung und Sperren|Ortspriorität|Entfernung und KI-Ranking'],
['50','Ausschreibungszentrale','Projektbezug|Vorschau|Interne Einladungen|Rücknahme'],
['51','Preisspiegel','Positionsvergleich|Vollständigkeit|Angebotsfrist|Auftragsakte'],
['52','Preisdatenbank','Einzelpreise|Median pro Einheit|Kostenschätzung|Repräsentative Marktdaten'],
['53','Datenaustausch','X83-Teilimport|Excel-Export|PDF-Erstellung|GAEB-Rundlauf'],
['54','Benachrichtigungen','Portalhinweise|Lesestatus|Externer Versand'],
['55','Netzwerksteuerung','Kennzahlen|Gewerkeauswertung|Bericht|Cosuno-Abgleich']
].map(([version,title,items])=>({version,title,items:items.split('|').map((name,i)=>({name,key:version+'-'+i}))}))
const gwReasons={
'Kunde antwortet nicht':'Letzten Kontakt und erlaubten Kanal prüfen, Rückmeldefrist setzen.',
'Budget überschritten':'Betrag und Differenz festhalten. Vor Weiterarbeit Zustimmung dokumentieren.',
'Betrieb fällt aus':'Termine prüfen, geeigneten Ersatz auswählen und Übergabe abstimmen.',
'Angebot abgelaufen':'Gültigkeit und Konditionen erneut anfragen. Keine automatische Annahme.',
'Vertretung':'Berechtigungen prüfen und Teamübergabe mit Fristen dokumentieren.',
'Reklamation':'Mangel und Nachweis erfassen. Zuständigkeit und Rückmeldefrist vereinbaren.',
'Zahlungsverzug':'Zahlung, Fälligkeit, Einwände und bisherige Erinnerungen prüfen.',
'Storno':'Grund, Vertragsstand und offene Leistungen prüfen. Abrechnung separat klären.',
'Unterlagen fehlen':'Erforderlichen Nachweis benennen, Frist setzen, Eingang kontrollieren.',
'SOS':'Dringlichkeit sofort prüfen. Bei akuter Gefahr an den Notruf verweisen.'}
function gwPeriod(day,unit,prev=false){
 const d=new Date(day+'T00:00:00Z'),iso=x=>x.toISOString().slice(0,10)
 if(unit==='Woche')d.setUTCDate(d.getUTCDate()-(d.getUTCDay()+6)%7)
 if(unit==='Monat'||unit==='Jahr')d.setUTCDate(1)
 if(unit==='Jahr')d.setUTCMonth(0)
 const move=n=>unit==='Jahr'?d.setUTCFullYear(d.getUTCFullYear()+n):unit==='Monat'?d.setUTCMonth(d.getUTCMonth()+n):d.setUTCDate(d.getUTCDate()+n*(unit==='Woche'?7:1))
 if(prev)move(-1)
 let from=iso(d);move(1);return [from,iso(d)]
}
function gwGross(list,fn){return list.reduce((s,x)=>s+Number(fn(x)||0),0)}
function gwMetrics(d,day,unit,prev){
 const [from,end]=gwPeriod(day,unit,prev),inRange=x=>x>=from&&x<end,formatter=new Intl.DateTimeFormat('sv-SE',{timeZone:'Europe/Berlin'}),local=t=>formatter.format(new Date(t))
 let cases=d.hub.cases.filter(j=>inRange(local(j.created_at))),bills=d.hub.bills.filter(b=>inRange(b.issued))
 return {from,end,requests:cases.length,sos:cases.filter(j=>j.kind==='sos').length,invoiced:gwGross(bills,b=>b.gross),paid:gwGross(d.cash,x=>inRange(x.date)?x.cents:0),expenses:gwGross(d.records,x=>x.kind==='ledger'&&x.data.state!=='Verworfen'&&inRange(x.data.date)?x.data.cents:0)}
}
function gwMatch(p,region,trade,today){
 let a=p.rating||{},ok=a.verified==='Ja'&&a.blocked!=='Ja'&&a.expires>=today&&!p.expired&&Number(a.slots)>0
 let fit=!!trade&&String(a.trades||'').toLowerCase().split(',').some(t=>t.trim()===trade.trim().toLowerCase())
 let score=25*Number(fit)+20*Number(+a.slots>0)+15*(+a.reliability||0)/5+15*Number(!!region&&String(a.region||'').toLowerCase()===region.toLowerCase())+10*(+a.price||0)/5+10*(+a.satisfaction||0)/5+Math.min(5,p.uses)
 return {ok:!!(ok&&fit),score:Math.round(score)}
}
function gwReconcile(rows,bills){
 let candidates=rows.map(({data:v})=>bills.filter(b=>b.num===v.reference&&+v.cents===+b.gross-Number(b.paid)&&+v.cents>0))
 return candidates.map(c=>c.length===1&&candidates.filter(o=>o.includes(c[0])).length===1?c[0]:null)
}
function gwCSV(rows){return '\uFEFF'+rows.map(row=>row.map(x=>{let s=String(x??'');return '"'+(typeof x==='string'&&/^[\s]*[=+@-]/.test(s)?"'":'')+s.replaceAll('"','""')+'"'}).join(';')).join('\r\n')}
// Review hints only. These cannot grant approval or change a stored decision.
function gwMilestone(key){
 const recorded={
 '43':[0,1,2,3,4],'44':[0,1],'45':[0,1,2,3],'46':[0],'47':[0,1,2],'48':[0,1],'49':[0,1],'50':[0,1,2,3],'51':[0,1,2,3],'52':[0,1,2],'53':[0,1,2],'54':[0,1],'55':[0,1,2,3],
 '29.1':[0,1,2,4],'30.1':[0,1,2,3,4,5,6,7,8,9,10,11],'30.2':[0,1,2,3,4,5,6,7,8],'30.3':[3,6],
 '30.4':[1,2,3,4,6,7],'31.1':[0,1,2,3,4,7],'31.3':[0,1,2,3,5],'32.1':[5,6],'32.2':[1,3],
 '32.3':[0,1,2,6],'32.4':[0,1,2,3,5],'33':[0,2,3,4,5,9,10,11,12],'34':[12,14],
 '35':[0,1,2,4,5,7,10,11],'36':[3,4,5,6,7,10],'37':[7,10,12,13,14],'38':[6,8],'40':[3,11,12,13]
 }
 const [version,n]=key.split('-')
 if(recorded[version]?.includes(+n))return 'Umgesetzt'
 if(['32.1-0','32.1-1','34-16','35-13','36-2','37-0','37-2','38-4','38-13','40-15','42-3','42-4','42-10'].includes(key))return 'Extern'
 if(['36-0','36-8','38-2','38-3','38-10','39-12','40-14'].includes(key))return 'Geplant'
 return 'Prüfen'
}

function gwOutlook(d,day,rate){
 const [year,month,elapsed]=day.split('-').map(Number)
 const days=new Date(Date.UTC(year,month,0)).getUTCDate()
 const billed=new Set(d.hub.bills.map(x=>x.job))
 const open=new Set(d.hub.cases.filter(j=>j.stage!=='done').map(j=>j.id))
 const gross=gwGross(d.hub.bills.filter(b=>b.issued>=day.slice(0,7)+'-01'&&b.issued<=day),b=>b.gross)
 const fees=new Map()
 for(const f of d.metrics?.fees||[])if(open.has(f.job)&&!billed.has(f.job)&&Number(f.cents)>0)fees.set(f.job,Number(f.cents))
 return {month:Math.round(gross*days/elapsed),gross,days,elapsed,count:fees.size,expected:Math.round(gwGross([...fees.values()],x=>x)*rate/100)}
}
function gwCustomerExtract(d,id){
 const j=d.hub.cases.find(x=>x.id===id)
 if(!j)throw Error('Akte nicht verfügbar')
 const {name,email,phone}=d.contacts.find(x=>x.job===id)||{}
 return {kontakt:{name,email,phone},anfrage:{titel:j.title,region:j.region,datum:j.created_at},
 kontaktstatus:d.records.filter(x=>x.job===id&&x.kind==='consent').map(({data})=>({kanal:data.channel,status:data.state})),
 zahlungenCent:gwGross(d.hub.bills.filter(b=>b.job===id),b=>b.paid)}
}
function gwFunnel(action){
 const key='gw30-counts'
 try{
 if(action==='off'){sessionStorage.removeItem(key);return null}
 let s=action==='on'?{starts:0,ready:0,sent:0}:JSON.parse(sessionStorage.getItem(key))
 if(!s)return null
 if(action==='start'&&!s.active){s.starts++;s.active=true;s.complete=false}
 if(action==='ready'&&s.active&&!s.complete){s.ready++;s.complete=true}
 if(action==='sent'&&s.active){s.sent++;s.active=false}
 sessionStorage.setItem(key,JSON.stringify(s));return s
 }catch{return null}
}

function gwBudget40(d,day){
 const m=d.marketing,ads=gwCampaigns(d)
 const costs=gwGross((m?.costs||[]).filter(x=>x.date?.startsWith(day.slice(0,7))),x=>Math.round(x.amount*100))
 const left=Math.round((m?.config?.[0]?.budget??500)*100)-costs
 const candidates=ads.filter(x=>x.status==='Online'&&x.count>=10&&x.net>0&&x.wins>=2&&x.cost>0&&(!x.end||x.end>=day))
 .sort((a,b)=>a.cost/a.wins-b.cost/b.wins)
 return {left,proposal:Math.max(0,Math.floor((left-Math.round((m?.config?.[0]?.reserve??50)*100))*.2)),best:candidates[0]}
}
function gwFinance40(d,day){
 const bills=d.hub.bills,expenses=d.records.filter(x=>x.kind==='expense40'&&x.data.state!=='Verworfen')
 const end=new Date(Date.parse(day)+30*86400000).toISOString().slice(0,10)
 const pending=expenses.filter(x=>x.data.state==='Offen')
 const income=gwGross(bills.filter(b=>b.due&&b.due<=end),b=>Math.max(0,+b.gross-b.paid))
 const payments=gwGross(pending.filter(x=>x.data.due<=end),x=>x.data.cents)
 const overdue=gwGross(pending.filter(x=>x.data.due<day),x=>x.data.cents)
 const costs=new Map(),sales=new Map()
 for(const x of expenses)if(x.job)costs.set(x.job,(costs.get(x.job)||0)+Number(x.data.cents))
 for(const b of bills)sales.set(b.job,(sales.get(b.job)||0)+Number(b.gross))
 return {income,payments,overdue,gap:income-payments,byJob:[...new Set([...costs.keys(),...sales.keys()])].map(job=>({job,gross:sales.get(job)||0,cost:costs.get(job)||0}))}
}
function gwQuality40(d,day){
 let jobs=new Map(d.hub.cases.map(j=>[j.id,j])),warnings=[]
 const add=(job,reason,action)=>warnings.push({job,reason,action})
 for(const x of d.tasks)if(x.due&&x.due<day)add(x.job,'Frist überschritten',x.title)
 for(const x of d.offers){
 if(x.valid_until&&x.received_on>x.valid_until)add(x.job,'Widersprüchliche Angebotsfrist','Eingang und Frist prüfen')
 if(x.valid_until&&x.valid_until<day&&jobs.get(x.job)?.stage!=='done')add(x.job,'Angebot abgelaufen',x.reference)
 if(Number(x.amount)<=0)add(x.job,'Angebot ohne positiven Preis',x.reference)}
 for(const x of d.hub.bills){
 if(+x.paid>+x.gross)add(x.job,'Überzahlung',x.num)
 if(x.due&&x.issued>x.due)add(x.job,'Fälligkeit vor Rechnung',x.num)
 if(x.due&&x.due<day&&+x.paid<+x.gross)add(x.job,'Zahlungsverzug',x.num)}
 for(const x of d.records)if(x.kind.endsWith('40')&&x.data.state==='Offen'&&x.data.due<day&&!x.task)add(x.job,'Prüffrist überschritten',x.data.title)
 return warnings
}
function gwPrices40(offers){
 const groups=new Map()
 for(const x of offers){
 const key=JSON.stringify([x.name,x.basis])
 if(!groups.has(key))groups.set(key,[])
 groups.get(key).push(x)}
 return [...groups.values()].filter(g=>g.length>1).map(g=>{
 g.sort((x,y)=>String(x.received_on).localeCompare(String(y.received_on)))
 const a=g[0],b=g.at(-1)
 return {name:a.name,basis:a.basis,first:a.amount,last:b.amount,count:g.length,change:a.amount>0?Math.round((b.amount/a.amount-1)*1000)/10:null}})
}
function gwFile40(filename){
 const n=String(filename).toLowerCase()
 if(/\.(exe|com|bat|scr|cmd|js|html|ps1|vbs)(\.|$)/.test(n))return 'Dateiendung prüfen'
 if(/rechnung|invoice|faktura/.test(n))return 'Rechnung'
 if(/angebot|offerte/.test(n))return 'Angebot'
 if(/vertrag|contract/.test(n))return 'Vertrag'
 if(/protokoll|abnahme/.test(n))return 'Protokoll'
 return 'Manuell zuordnen'
}

function gwReadiness42(records){
 const accepted=new Set(records.filter(r=>r.kind==='goal'&&r.data.state==='Abgenommen'&&r.data.proof?.trim().length>=10).map(r=>r.data.key))
 const required=planGW.find(g=>g.version==='42').items
 return {pending:required.filter(x=>!accepted.has(x.key)),critical:records.filter(r=>r.kind==='issue'&&r.data.priority==='Kritisch'&&!['Erledigt','Verworfen'].includes(r.data.state)).length}
}
