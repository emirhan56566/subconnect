;(()=>{
const E=x=>esc(String(x??'')),money=c=>(Number(c||0)/100).toLocaleString('de-DE',{style:'currency',currency:'EUR'}),each=(a,f)=>a.map(f).join(''),today=()=>berlinDate()
const insights=(p_op,p_data={})=>rpc29('gw_insights',{p_op,p_data})
const api=(p_op,p_data={})=>rpc29('gw_cockpit',{p_op,p_data})
const btn=(a,t,id='')=>'<button type="button" data-cp="'+a+'" data-key="'+E(id)+'">'+E(t)+'</button>'
const tag=(s,type='')=>'<span class="w-tag '+type+'">'+E(s)+'</span>'
const row=(t,d,b='')=>'<div class="w-row"><div><strong>'+E(t)+'</strong><div>'+E(d)+'</div></div><div>'+b+'</div></div>'
const grid=s=>'<div class="w-grid">'+s+'</div>',tile=(a,b,c='')=>'<div class="w-tile"><small>'+E(a)+'</small><strong>'+E(b)+'</strong><small>'+E(c)+'</small></div>'
const block=(title,body)=>'<article><h3>'+E(title)+'</h3>'+body+'</article>'
const label=j=>j?[j.ord||j.ref,j.title,j.region].filter(Boolean).join(' · '):'Ohne Akte'
const open=j=>opButton('Zur Akte','ops_case',j,true)
const empty='<p>Keine passenden Einträge.</p>'
const states=['Geplant','In Arbeit','Umgesetzt','Prüfen','Extern','Blockiert','Abgenommen']
const status=s=>tag(s,['Abgenommen','Erledigt','Erteilt'].includes(s)?'green':['Blockiert','Widerspruch','Verworfen'].includes(s)?'red':'')
const input=(key,title,type='text',v='',required=true,extra='')=>{
 let attrs=' name="'+key+'" '+(required?'required ':'')+extra
 return '<label>'+E(title)+(Array.isArray(type)?'<select'+attrs+'>'+each(type,x=>{let [id,l]=Array.isArray(x)?x:[x,x];return '<option value="'+E(id)+'" '+(String(id)===String(v)?'selected':'')+'>'+E(l)+'</option>'})+'</select>':type==='area'?'<textarea rows="4" maxlength="2000" '+attrs+'>'+E(v)+'</textarea>':'<input type="'+type+'" '+attrs+' value="'+E(v)+'">')+'</label>'
}
const names={goal:'Abnahmepunkt',issue:'Fehler',release:'Testbericht',contact:'Ansprechpartner',link:'Kundenakten verbinden',consent:'Kontaktrecht',incident:'Sonderfall',dependency:'Vorgänger festlegen',capacity:'Teamkapazität',absence:'Abwesenheit',training:'Nachschulung',partner:'Eignungsprofil',ledger:'Ausgabe',bank:'Testzahlung abgleichen',service:'Monatliche Systemkosten',source:'Quellenprüfung',document:'Dokumentenprüfung',security:'Betriebsnachweis'}
const tabs={overview:'Übersicht',road:'Entwicklung',crm:'Kunden',cases:'Aufträge',team:'Team',partners:'Fachbetriebe',market:'Reichweite',docs:'Post & Dateien',money:'Finanzen',risk:'Betrieb'}
const blank='Auswählen …', select=a=>[['',blank],...a]
const pageFor={goal:'road',issue:'road',release:'road',contact:'crm',link:'crm',consent:'crm',incident:'cases',dependency:'cases',capacity:'team',absence:'team',training:'team',partner:'partners',source:'market',document:'docs',customer:'docs',ledger:'money',bank:'money',service:'risk',security:'risk'}
const active=x=>!['Erledigt','Verworfen','Abgenommen'].includes(x.data.state)
function shell(html){return '<section class="w-panel">'+html+'</section>'}
class Cockpit extends HTMLElement{
 connectedCallback(){
 this.page=this.hasAttribute('dev')?'road':'overview';this.unit='Monat';this.q='';this.criteria='';this.actor=token;try{let l=JSON.parse(localStorage.getItem('gw30-layout'));if(Array.isArray(l))this.layout=l}catch{}
 this.onclick=e=>{let b=e.target.closest('[data-cp]');if(!b)return;e.stopPropagation();this.run(b,()=>this.act(b.dataset.cp,b.dataset.key))}
 this.onchange=e=>{const f=e.target;if(f.name==='topic'&&f.form?.dataset.type==='incident'){this.querySelector('[data-guide]').textContent=gwReasons[f.value]||''}
 if(f.name==='proposalJob'){this.proposalJob=f.value;this.list()}
 if(f.name==='rate'){this.rate=Number(f.value);this.list()}
 if(f.name==='criteria'){this.criteria=f.value;this.list()}}
 this.oninput=e=>{if(e.target.name==='lookup'){this.q=e.target.value;this.list()}}
 this.onsubmit=e=>{e.preventDefault();e.stopPropagation();this.run(e.submitter,()=>this.save(e.target))}
 this.load()
 this.timer=setInterval(()=>{if(!document.hidden&&!this.sorting&&!this.loading&&this.page==='overview'&&!this.querySelector('[data-editor] form')&&!this.querySelector('[name=ask]:focus')&&!this.querySelector('details[open]'))this.load('',true)},60000)
 }
 disconnectedCallback(){clearInterval(this.timer)}
 error(e){let p=this.querySelector('[role=status]');if(!p){this.innerHTML=shell('<p role="status"></p>'+btn('reload','Neu versuchen'));p=this.querySelector('[role=status]')}p.textContent=e.message;p.scrollIntoView({block:'nearest'})}
 async run(b,fn){if(b)b.disabled=true;try{await fn()}catch(e){this.error(e)}finally{if(b)b.disabled=false}}
 async load(msg='',silent=false){
 const ticket=this.ticket=Symbol();this.loading=true
 if(!silent&&!this.d)this.innerHTML='Unternehmensdaten werden geladen …'
 try{const [d,metrics]=await Promise.all([api('load'),insights('overview')]);d.metrics=metrics
 if(!this.isConnected||this.actor!==token||this.ticket!==ticket||silent&&(this.page!=='overview'||this.sorting||this.querySelector('details[open]')||this.querySelector('[data-editor] form')||this.querySelector('[name=ask]:focus')))return
 this.d=d;this.jobs=d.hub.cases;this.records=d.records;this.goals=new Map(this.of('goal').map(x=>[x.data.key,x]));this.draw(msg)
 }catch(e){this.error(e)}finally{this.loading=false}}
 of(kind){return this.records.filter(x=>x.kind===kind)}
 job(id){return this.jobs.find(x=>x.id===id)}
 hits(...s){return s.join(' ').toLowerCase().includes(this.q.trim().toLowerCase())}
 draw(msg=''){
 this.innerHTML=shell('<div class="w-head"><div><small>GEWERKORA · INTERN · TESTDATEN</small><h2>'+E(this.page==='road'?'Entwicklungszentrale':'Unternehmenssteuerung')+'</h2><small>Stand '+E(new Date(this.d.system.time).toLocaleString('de-DE'))+' · Übersicht aktualisiert sich minütlich</small></div>'+btn('reload','Aktualisieren')+'</div><nav>'+each(Object.entries(tabs),([k,v])=>k===this.page?tag(v,'green'):btn('tab',v,k))+'</nav><p role="status">'+E(msg)+'</p><section data-editor></section><div class="w-bar">'+(!['overview','risk'].includes(this.page)?input('lookup','Suchen','search',this.q,false):'')+(this.page==='road'?input('criteria','Status',[['','Alle'],...states],this.criteria,false):'')+btn('excel','Excel')+btn('export','Tabelle · CSV')+btn('print','Drucken / PDF')+'</div><section data-results></section>')
 this.list()
 }
 list(){this.rows=[];this.querySelector('[data-results]').innerHTML=list40(this)+this[this.page]();if(this.page==='overview'&&this.ask)this.querySelector('[data-answer]').innerHTML=each(gwAdvice(this.d,this.ask,today()),x=>row(x.title,x.text,x.job?open(x.job):''))||empty}
 entries(...kinds){
 return each(this.records.filter(r=>kinds.includes(r.kind)&&this.hits(r.data.title,r.data.note,r.data.topic,r.data.reference,r.data.reply,label(this.job(r.job)))),r=>{
 const v=r.data
 return row(v.title,[names[r.kind]||'Kundenportal',v.topic,v.channel,v.result,v.contact,v.reference,v.date,v.due,v.cents&&money(v.cents),r.job&&label(this.job(r.job)),v.note,v.reply].filter(Boolean).join(' · '),status(v.state)+btn('edit','Bearbeiten',r.item)+btn('history','Verlauf',r.item))
 })||empty}
 actions(...kinds){return '<div class="w-bar">'+each(kinds,k=>btn('new','+ '+names[k],k))+'</div>'}
 overview(){
 const d=this.d,a=gwMetrics(d,today(),this.unit,false),b=gwMetrics(d,today(),this.unit,true)
 const defs=[['requests','Anfragen'],['sos','SOS'],['invoiced','Testrechnungen'],['paid','Testzahlungen'],['expenses','Ausgaben']]
 this.rows=[['Kennzahl',a.from,b.from],...defs.map(([k,t],i)=>[t+(i>1?' (Cent)':''),a[k],b[k]])]
 const rate=this.rate??50,forecast=gwOutlook(d,today(),rate)
 const layout=this.layout||defs.map(x=>x[0])
 this.order=[...new Set([...layout,...defs.map(x=>x[0])])].filter(k=>defs.some(x=>x[0]===k))
 const cards=each(this.order,(k,i)=>{
 const n=defs.findIndex(x=>x[0]===k),title=defs[n][1]
 return '<div>'+tile(title,n>1?money(a[k]):a[k],'Zuvor '+(n>1?money(b[k]):b[k]))+(this.sorting?(i?btn('left','Vor',k):'')+(i<defs.length-1?btn('right','Zurück',k):''):'')+'</div>'})
 const outlook=block('Prognose · Testdaten',grid(tile('Rechnungsumsatz bis Monatsende',money(forecast.month),money(forecast.gross)+' brutto an '+forecast.elapsed+' von '+forecast.days+' Tagen')+tile('Provision · offene Akten',money(forecast.expected),forecast.count+' Pläne ohne Rechnung · '+rate+' % angenommen'))+
 '<p>Der bisherige Tagesdurchschnitt wird auf den Monat hochgerechnet. Die Provision zeigt ein separates Szenario über alle offenen Laufzeiten.</p>'+input('rate','Angenommene Abschlussquote',[0,25,50,75,100].map(n=>[n,n+' %']),rate)+btn('report','PDF-Bericht'))
 this.rows.push(['Monatshochrechnung brutto (Cent)',forecast.month,''],['Provision bei '+rate+' % (Cent)',forecast.expected,''])
 let overdue=d.tasks.filter(t=>t.due&&t.due<today()),noStaff=this.jobs.filter(j=>!j.assignee&&j.stage!=='done'),alerts=[]
 if(overdue.length)alerts.push(['Frist überschritten',overdue.length+' Aufgaben prüfen','cases'])
 if(noStaff.length)alerts.push(['Verantwortung klären',noStaff.length+' Akten ohne Gesamtzuweisung','team'])
 if(!d.system.accepted)alerts.push(['Mitarbeiterzugang testen','Keine angenommene Einladung erfasst','team'])
 if(!d.system.backups.length)alerts.push(['Wiederherstellung nachweisen','Kein Backup-Nachweis hinterlegt','risk'])
 if(!d.system.delivered||!d.system.imported)alerts.push(['Postfach prüfen','Empfang und Zustellung noch nicht beide belegt','docs'])
 if(d.hub.bills.some(x=>x.due<today()&&+x.gross>+x.paid))alerts.push(['Offene Forderungen','Fälligkeiten und Testzahlungen abgleichen','money'])
 if(this.of('issue').some(active))alerts.push(['Fehler offen','Prüfprotokoll bearbeiten','road'])
 this.alerts=alerts
 return '<div class="w-bar">'+btn('sort',this.sorting?'Layout speichern':'Karten anordnen')+each(['Tag','Woche','Monat','Jahr'],u=>u===this.unit?tag(u):btn('unit',u,u))+'</div><p>Laufender Zeitraum ab '+E(a.from)+' · Vergleich mit vollständigem Vorzeitraum ab '+E(b.from)+'</p>'+grid(cards)+outlook+
 priority40(this)+advisors40(this)+block('Fragen zum Tagesgeschäft','<form data-type="ask">'+input('ask','Lokale Auswertung nach Stichwort · etwa „Welche Rechnungen sind überfällig?“','search',this.ask||'Probleme heute')+'<button>Auswerten</button></form><div data-answer></div>')+
 block('Heute prüfen',each(alerts,([t,v,k])=>row(t,v,btn('tab',tabs[k],k)))||'Keine aktuellen Hinweise.')+
 block('Fristen und Prüfungen · nächste 7 Tage und überfällig',each(gwDeadlines(d,today()),x=>row(x.title,x.detail,tag(x.date,x.days<0?'red':'')+(x.job?open(x.job):'')))||empty)+
 block('Pflichtaufgaben',each(d.tasks.slice(0,12),t=>row(t.title,label(this.job(t.job)),tag(t.due||'Ohne Frist',t.due&&t.due<today()?'red':'')+open(t.job)))||empty)
 }
 road(){
 const check42=gwReadiness42(this.records)
 let done=0,all=0,blocked=0,external=0,implemented=0
 this.rows=[['Version','Bereich','Kriterium','Status','Nachweis']]
 let groups=each(planGW,g=>{
 let count=0,s=each(g.items,x=>{
 const r=this.goals.get(x.key),state=r?.data.state||gwMilestone(x.key)
 all++;if(state==='Abgenommen'){done++;count++}if(state==='Blockiert')blocked++;if(state==='Extern')external++;if(state==='Umgesetzt')implemented++
 if(!this.hits(x.name,g.version,g.title,r?.data.note)||this.criteria&&state!==this.criteria)return ''
 this.rows.push([g.version,g.title,x.name,state,r?.data.proof||''])
 return row(x.name,r?.data.note||'Noch keine Einzelabnahme',status(state)+btn('goal','Prüfen',x.key)+(r?btn('history','Verlauf',r.item):''))
 })
 return s?'<details '+(this.q||this.criteria?'open':'')+'><summary>R'+g.version+' · '+E(g.title)+' · '+count+'/'+g.items.length+'</summary>'+s+'</details>':''})
 return grid(tile('Abgenommen',done+' / '+all,'Dokumentierte Einzelprüfungen')+tile('Umgesetzt',implemented,'Noch ohne Einzelabnahme')+tile('Blockiert',blocked)+tile('Externe Abhängigkeiten',external)+tile('Offene Fehler',this.of('issue').filter(active).length))+
 '<progress max="'+all+'" value="'+done+'" style="width:100%"></progress><p>Die Quote zählt bestätigte Nachweise. „Umgesetzt“ bezeichnet verfügbare Testfunktionen. Teilfunktionen und ungeprüfte Kriterien bleiben zur Prüfung offen. Die Produktivfreigabe bleibt separat.</p>'+
 block('R41 · Praxistest vom 21.12.2026','<p>20 synthetische Standardaufträge mit jeweils 35 Schritten in zehn Phasen, 80 Sonderfallprüfungen und 17 Rollenprofile bestanden. Getrennte Datenbanktests mit Rollback. Keine unabhängige Abnahme.</p>')+
 block('R42 · Testbetrieb bleibt aktiv',row(check42.pending.length+' von 11 Freigaben offen',check42.critical+' kritische Fehler im Register')+each(check42.pending,x=>row(x.name,'Nachweis ausstehend',btn('goal','Nachweis prüfen',x.key))))+
 block('Produktivfreigabe · ausstehend',each(gwStartChecks(this.records,this.d.system),x=>tag(x)))+
 '<details><summary>R31 bis R40 · Testbetrieb und Grenzen</summary><p>Aufträge bündelt Teilaufträge, Nachträge und Qualitätsprüfungen. Nachträge prüft eine zweite berechtigte Person unter Auftragsakten. Lernziele erscheinen in der Akademie. Fachbetriebe erfasst Standorte und Prüffristen.</p><p>Reichweite enthält Suchaufträge, Anzeigenkalender und A/B-Vergleiche. Post &amp; Dateien bündelt Gesprächsnotizen und Dateiprüfungen. Finanzen zeigt Eingangsbelege. Unter Betrieb lassen sich Serverwerte kontrollieren. Die Assistenz arbeitet mit lokalen Regeln.</p><p>Keine echte Zahlungsabwicklung, Signatur oder Malwareprüfung. Keine automatische Veröffentlichung, automatische Löschung oder Wiederherstellung. Es gelten weiterhin die jeweiligen Einzelabnahmen.</p></details>'+
 '<details><summary>Testprotokoll · 20.12.2026</summary><p>20 Standardaufträge · jeweils 35 Schritte in 10 Phasen. Finanzvorgänge simuliert. 80 gezielte Einzeltests zu Sonderfällen. Zusätzlich 100 Aufgabenzyklen und 17 Rollenprofile geprüft. Alle Testdaten zurückgerollt. Keine Live-Abnahme.</p><p>Die Sonderfälle prüfen einzelne Regeln, etwa Schutz vor Doppelversand, Archivierung und Wiederherstellung, Aktenwechsel und Aufgabenübergabe. Ein realer Ausfall, externe Zustellung, rechtliche Stornierung und Lasttests sind nicht erprobt.</p><p><a href="test-cockpit.html" target="_blank" rel="noopener">Oberflächentest wiederholen</a></p></details>'+
 this.actions('issue','release')+block('Fehler und Testberichte',this.entries('issue','release'))+block('Abnahme nach Version',groups||empty)
 }
 crm(){
 const d=this.d,links=new Map(this.of('link').filter(x=>x.data.state!=='Verworfen').map(x=>[x.job,x.data.target]))
 const root=id=>{let seen=new Set();while(links.has(id)&&!seen.has(id)){seen.add(id);id=links.get(id)}return id}
 let groups=new Map(),index=new Map()
 for(let j of this.jobs){
 let id=root(j.id),c=d.contacts.find(x=>x.job===j.id)||{}
 if(!groups.has(id))groups.set(id,[])
 groups.get(id).push({j,c})
 for(let key of [c.email?.trim().toLowerCase(),c.phone?.replace(/\D/g,'')].filter(k=>k&&k.length>=6)){if(!index.has(key))index.set(key,new Set());index.get(key).add(id)}
 }
 this.rows=[['Kunde','Akte','Region','Testzahlungen Cent']]
 let output=each([...groups],([id,group])=>{
 let title=group.find(x=>x.j.id===id)?.c.name||group[0].c.name||'Ohne Kontaktdaten'
 if(!group.some(({c,j})=>this.hits(c.name,c.email,c.phone,label(j),j.client)))return ''
 let duplicate=[...index.values()].some(s=>s.has(id)&&s.size>1)
 let total=0,body=each(group,({j,c})=>{let paid=gwGross(d.hub.bills.filter(b=>b.job===j.id),b=>b.paid);total+=paid;this.rows.push([title,label(j),j.region,paid])
 let permission=this.of('consent').filter(x=>x.job===j.id).map(x=>x.data.channel+' · '+x.data.state)
 return row(label(j),[c.name,c.email,c.phone,...permission].filter(Boolean).join(' · '),open(j.id)+btn('privacy','Löschung prüfen',j.id)+btn('extract','Kundenauszug',j.id)+btn('record','Interne Akte',j.id))})
 return '<details><summary>'+E(title)+' · '+group.length+' Akten · '+money(total)+(duplicate?tag('Dublettenhinweis','red'):'')+'</summary>'+body+'</details>'})
 return this.actions('contact','link','consent')+'<p>Verknüpfungen gruppieren Testakten ohne Originaldaten zu überschreiben. Der Kundenauszug enthält Kontakt, Anfrage, Kontaktstatus und Testzahlung je Akte. Interne Akten bleiben vertraulich.</p>'+block('Kunden und Testzahlungen',output||empty)+block('Ansprechpartner und Verknüpfungen',this.entries('contact','link','consent'))
 }
 cases(){
 let tasks=this.d.tasks.filter(t=>this.hits(t.title,label(this.job(t.job))))
 this.rows=[['Akte','Aufgabe','Fälligkeit'],...tasks.map(t=>[label(this.job(t.job)),t.title,t.due])]
 return block('Kundenportal · Angebote und Termine',btn('proposals','Vorschläge laden')+(this.proposals?proposalForm(this.proposals,this.jobs,this.proposalJob):''))+this.actions('incident','dependency')+block('Sonderfälle und Abhängigkeiten',this.entries('incident','dependency'))+
 block('Offene Pflichtaufgaben',each(tasks,t=>row(t.title,label(this.job(t.job)),tag(t.due||'Ohne Frist',t.due&&t.due<today()?'red':'')+open(t.job)))||empty)+
 block('Auftragsberichte',each(this.jobs.filter(j=>this.hits(label(j))),j=>row(label(j),j.next_action||j.stage,btn('record','Akte als JSON',j.id)+open(j.id)))||empty)
 }
 team(){
 let d=this.d,people=d.members.map(m=>{
 let cap=this.of('capacity').find(x=>x.data.person===m.uid&&x.data.state!=='Verworfen')?.data.slots
 let away=this.of('absence').some(x=>x.data.person===m.uid&&active(x)&&x.data.date<=today()&&x.data.due>=today())
 return {...m,away,cap,free:m.active&&m.released&&!away&&cap?Math.max(0,+cap-m.assigned):0}
 })
 this.rows=[['Mitarbeiter','Team','Funktion','Zuweisungen','Kapazität','Frei'],...people.map(m=>[m.name,m.team,m.position,m.assigned,m.cap,m.free])]
 let seen=new Set()
 const branch=m=>{if(seen.has(m.uid))return '';seen.add(m.uid)
 return '<div style="border-left:3px solid #148179;padding-left:12px">'+row(m.name,[m.department,m.team,m.position,m.assigned+' Phasenzuweisungen',((d.metrics?.hours||[]).find(x=>x.uid===m.uid)?.minutes||0)+' Min. im Monat',m.cap?'Kapazität '+m.cap:'Kapazität offen'].filter(Boolean).join(' · '),tag(!m.active?'Gesperrt':!m.released?'Freigabe fehlt':m.away?'Abwesend':m.free+' frei',m.free?'green':'')+(m.expires?tag('Nachweis '+m.expires,m.expires<=today()?'red':''):''))+each(people.filter(x=>x.boss===m.uid),branch)+'</div>'}
 let best=people.filter(x=>x.free&&x.position==='Auftragsmanagement').sort((a,b)=>b.free-a.free)[0]
 return this.actions('capacity','absence','training')+opButton('Team & Freigaben','erp_app','r26_team',true)+block('Berichtswege', (each(people.filter(m=>!people.some(x=>x.uid===m.boss)),branch)+each(people,branch))||empty)+block('Berechtigungen prüfen',each(people,m=>{let alerts=gwRisks(m,d.metrics?.checks?.find(x=>x.uid===m.uid));return alerts.length?row(m.name,alerts.join(' · ')):''})||empty)+block('Disposition',row(this.jobs.filter(j=>!j.assignee&&j.stage!=='done').length+' Akten ohne Gesamtzuweisung',best?'Vorschlag nach freier Kapazität · '+best.name+' · Einzelfallrechte vor Zuweisung prüfen':'Keine freigegebene Kapazität im Auftragsmanagement'))+block('Planung',this.entries('capacity','absence','training'))
 }
 partners(){
 let profiles=this.of('partner').filter(x=>x.data.state!=='Verworfen')
 let rows=this.d.partners.map(p=>{let rating=profiles.find(x=>x.data.partner===p.id)?.data
 const hold=this.of('branch40').some(x=>x.data.partner===p.id&&progress40(x)&&(x.data.topic==='Reklamation'||x.data.due<today()&&['Versicherung','Zertifikat'].includes(x.data.topic)))
 if(hold)rating={...rating,blocked:'Ja'}
 return {...p,rating,...gwMatch({...p,rating},this.region||'',this.trade||'',today())}}).filter(p=>this.hits(p.name,p.rating?.trades,p.website)).sort((a,b)=>Number(b.ok)-Number(a.ok)||b.score-a.score)
 this.rows=[['Betrieb','Gewerke','Region','Geeignet','Punkte'],...rows.map(p=>[p.name,p.rating?.trades,p.rating?.region,p.ok?'Ja':'Prüfen',p.ok?p.score:''])]
 return this.actions('partner')+block('Betriebe vergleichen','<form data-type="match">'+grid(input('trade','Gewerk','text',this.trade)+input('region','Ort','text',this.region))+'<button>Bewerten</button></form><p>Offene Reklamationen und überfällige Versicherungs- oder Zertifikatsprüfungen sperren Empfehlungen. Nur mit bestätigter Eignung, gültigem Nachweis, passendem Gewerk und freier Kapazität. Punkte für Gewerke, Kapazität, Zuverlässigkeit, Ort, Preis, Zufriedenheit und Zusammenarbeit.</p>'+each(rows,p=>row(p.name,[p.rating?.trades,p.rating?.region,p.uses+' gemeinsame Akten'].filter(Boolean).join(' · '),p.ok?tag(p.score+' / 100','green'):tag('Keine Empfehlung')) ) )+
 block('Angebotshistorie',each(this.d.offers.filter(o=>this.hits(o.name,o.reference)),o=>row(o.name+' · '+o.reference,o.description+' · '+o.received_on,tag(money(o.amount)+' · '+o.basis)+(o.valid_until&&o.valid_until<today()?tag('Abgelaufen','red'):'')+open(o.job)))||empty)+block('Eignungsprofile',this.entries('partner'))
 }
 market(){
 const d=this.d,m={ads:[],costs:[],leads:[],channels:[],...d.marketing},ads=m.ads.filter(a=>this.hits(a.name,a.trade,a.region)),month=today().slice(0,7)
 const spend=gwGross(m.costs.filter(c=>c.date?.startsWith(month)),c=>Math.round(+c.amount*100))
 let left=Math.round((m.config?.[0]?.budget??500)*100)-spend
 this.rows=[['Anzeige','Kanal','Kosten Cent','Zugeordnete Akten','Aufträge','Testzahlungen Cent','Differenz Cent']]
 const items=each(gwCampaigns(d).filter(a=>ads.some(x=>x.id===a.id)),a=>{
 let channel=m.channels.find(c=>c.id===a.channel)?.name
 this.rows.push([a.name,channel,a.cost,a.count,a.wins,a.paid,a.net])
 return row(a.name,channel+' · '+a.count+' Akten · '+a.wins+' Aufträge · '+(100*a.rate).toFixed(1)+' % · Kosten '+money(a.cost)+' · Testzahlungen '+money(a.paid),tag(money(a.net),a.net>=0?'green':'red')+tag(a.status)+(a.end?tag('Ende '+a.end,a.end<=today()?'red':''):'')+tag(a.count<10?'Zu wenig Daten':a.net<0?'Kosten prüfen':'Vergleich vertiefen'))
 })
 return grid(tile('Budgetrest · '+month,money(left),left<0?'Kosten überprüfen':'Nach erfassten Ausgaben')+tile('Offene Informationen',gwGross(d.sources,x=>x.available),'Datenbank · vor öffentlichen Filtern'))+
 opButton('Marketing öffnen','erp_app','erp_marketing',true)+block('Anzeigen · gesamte Laufzeit',items||empty)+block('Öffentliche Informationen nach Land',each(d.metrics?.regions||[],x=>tag(x.country+' · '+x.total))+'<p>Mehrfachzuordnung möglich. Ohne Quellenlink · '+E(d.metrics?.unlinked)+'</p>')+block('Quellen und Fristen',each(d.sources,s=>row(s.source,s.available+' offen und nicht abgelaufen · '+s.expired+' Frist überschritten',tag(s.last_update?.slice(0,10)||'Keine Aktualisierung')))+this.actions('source')+this.entries('source'))
 }
 docs(){
 let docs=this.d.docs.filter(x=>this.hits(x.filename,x.category,label(this.job(x.job)))),seen=new Set(),dupes=0
 this.rows=[['Datei','Akte','Kategorie','Bytes','Status'],...docs.map(x=>[x.filename,label(this.job(x.job)),x.category,x.size,x.state])]
 let files=each(docs,x=>{let dup=seen.has(x.sha256);if(dup)dupes++;seen.add(x.sha256)
 return row(x.filename,label(this.job(x.job))+' · '+x.category+' · '+Math.ceil(x.size/1024)+' KiB',tag(x.state)+(dup?tag('Gleicher Inhalt'):'')+open(x.job))})
 return grid(tile('Aktenanlagen',(gwGross(docs,x=>x.size)/1048576).toFixed(2)+' MiB')+tile('Gleicher Inhalt',dupes,'Keine automatische Löschung'))+this.actions('document')+
 block('Volltextsuche','<form data-type="fulltext">'+input('query','Dokumentversionen und Post','search','',true,'minlength="2" maxlength="120"')+'<button>Text suchen</button></form><section data-snippets></section>')+
 block('Aktuelle Dokumentversionen',each((this.d.metrics?.versions||[]).filter(x=>this.hits(x.title,x.kind)),x=>row(x.title,x.kind+' · '+x.state+' · '+x.versions+' Fassungen',btn('versions','Verlauf',x.doc)+open(x.job)))||empty)+
 block('Portal und Prüfungen',this.entries('customer','document'))+
 block('Postverlauf',each(this.d.post.filter(x=>this.hits(x.subject,x.state)),x=>row(x.subject,label(this.job(x.job)),tag(x.state)+open(x.job)))||empty)+block('Dateien',files||empty)
 }
 money(){
 const d=this.d,bank=this.of('bank').filter(active),matches=gwReconcile(bank,d.hub.bills),expenses=this.of('ledger').filter(x=>x.data.state!=='Verworfen')
 const invoiced=new Set(d.hub.bills.map(b=>b.job)),ongoing=new Set(this.jobs.filter(j=>j.stage!=='done').map(j=>j.id))
 let fees=(d.metrics?.fees||[]).filter(f=>!invoiced.has(f.job)&&ongoing.has(f.job))
 let outstanding=0,late=0,expected=0,end=new Date(Date.parse(today())+30*86400000).toISOString().slice(0,10)
 this.rows=[['Testrechnung','Fällig','Brutto Cent','Bezahlt Cent','Rest Cent']]
 let bills=each(d.hub.bills.filter(b=>this.hits(b.num,label(this.job(b.job)))),b=>{
 let rest=+b.gross-b.paid
 outstanding+=rest
 if(b.due<today()&&rest>0)late+=rest
 if(b.due>=today()&&b.due<=end)expected+=rest
 this.rows.push([b.num,b.due,b.gross,b.paid,rest])
 return row(b.num,label(this.job(b.job))+' · fällig '+b.due,tag(money(rest)+' offen')+(rest>0&&b.due<today()?tag('Mahnung prüfen','red'):'')+open(b.job))})
 let outgoing=gwGross(expenses.filter(x=>x.data.date>=today()&&x.data.date<=end),x=>x.data.cents)
 return this.actions('ledger','bank')+grid(tile('Offene Vergütungspläne',money(gwGross(fees,f=>f.cents)),'Ohne verknüpfte Testrechnung · kein gesicherter Umsatz')+tile('Offene Testforderungen',money(outstanding))+tile('Überfällig',money(late))+tile('30 Tage · erwartete Differenz',money(expected-outgoing),'Fällige Beträge ab heute abzüglich geplanter Ausgaben'))+
 block('Testrechnungen',bills||empty)+block('Zahlungen lokal prüfen','<p>CSV mit Datum, Rechnungsnummer und Eurobetrag. Nur Testdaten. Die Datei bleibt im Browser. Es wird nichts verbucht.</p><form data-type="cash">'+input('cashfile','CSV auswählen · bis 256 KiB','file','',true,'accept=".csv,text/csv"')+'<button>Abgleich starten</button>'+btn('template','CSV-Muster')+'</form><section data-cash></section>')+
 block('Zahlungsabgleich · keine Buchung',each(bank,(x,i)=>row(x.data.reference,money(x.data.cents),matches[i]?tag('Eindeutiger Vorschlag','green')+open(matches[i].job):tag('Manuell prüfen')))||empty)+block('Ausgaben und Abgleichprotokolle',this.entries('ledger','bank'))
 }
 risk(){
 let s=this.d.system,checks=[['Mitarbeiter aktiv',s.people],['Einladungen angenommen',s.accepted],['Zoho-Importe',s.imported],['Zustellungen mit Status delivered',s.delivered],['Backup-Nachweise',s.backups.length]]
 this.rows=[['Indikator','Anzahl'],...checks]
 return grid(tile('Datenbank',(s.bytes/1048576).toFixed(1)+' MiB','Gesamte Datenbank laut PostgreSQL')+tile('Systemkosten pro Monat',money(gwGross(this.of('service').filter(active),x=>x.data.cents)),'Manuell gepflegt'))+block('Betriebsprüfung',each(checks,([k,v])=>row(k,'',tag(v||'Kein Nachweis',v?'green':'red')))+each(s.backups,x=>row(x.kind,x.last_check)))+this.actions('service','security')+block('Anbindungen und Betriebsnachweise',this.entries('service','security'))
 }
 editor(k,r,goal){
 let v=r?.data||{},form='',job=r?.job||'',buttons='<button type="submit">Speichern</button>'+btn('close','Abbrechen')
 const add=(n,t,type='text',req=true,extra='')=>{form+=input(n,t,type,v[n],req,extra)}
 if(['contact','consent','incident','link','dependency','document'].includes(k))form+=input('job','Testakte',select(this.jobs.map(j=>[j.id,label(j)])),job,true,r?'disabled':'')
 if(k==='goal'){add('due','Prüffrist','date',false);form+=input('title','Abnahmepunkt','text',goal.name,true,'readonly')+input('key','Kennung','text',goal.key,true,'readonly');add('proof','Testnachweis / Referenz','text',false)}
 else if(k==='customer'){form+='<p>'+E(v.topic)+' · '+E(v.title)+'</p><p>'+E(v.note)+'</p>';add('reply','Antwort im Testportal','area')}
 else add('title','Bezeichnung','text',true,'maxlength="150"')
 if(k==='issue')add('priority','Priorität',['Kritisch','Hoch','Normal','Niedrig'])
 if(k==='incident'){add('topic','Auslöser',Object.keys(gwReasons));form+='<p data-guide>'+E(gwReasons[v.topic||'Kunde antwortet nicht'])+'</p>'}
 if(k==='link'||k==='dependency')add('target',k==='link'?'Zentrale Kundenakte':'Vorgänger',select(this.jobs.map(j=>[j.id,label(j)])))
 if(k==='contact'){add('contact','Kontaktweg und Adresse');add('category','Kundengruppe',['Privat','Gewerbe','Verwaltung','Sonstige'])}
 if(k==='consent')add('channel','Kanal',['Telefon','E-Mail','Post','Messenger','Portal'])
 if(k==='capacity'||k==='absence'||k==='training')add('person','Mitarbeiter',select(this.d.members.map(m=>[m.uid,m.name])))
 if(k==='capacity')add('slots','Maximale Phasenzuweisungen','number',true,'min="0" max="999"')
 if(k==='absence')add('date','Von','date')
 if(k==='partner'){
 add('partner','Betrieb',select(this.d.partners.map(p=>[p.id,p.name])))
 add('trades','Gewerke, kommagetrennt');add('region','Ort');add('slots','Freie Plätze','number',true,'min="0" max="999"')
 add('verified','Voraussetzungen geprüft',['Nein','Ja']);add('blocked','Gesperrt',['Nein','Ja']);add('expires','Nachweise gültig bis','date')
 for(let [n,t] of [['reliability','Zuverlässigkeit'],['price','Preis-Leistung'],['satisfaction','Zufriedenheit']])add(n,t,['1','2','3','4','5'])
 }
 if(['bank','ledger','service'].includes(k)){add('date','Datum','date');add('cents','Betrag in Cent','number',true,'min="1" max="99999999999"');add('reference',k==='bank'?'Testrechnungsnummer':'Referenz')}
 if(['incident','contact','issue','security','training','absence','dependency','document','source'].includes(k))add('due',k==='absence'?'Bis einschließlich':'Frist','date',k!=='contact')
 form+=input('state','Status',k==='goal'?states:k==='consent'?['Ungeklärt','Widerspruch','Erteilt','Widerrufen']:k==='customer'?['Offen','Erledigt']:['Offen','In Arbeit','Erledigt','Verworfen'],v.state||(k==='goal'?gwMilestone(goal.key):''))
 if(k!=='customer')add('note',k==='consent'?'Quelle, Zweck und Zeitpunkt':'Begründung / Ergebnis','area')
 this.querySelector('[data-editor]').innerHTML=block(names[k]||'Portalantwort','<form data-type="'+k+'" data-id="'+E(r?.item)+'">'+grid(form)+buttons+'</form>')
 this.querySelector('[data-editor]').scrollIntoView({block:'start'})
 }
 async save(f){
 let k=f.dataset.type,d=Object.fromEntries(new FormData(f)),r=this.records.find(x=>x.item===f.dataset.id)
 if(k==='create40'||k==='finish40')return save40(this,f,d)
 if(k==='publish'){
 if(d.summary.trim().length>500)throw Error('Beschreibung auf 500 Zeichen kürzen.')
 if(!confirm('Vorschlag für diese Testakte freigeben?'))return
 await choice('publish',d);this.proposalJob=d.job;await this.act('proposals');return}
 if(k==='cash'){
 const panel=this.querySelector('[data-cash]');panel.innerHTML='';this.preview=null
 if(d.cashfile.size>262144)throw Error('Datei größer als 256 KiB.')
 const list=gwCashFile(await d.cashfile.text(),this.d.hub.bills,this.of('bank').filter(active))
 if(!panel.isConnected)return
 this.preview=[['Datum','Referenz','Betrag Cent','Offen Cent','Prüfergebnis'],...list.map(x=>[x.date,x.reference,x.cents,x.rest,x.result])]
 panel.innerHTML='<p>'+list.length+' Buchungen · '+list.filter(x=>x.result==='Eindeutiger Vorschlag').length+' eindeutige Vorschläge</p>'+btn('cashout','Prüfliste Excel')+btn('cashclear','Vorschau entfernen')+each(list,x=>row(x.reference+' · '+money(x.cents),x.date+' · '+x.result,x.job?open(x.job):''))
 f.reset();return}
 if(k==='fulltext'){
 let hits=await insights('search',{query:d.query})
 this.querySelector('[data-snippets]').innerHTML=each(hits,x=>row(x.kind+' · '+x.title,x.excerpt,(x.doc?btn('versions','Fassungen',x.doc):'')+open(x.job)))||empty
 return}
 if(k==='ask'){this.ask=d.ask;this.querySelector('[data-answer]').innerHTML=each(gwAdvice(this.d,d.ask,today()),x=>row(x.title,x.text,x.job?open(x.job):''))||'Keine Treffer. Stichwörter · Aufgaben, Rechnungen, Team, Angebote, Post, Dokumente, SOS.';return}
 if(k==='match'){this.trade=d.trade;this.region=d.region;this.list();return}
 let job=r?.job||d.job||null;delete d.job
 if(k==='link'&&d.state!=='Verworfen'){
 const show=id=>{let c=this.d.contacts.find(x=>x.job===id)||{};return [label(this.job(id)),c.name,c.email,c.phone].filter(Boolean).join(' · ')}
 if(job===d.target)throw Error('Zwei unterschiedliche Akten auswählen.')
 if(!confirm('Identität geprüft?\nVon '+show(job)+'\nZu '+show(d.target)+'\nBeide Originalakten bleiben erhalten.'))return}
 if(k==='customer'){d.title=r.data.title;d.note=r.data.note}
 await api('save',{kind:k,item:r?.item,ver:r?.ver||0,job,data:d})
 await this.load('Eintrag gespeichert. Die vorherige Version bleibt im Verlauf.')
 }
 async act(a,id){
 if(a.endsWith('40'))return action40(this,a,id)
 if(a==='revoke'){let x=this.proposals.rows.find(x=>x.id===id);if(!confirm('Vorschlag zurückziehen?'))return
 await choice('cancel',{job:x.job,id});this.proposalJob=x.job;return this.act('proposals')}
 if(a==='proposals'){this.proposals=await choice('admin');if(this.isConnected&&this.page==='cases')this.list();return}
 if(a==='sort'){this.sorting=!this.sorting;if(!this.sorting){try{localStorage.setItem('gw30-layout',JSON.stringify(this.order))}catch{throw Error('Layout nur für diese Ansicht verfügbar.')}}this.draw(this.sorting?'Karten verschieben':'Layout auf diesem Gerät gespeichert.')}
 if(a==='left'||a==='right'){
 let i=this.order.indexOf(id),j=i+(a==='left'?-1:1)
 if(i>=0&&j>=0&&j<this.order.length){this.layout=this.order.slice();this.layout.splice(j,0,...this.layout.splice(i,1));this.list()}}
 if(a==='report'){
 let body=this.rows.map(r=>r.join('   |   ')).join('\n')+'\n\nVergleich mit vollständigem Vorzeitraum. Monatswert nach Tagesdurchschnitt. Provision separat für offene Pläne ohne Rechnung.\n'+this.alerts.map(x=>x.slice(0,2).join(' - ')).join('\n')
 save29(new Blob([gwDraftPdf([{title:'Unternehmenssteuerung · Testdaten · '+today()+' · '+this.unit,body,revision:1}])],{type:'application/pdf'}),'Gewerkora-'+today()+'.pdf')}
 if(a==='privacy'){
 if(this.querySelector('[data-editor] form')&&!confirm('Eingaben verwerfen?'))return
 this.editor('security')
 const f=this.querySelector('[data-editor] form')
 f.elements.title.value='Löschprüfung · '+id
 f.elements.note.placeholder='Identität, betroffene Daten, Aufbewahrung, Entscheidung und Nachweis. Keine automatische Löschung. Verlauf unter Betrieb.'
 f.elements.note.focus()}
 if(a==='extract')save29(new Blob([JSON.stringify(gwCustomerExtract(this.d,id),null,2)],{type:'application/json'}),'Kundenauszug-'+id+'.json')

 let r=this.records.find(x=>x.item===id)
 if(['tab','reload','unit','new','goal','edit','history','versions','close'].includes(a)&&this.querySelector('[data-editor] form')&&!confirm('Eingaben verwerfen?'))return
 if(a==='tab'){this.preview=null;this.page=id;this.q='';this.criteria='';this.draw()}
 if(a==='unit'){this.unit=id;this.draw()}
 if(a==='reload'){this.proposals=null;this.preview=null;await this.load()}
 if(a==='close')this.querySelector('[data-editor]').innerHTML=''
 if(a==='goal')this.editor('goal',this.goals.get(id),planGW.flatMap(g=>g.items).find(x=>x.key===id))
 if(a==='new')this.editor(id)
 if(a==='edit')this.editor(r.kind,r)
 if(a==='versions'){
 let versions=await insights('history',{doc:id}),panel=this.querySelector('[data-editor]')
 panel.innerHTML=block('Letzte 25 Fassungen',each(versions,v=>'<details><summary>'+E(v.title+' · '+v.state+' · '+v.created_at.slice(0,10))+'</summary><p style="white-space:pre-wrap">'+E(v.body)+'</p></details>')+btn('close','Schließen'))
 panel.scrollIntoView()
 }
 if(a==='history'){let history=await api('history',{item:id});let panel=this.querySelector('[data-editor]');panel.innerHTML=block('Änderungsverlauf',each(history,h=>row('Version '+h.ver+' · '+new Date(h.created).toLocaleString('de-DE'),JSON.stringify(h.data)))+btn('close','Schließen'));panel.scrollIntoView()}
 if(a==='record'){
 if(!confirm('Diese Testakte mit vertraulichen Daten als JSON auf diesem Gerät speichern?'))return
 const report=await api('case',{job:id})
 save29(new Blob([JSON.stringify({report,records:this.records.filter(x=>x.job===id),files:this.d.docs.filter(x=>x.job===id)},null,2)],{type:'application/json'}),'Gewerkora-'+id+'.json')
 }
 if(a==='template')save29(new Blob(['Datum;Referenz;Betrag\r\n'+today()+';TEST-001;350,00\r\n'],{type:'text/csv;charset=utf-8'}),'Gewerkora-Muster.csv')
 if(a==='cashclear'){this.preview=null;this.querySelector('[data-cash]').innerHTML=''}
 if(a==='cashout'&&this.preview)save29(gwWorkbook(this.preview),'Gewerkora-Abgleich.xlsx')
 if(a==='excel')save29(gwWorkbook(this.rows),'Gewerkora-'+this.page+'.xlsx')
 if(a==='export')save29(new Blob([gwCSV(this.rows)],{type:'text/csv;charset=utf-8'}),'Gewerkora-'+this.page+'.csv')
 if(a==='print')window.print()
 }
}
customElements.define('gw-cockpit',Cockpit)
const choice=(p_op,p_data={})=>rpc29('gw_choice30',{p_op,p_data})
const offerText=o=>money(o.amount)+' '+({gross:'brutto',net:'netto'}[o.basis]||o.basis)
function choiceRows(rows,admin){
 return each(rows,x=>{
 let d=x.detail,answer=x.answer||(x.until_day<today()?'Abgelaufen':'')
 let actions=answer?status(answer):admin?btn('revoke','Zurückziehen',x.id):each(['Zustimmung','Absage','Änderungswunsch'],v=>'<button type="button" data-choice="'+E(x.id)+'" value="'+v+'">'+v+'</button>')
 return row(x.kind+' · '+d.title+(d.amount?' · '+offerText(d):''),d.summary+' · Antwort bis '+x.until_day,actions)
 })||'<p>Keine Vorschläge für diese Akte.</p>'
}
function proposalForm(data,jobs,id){
 const eligible=jobs.filter(j=>data.jobs.includes(j.id))
 if(!eligible.length)return '<p>Keine passende Akte eines Testkunden.</p>'
 const job=eligible.find(j=>j.id===id)?.id||eligible[0].id
 const offers=data.offers.filter(o=>o.job===job)
 const publish=(kind,fields)=>'<details><summary>'+kind+' vorschlagen</summary><form data-type="publish"><input type="hidden" name="job" value="'+E(job)+'"><input type="hidden" name="kind" value="'+kind+'">'+fields+input('summary','Freigegebene Beschreibung für den Testkunden','area','',true,'minlength="5"')+'<button>Im Testportal bereitstellen</button></form></details>'
 return '<p>Nur im Testportal sichtbar. Keine E-Mail und kein Vertrag. Antworten erzeugen eine Prüfaufgabe.</p>'+input('proposalJob','Kundenakte',eligible.map(j=>[j.id,label(j)]),job)+choiceRows(data.rows.filter(x=>x.job===job),true)+
 publish('Termin',grid(input('day','Tag ab morgen','date')+input('time','Uhrzeit in Berlin','time')))+
 (offers.length?publish('Angebot',input('offer','Referenz, Preis und Frist',offers.map(o=>[o.id,o.reference+' · '+offerText(o)+' · '+o.until]))):'<p>Kein gültiges Fachbetriebsangebot erfasst.</p>')
}
const suite40=(p_op,p_data={})=>rpc29('gw_suite40',{p_op,p_data})
const flows40={
 part40:['cases','Teilauftrag','Leistungsumfang und Abnahmekriterien'],
 change40:['cases','Nachtrag','Auswirkung auf Leistung und Termin. Nur Testdaten für die zweite Person.'],
 quality40:['cases','Abweichung','Ursache, Abhilfe und geforderter Nachweis'],
 staff40:['team','Personalvorgang','Zugriffe und Übergabe prüfen. Änderungen separat in Benutzer & Rechte speichern.'],
 learn40:['team','Lernpfad','Lernziel, Übung und erforderlicher Nachweis'],
 branch40:['partners','Standort & Prüfung','Ansprechpartner und Spezialisierung. Versicherungsfrist als Prüftermin verwenden.'],
 watch40:['market','Suchauftrag','Suchziel und Kriterien für die Quellenprüfung'],
 campaign40:['market','A/B-Test planen','Hypothese und Erfolgskriterium. Das Testbudget wird nicht gebucht.'],
 file40:['docs','Dateiprüfung','Prüfgrund, Aufbewahrung und Referenz. Kein automatischer Dateiscan.'],
 call40:['docs','Gesprächsnotiz','Gesprächsergebnis und nächste Schritte. Keine Kontaktfreigabe.'],
 expense40:['money','Eingangsrechnung','Testbeleg und Kostenart. Beim Abschluss Zahlungsnachweis dokumentieren.'],
 drill40:['risk','Betriebsprüfung','Prüfumfang und Ziel. Nur Testdaten und keine Zugangsdaten erfassen.']
}
const countries40={DEU:'Deutschland',AUT:'Österreich',CHE:'Schweiz',FRA:'Frankreich',NLD:'Niederlande',BEL:'Belgien',LUX:'Luxemburg',POL:'Polen',CZE:'Tschechien',DNK:'Dänemark'}
const linked40=['part40','change40','quality40','call40','file40']
const amounts40=['part40','change40','campaign40','expense40']
const progress40=r=>r.data.state==='Offen'
const badges40=r=>tag(progress40(r)&&r.data.due<today()?'Überfällig':r.data.state,progress40(r)?r.data.due<today()?'red':'':r.data.state==='Erledigt'||r.data.state==='Freigegeben'?'green':'red')
function editor40(c,k){
 if(k==='campaign40'&&(c.d.marketing?.ads||[]).length<2)return block('A/B-Test planen','Zuerst zwei Anzeigen im Marketingbereich anlegen und anschließend aktualisieren.')
 const d=c.d,fields=[],add=(...args)=>fields.push(input(...args)),choice=(key,title,values)=>add(key,title,select(values))
 if(linked40.includes(k)&&k!=='file40'||k==='expense40')add('job','Auftragsakte',select(c.jobs.map(j=>[j.id,label(j)])),'',k!=='expense40')
 if(k==='file40')choice('file','Datei und Akte',d.docs.map(x=>[x.id,x.filename+' · '+label(c.job(x.job))]))
 if(['staff40','learn40','change40'].includes(k))choice('person',k==='change40'?'Zweite Person · Finanzrecht und Schritte 1 und 32':'Mitarbeiter',d.members.map(m=>[m.uid,m.name+' · '+m.position]))
 const topics={
 part40:['Vorbereitung','Ausführung','Abnahme'],quality40:Object.keys(gwReasons),staff40:['Eintritt','Rollenwechsel','Vertretung','Austritt','Dokumentenfrist'],
 learn40:['Einarbeitung','Kundenservice','Auftragsakte','Angebotsvergleich','Finanzen','Datenschutz','Nachschulung','Offene Frage'],
 branch40:['Niederlassung','Versicherung','Zertifikat','Reklamation'],
 file40:['Zuordnung','Freigabe prüfen','Aufbewahrung','Archivierung','Löschung prüfen'],
 call40:['Eingehend','Rückruf erbeten','Beschwerde','Widerspruch dokumentieren'],
 drill40:['Datensicherung','Wiederherstellung','Sicherheitsvorfall','Datenlöschung','Lasttest','Fehleranalyse']}
 if(topics[k])choice('topic','Anlass',topics[k])
 if(k==='staff40')add('handover','Übergabe an',select(d.members.map(m=>[m.uid,m.name])),'',false)
 if(k==='branch40'){
 choice('partner','Fachbetrieb',d.partners.map(p=>[p.id,p.name]))
 add('region','Standort');add('reference','Versicherung oder Nachweis')}
 if(k==='watch40'){
 choice('country','Land',Object.entries(countries40));add('term','Suchwort in Titel oder Ort','text','',true,'minlength="2" maxlength="80"')
 add('km','Umkreis in km · optional','number','',false,'min="1" max="500"')
 add('lat','Breitengrad','number','',false,'step="any" min="-90" max="90"')
 add('lon','Längengrad','number','',false,'step="any" min="-180" max="180"')}
 if(k==='campaign40')for(const v of ['A','B'])choice('ad'+v,'Anzeige '+v,(d.marketing?.ads||[]).map(x=>[x.id,x.name]))
 if(k==='expense40')add('reference','Lieferant und Belegnummer')
 if(amounts40.includes(k))add('cents',k==='campaign40'?'Geplantes Testbudget in Cent':k==='change40'?'Änderung brutto in Cent · auch negativ':'Brutto in Cent','number','',true,k==='change40'?'step="1"':'min="0"')
 add('title','Bezeichnung','text','',true,'minlength="2" maxlength="120"')
 add('due',k==='expense40'?'Fälligkeit':'Prüffrist','date')
 add('note',flows40[k][2],'area','',true,'minlength="4"')
 return block(flows40[k][1],'<form data-type="create40" data-kind="'+k+'">'+grid(fields.join(''))+'<button>Speichern</button>'+btn('close','Abbrechen')+'</form>')
}
function list40(c){
 const kinds=Object.keys(flows40).filter(k=>flows40[k][0]===c.page)
 if(!kinds.length)return ''
 const rows=c.records.filter(x=>kinds.includes(x.kind)).sort((a,b)=>Number(progress40(b))-Number(progress40(a))||a.data.due.localeCompare(b.data.due))
 const pending=rows.filter(progress40)
 const content=each(rows,x=>{
 const v=x.data,k=x.kind,j=c.job(x.job),person=id=>c.d.members.find(m=>m.uid===id)?.name
 const details=[flows40[k][1],j&&label(j),v.topic,v.term,countries40[v.country],v.km&&v.km+' km',v.region,c.d.partners.find(p=>p.id===v.partner)?.name,person(v.person),person(v.handover),v.reference,c.d.docs.find(f=>f.id===v.file)?.filename,amounts40.includes(k)&&money(v.cents),v.due,v.note,v.submission&&'Eingereicht · '+v.submission,v.proof].filter(Boolean).join(' · ')
 if(!c.hits(v.title,details))return ''
 const tools=btn('history','Verlauf',x.item)+(j?open(x.job):'')+(k==='campaign40'?btn('compare40','Vergleich',x.item):'')+
 (progress40(x)?(k==='watch40'?btn('search40','Treffer',x.item):'')+btn('finish40',k==='change40'?'Zurückziehen':'Abschließen',x.item):'')
 return row(v.title,details,badges40(x)+tools)
 })
 return '<section class="suite40"><div class="w-bar">'+each(kinds,k=>btn('new40','+ '+flows40[k][1],k))+'</div>'+insight40(c)+(rows.length?'<details><summary>Prüfliste · '+pending.length+' offen · '+pending.filter(x=>x.data.due<today()).length+' überfällig</summary>'+content+'</details>':'')+'</section>'
}
async function action40(c,a,id){
 let panel=c.querySelector('[data-editor]'),r=c.records.find(x=>x.item===id)
 if(panel.querySelector('form')&&!confirm('Eingaben verwerfen?'))return
 let html=''
 if(a==='focus40'){
 c.page=flows40[r.kind][0];c.q=r.data.title;c.criteria='';c.draw()
 const list=c.querySelector('.suite40>details:last-child')
 if(list){list.open=true;list.scrollIntoView({block:'start'})}
 return}
 if(a==='new40')html=editor40(c,id)
 if(a==='finish40')html=block(r.data.title,'<form data-type="finish40" data-id="'+E(id)+'">'+input('state','Entscheidung',r.kind==='change40'?['Verworfen']:select(['Erledigt','Verworfen']))+input('proof',r.kind==='expense40'?'Zahlungsnachweis oder Verwerfungsgrund':'Ergebnis und Nachweis','area','',true,'minlength="5"')+'<button>Entscheidung speichern</button></form>')
 if(a==='search40'){
 const rows=await suite40('search',{item:id})
 html=block(r.data.title,'<p>Bis zu 100 offene Treffer mit HTTPS-Quelle. Gleiche Quelladressen werden zusammengefasst. Bei Umkreissuche nur mit Koordinaten. Markiert sind seit dem Speichern aktualisierte Einträge.</p>'+geo40(rows)+each(rows,x=>row((rows.indexOf(x)+1)+' · '+x.title,[x.region,x.deadline,x.distance!=null?Math.round(x.distance)+' km':''].filter(Boolean).join(' · '),(x.fresh?tag('Aktualisiert','green'):'')+(/^https:\/\//.test(x.source_url)?'<a rel="noopener noreferrer" target="_blank" href="'+E(x.source_url)+'">Quelle öffnen</a>':'')))||empty)
 if(!rows.length)html+=empty}
 if(a==='compare40')html=compare40(c,r.data)
 if(a==='health40'){
 const x=await suite40('health')
 html=block('Serverprüfung · '+new Date(x.time).toLocaleString('de-DE'),grid(tile('ERP-Tabellen',x.tables)+tile('Ohne Zeilenschutz',x.without_rls,'Zugriffsrechte separat prüfen')+tile('Direkte Tabellenrechte',x.direct,'Anonym oder angemeldet')+tile('Journalereignisse',x.journal)+tile('Datenbankverbindungen',x.sessions)+tile('Offene Quellenlinks',x.sources,'Deutschland und Nachbarländer · eindeutige URLs')))}
 if(a==='draft40')html=draft40(c)
 if(a==='export40'){
 const rows=[['Lieferant / Beleg','Brutto Cent','Fällig','Status','Akte'],...c.of('expense40').map(x=>[x.data.reference,x.data.cents,x.data.due,x.data.state,label(c.job(x.job))])]
 save29(gwWorkbook(rows),'Gewerkora-Eingangsrechnungen.xlsx');return}
 if(!panel.isConnected)return
 panel.innerHTML=html+btn('close','Schließen');panel.scrollIntoView({block:'start'})
}
async function save40(c,f,d){
 if(f.dataset.type==='create40'){
 const kind=f.dataset.kind,job=d.file?c.d.docs.find(x=>x.id===d.file)?.job:d.job
 delete d.job
 if(kind==='campaign40'&&d.adA===d.adB)throw Error('Zwei unterschiedliche Anzeigen wählen.')
 if(d.handover===d.person&&d.person)throw Error('Andere Person zur Übergabe auswählen.')
 if(d.km&&(!d.lat||!d.lon))throw Error('Für den Umkreis beide Koordinaten angeben.')
 await suite40('create',{kind,job:job||null,data:d})
 }else{
 const x=c.records.find(x=>x.item===f.dataset.id)
 await suite40('finish',{item:x.item,ver:x.ver,...d})}
 await c.load('Prüfliste gespeichert. Änderungen sind im Verlauf dokumentiert.')
}
function compare40(c,v){
 const ads=gwCampaigns(c.d),pair=[v.adA,v.adB].map(id=>ads.find(x=>String(x.id)===id))
 if(!pair.every(Boolean))return block('A/B-Vergleich','Anzeige fehlt.')
 const [a,b]=pair
 return block('A/B-Vergleich · bisherige Laufzeit',grid(each(pair,(x,i)=>tile((i?'B':'A')+' · '+x.name,(100*x.rate).toFixed(1)+' %',x.wins+' Aufträge aus '+x.count+' Akten · '+(x.wins?money(Math.round(x.cost/x.wins))+' je Auftrag':'Kosten '+money(x.cost)))))+
 '<p>'+E(Math.min(a.count,b.count)<10?'Unter zehn Akten pro Variante. Für eine Bewertung liegen zu wenige Daten vor.':'Differenz A minus B · '+((a.rate-b.rate)*100).toFixed(1)+' Prozentpunkte. Zielgruppen und Laufzeiten vor einer Entscheidung abgleichen.')+'</p><p>Beobachteter Vergleich ohne zufällige Zuweisung. Kein statistischer Wirksamkeitsnachweis.</p>')
}
function insight40(c){
 const d=c.d,day=today(),of=k=>c.of(k).filter(x=>x.data.state!=='Verworfen')
 if(c.page==='cases'){
 const delta=of('change40'),alerts=gwQuality40(d,day),causes=new Map()
 for(const x of [...of('quality40'),...of('incident')])causes.set(x.data.topic,(causes.get(x.data.topic)||0)+1)
 return grid(tile('Geplante Teilaufträge',money(gwGross(of('part40'),x=>x.data.cents)))+tile('Nachträge zur Prüfung',money(gwGross(delta.filter(progress40),x=>x.data.cents)))+tile('Freigegebene Änderung',money(gwGross(delta.filter(x=>x.data.state==='Freigegeben'),x=>x.data.cents)),'Testwerte · keine Buchung'))+
 '<details><summary>Qualität · '+alerts.length+' Hinweise</summary>'+each([...causes],([name,n])=>tag(name+' · '+n))+each(alerts.filter(x=>c.hits(x.reason,x.action)),x=>row(x.reason,x.action,x.job?open(x.job):''))+'</details>'}
 if(c.page==='team'){
 return '<details><summary>Rechte je Person und offene Übergaben</summary>'+each(d.members,m=>{
 const check=d.metrics?.checks?.find(x=>x.uid===m.uid),rights=check?.rights||[]
 return row(m.name,[m.position,check?.scope,'Direkt '+rights.filter(x=>x==='direct').length+' / 35',check?.finance==='true'?'Testfinanzen':'Keine Testfinanzen',check?.mail==='true'?'Postrecht':'Kein Postrecht',of('learn40').filter(x=>x.data.person===m.uid&&progress40(x)).length+' offene Lernziele',of('staff40').filter(x=>x.data.handover===m.uid&&progress40(x)).length+' Übergaben'].join(' · '),tag(m.active&&m.released&&m.passed?'Profil freigegeben':'Gesperrt oder unvollständig'))})+'<p>Die tatsächlichen Rechte hängen zusätzlich von Akte, Phase und gültigen Nachweisen ab.</p></details>'}
 if(c.page==='partners'){
 const rows=gwPrices40(d.offers)
 return '<details><summary>Entwicklung der Angebotswerte · '+rows.length+' Gruppen</summary><p>Gruppiert nach Firmenname und Preisbasis. Leistungsumfang und Namensgleichheit prüfen.</p>'+each(rows,x=>row(x.name+' · '+x.basis,money(x.first)+' bis '+money(x.last)+' · '+x.count+' Angebote',tag(x.change==null?'Prüfen':x.change+' %')))+'</details>'}
 if(c.page==='market'){
 const b=gwBudget40(d,day),suggest=b.left<=0?'Kein freies Monatsbudget.':!b.best?'Keine belastbare Empfehlung. Zuerst Anfragen und Kosten zuordnen.':'Bis '+money(b.proposal)+' für einen weiteren Test mit „'+b.best.name+'“ prüfen.'
 const dates=(d.marketing?.ads||[]).filter(x=>x.end).sort((a,b)=>a.end.localeCompare(b.end))
 return '<details><summary>Anzeigenkalender · '+dates.length+' Laufzeiten</summary>'+each(dates,x=>row(x.name,[x.start,x.end,x.status].filter(Boolean).join(' · '),tag(x.end<day?'Abgelaufen':x.end<=new Date(Date.parse(day)+7*86400000).toISOString().slice(0,10)?'Verlängerung prüfen':'Frist läuft',x.end<day?'red':'')))+'</details>'+row('Budgetempfehlung',suggest,btn('draft40','Textentwürfe'))+'<small>Höchstens 20 % des freien Monatsbudgets nach Abzug der Reserve. Grundlage sind mindestens zehn Akten, zwei Aufträge und positive Testzahlungen nach Werbekosten. Keine Buchung.</small>'}
 if(c.page==='docs'){
 const grouped=new Map()
 for(const f of d.docs){let g=grouped.get(f.job)||{size:0,seen:new Set(),duplicate:0};g.size+=Number(f.size);if(f.sha256&&g.seen.has(f.sha256))g.duplicate+=Number(f.size);g.seen.add(f.sha256);grouped.set(f.job,g)}
 return '<details><summary>Speicher je Akte und Klassifizierung · '+grouped.size+' Akten</summary>'+each([...grouped].sort((a,b)=>b[1].size-a[1].size),([id,g])=>row(label(c.job(id)),(g.size/1048576).toFixed(2)+' MiB · davon '+(g.duplicate/1048576).toFixed(2)+' MiB mit gleichem Inhalt',tag(g.size>10485760?'Über 10 MiB':'Im Rahmen',g.size>10485760?'red':'green')))+each(d.docs.filter(x=>c.hits(x.filename)),x=>row(x.filename,'Vorschlag nach Dateiname',tag(gwFile40(x.filename))))+'</details>'+
 '<details><summary>Kontakthinweise und Rückläufer</summary>'+each(c.of('consent').filter(x=>['Widerspruch','Widerrufen'].includes(x.data.state)),x=>row(label(c.job(x.job)),x.data.channel,tag(x.data.state,'red')))+each(d.post.filter(x=>/bounce|fail|reject|fehl|zurück/i.test(x.state)),x=>row(x.subject,x.state,open(x.job)))+'<p>Vor jedem Kontakt Kanal und Berechtigung prüfen. Gesprächsnotizen ändern keine Einwilligung.</p></details>'}
 if(c.page==='money'){
 const f=gwFinance40(d,day)
 return grid(tile('Eingangsrechnungen · 30 Tage',money(f.payments),'Davon überfällig '+money(f.overdue))+tile('Forderungen abzüglich Eingangsrechnungen',money(f.gap),'Bis in 30 Tagen einschließlich Rückständen · ohne sonstige Kosten'))+
 '<details><summary>Bruttodifferenz pro Akte</summary><p>Testrechnungen abzüglich zugeordneter Eingangsbelege. Keine steuerliche Auswertung. Eingangsbelege nicht zusätzlich als Betriebskosten erfassen.</p>'+each(f.byJob,x=>row(label(c.job(x.job)),money(x.gross)+' abzüglich '+money(x.cost),tag(money(x.gross-x.cost),x.gross<x.cost?'red':'green')))+'</details>'+btn('export40','Eingangsrechnungen · Excel')}
 if(c.page==='risk')return btn('health40','Serverstatus prüfen')+'<details><summary>Notfallplan und Wiederanlauf</summary><ol><li>Betroffene Funktion sperren, Zeitpunkt und letzte Änderung protokollieren.</li><li>Betroffene Akten und Nachweise sichern. Keine Wiederherstellung über laufende Daten.</li><li>In isolierter Umgebung Sicherung einspielen, Datensätze, Anhänge und Rollen prüfen.</li><li>Verlustzeit und Wiederanlaufdauer erfassen. Erst nach Freigabe den Betrieb aufnehmen.</li></ol></details>'
 return ''
}
function draft40(c){
 const ads=c.d.marketing?.ads||[]
 return block('Anzeigenentwürfe · lokale Vorlagen',each(ads.filter(x=>c.hits(x.name,x.trade,x.region)),x=>{
 const service=x.trade||'Ihr Projekt',place=x.region?' in '+x.region:''
 return row(x.name,'A · '+service+place+' geplant? Beschreiben Sie Umfang und Wunschtermin. Gewerkora unterstützt Sie bei der Suche nach einem Fachbetrieb.')+row('Variante B','Sie suchen Unterstützung für '+service+place+'? Senden Sie uns Ihre Projektanfrage mit Ort und Leistungsumfang. Wir prüfen die Vermittlungsmöglichkeiten.')})||empty)
}
function priority40(c){
 const day=today(),rows=c.records.filter(x=>flows40[x.kind]&&progress40(x)).sort((a,b)=>a.data.due.localeCompare(b.data.due))
 const late=rows.filter(x=>x.data.due<day).length,due=rows.filter(x=>x.data.due===day).length
 const tasks=each(rows.slice(0,8),x=>{
 const [key,name]=flows40[x.kind]
 return row(x.data.title,name+' · '+x.data.due,badges40(x)+btn('focus40',tabs[key],x.item))})
 return rows.length?block('Nächste Prüfungen',tag(late+' überfällig',late?'red':'green')+tag(due+' heute')+tag(rows.length+' insgesamt')+tasks+(rows.length>8?'<small>Die acht nächsten Termine. Alle Prüfungen stehen im jeweiligen Bereich.</small>':'')):''
}
function advisors40(c){
 const d=c.d,day=today(),openJobs=c.jobs.filter(j=>j.stage!=='done'),records=k=>c.of(k).filter(active)
 const alerts=gwQuality40(d,day),cash=gwFinance40(d,day),budget=gwBudget40(d,day)
 const blocked=new Set(c.of('consent').filter(x=>['Widerspruch','Widerrufen'].includes(x.data.state)).map(x=>x.job))
 const withOffer=new Set(d.offers.filter(x=>x.valid_until>=day).map(x=>x.job))
 const missing=openJobs.filter(j=>!withOffer.has(j.id))
 const unassigned=openJobs.filter(j=>!j.assignee)
 const service=records('customer'),training=records('learn40'),feedback=records('quality40')
 const rows=[
 ['Geschäftsführung','cases',unassigned.length+' offene Akten ohne Gesamtzuweisung','Verantwortung für die nächste Phase festlegen.',unassigned[0]?.id],
 ['Kundenservice','docs',service.length+' offene Portalvorgänge','Eingang und Frist prüfen. Antwort in der Akte dokumentieren.',service[0]?.job],
 ['Vertrieb','crm',openJobs.filter(j=>!j.ord&&!blocked.has(j.id)).length+' Anfragen ohne Auftragsnummer und ohne erfassten Widerspruch','Vor Kontakt den konkreten Kanal und Nachweis prüfen.'],
 ['Recherche','market',records('watch40').length+' aktive Suchaufträge','Aktualisierte Quellen öffnen und Nutzungsrechte prüfen.'],
 ['Leistungsverzeichnis','cases',records('part40').length+' Teilaufträge offen','Mengen, Einheit, Material, Zugang und Abnahmekriterien abgleichen.',records('part40')[0]?.job],
 ['Angebote','partners',missing.length+' offene Akten ohne gültiges Angebot mit Frist','Leistungsumfang und Preisbasis vergleichen.',missing[0]?.id],
 ['Kommunikation','docs',blocked.size+' Akten mit Kontaktbeschränkung','Kanal prüfen und Sperren beachten.'],
 ['Prozesse','cases',d.tasks.filter(t=>t.due&&t.due<=day).length+' heute fällige oder überfällige Aufgaben','Offene Pflichtnachweise dokumentieren.'],
 ['Personal','team',training.length+' offene Lernziele','Einarbeitung und Nachschulung abgleichen.'],
 ['Marketing','market',money(budget.left)+' Monatsbudget verfügbar',budget.best?'Anzeigenkosten je Auftrag vergleichen.':'Erst Zuordnung und Fallzahlen prüfen.'],
 ['Finanzen','money',money(cash.overdue)+' überfällige Eingangsbelege','Belege und Zahlungsnachweise abstimmen.'],
 ['Qualität','cases',alerts.length+' Hinweise · '+feedback.length+' offene Abweichungen','Ursachen und wirksame Gegenmaßnahmen erfassen.',feedback[0]?.job],
 ['Rechte und Kosten','risk',d.members.filter(m=>gwRisks(m,d.metrics?.checks?.find(x=>x.uid===m.uid)).length).length+' Profile mit Prüfhinweisen','Lokale Regeln in der Inhaberansicht. Keine externen KI-Aufrufe oder automatischen Aktionen.']]
 return '<details><summary>Assistenz · 13 Bereiche</summary>'+each(rows,([name,page,signal,tip,job])=>row(name+' · '+signal,tip,btn('tab',tabs[page],page)+(job?open(job):'')))+'</details>'
}
class Learning40 extends HTMLElement{
 connectedCallback(){
 this.onsubmit=async e=>{
 e.preventDefault();e.stopPropagation()
 let f=e.target,b=f.querySelector('button');b.disabled=true
 try{
 await suite40('submit_learning',{item:f.dataset.item,ver:Number(f.dataset.version),proof:f.elements.proof.value})
 await this.load()
 }catch(err){b.disabled=false;f.querySelector('[role=status]').textContent=err.message}}
 this.load()}
 async load(){
 try{
 const list=await suite40('learn')
 if(!this.isConnected)return
 this.innerHTML=list.length?block('Meine Lernziele',each(list,x=>'<details><summary>'+E(x.title)+' · '+E(x.due)+'</summary><p>'+E(x.topic)+' · '+E(x.note)+'</p>'+(x.submission?row('Zur Prüfung eingereicht',x.submission):'<form data-item="'+E(x.item)+'" data-version="'+E(x.ver)+'">'+input('proof','Lösung und Nachweis · keine Zugangsdaten','area','',true,'minlength="5"')+'<button>Zur Prüfung einreichen</button><p role="status"></p></form>')+'</details>')):''
 }catch{this.textContent='Persönliche Lernziele sind derzeit nicht verfügbar.'}}
}
customElements.define('gw-learning40',Learning40)
function geo40(rows){
 const points=rows.filter(x=>x.lat!=null&&x.lon!=null&&Math.abs(+x.lat)<=90&&Math.abs(+x.lon)<=180)
 if(!points.length)return '<p>Keine Koordinaten für diese Treffer.</p>'
 const bounds=key=>[Math.min(...points.map(x=>+x[key])),Math.max(...points.map(x=>+x[key]))]
 const [south,north]=bounds('lat'),[west,east]=bounds('lon'),mid=(north+south)/2,scale=Math.max((east-west)*Math.cos(mid*Math.PI/180)/94,(north-south)/50,.0001)
 return '<details><summary>Lage der Treffer · '+points.length+' mit Koordinaten</summary><p>Norden oben · relative Lage ohne Straßenkarte. Nummern entsprechen der Trefferliste.</p><div style="position:relative;aspect-ratio:1.75;background:repeating-linear-gradient(0deg,#e1efec 0 1px,transparent 1px 32px),repeating-linear-gradient(90deg,#e1efec 0 1px,#f6faf9 1px 32px);border:1px solid #cce3df;margin:12px 0">'+each(points,x=>{
 const left=50+(+x.lon-(west+east)/2)*Math.cos(mid*Math.PI/180)/scale,top=50-(+x.lat-mid)*1.75/scale
 return '<span title="'+E(x.title)+'" style="position:absolute;transform:translate(-50%,-50%);background:#125d58;color:white;border-radius:20px;padding:2px 4px;font-size:10px;left:'+left+'%;top:'+top+'%">'+(rows.indexOf(x)+1)+'</span>'})+'</div></details>'
}
class Review40 extends HTMLElement{
 connectedCallback(){
 this.onsubmit=async e=>{
 e.preventDefault();e.stopPropagation()
 const f=e.target,b=e.submitter
 if(!b||b.disabled)return
 b.disabled=true
 try{
 await suite40('review',{item:f.dataset.item,ver:Number(f.dataset.version),...Object.fromEntries(new FormData(f))})
 await this.load('Entscheidung gespeichert. Die Auftragsakte bei Bedarf neu laden.')
 }catch(err){f.querySelector('[role=status]').textContent=err.message;b.disabled=false}}
 this.load()}
 async load(msg=''){
 try{
 const list=await suite40('queue')
 if(!this.isConnected)return
 this.innerHTML=(msg?'<p role="status">'+E(msg)+'</p>':'')+(list.length?block('Nachtragsprüfung · zweite Person',each(list,x=>'<details><summary>'+E(x.title)+' · '+E(money(x.cents))+'</summary><p>'+E(x.note)+' · Frist '+E(x.due)+'</p><p>Testakte '+E(x.job)+'</p><form data-item="'+E(x.item)+'" data-version="'+E(x.ver)+'">'+input('state','Entscheidung',select(['Freigegeben','Abgelehnt']))+input('proof','Prüfbegründung','area','',true,'minlength="5"')+'<button>Prüfung abschließen</button><p role="status"></p></form></details>')):'')
 }catch{this.textContent='Nachtragsprüfungen konnten nicht geladen werden.'}}
}
customElements.define('gw-review40',Review40)
class Supplement extends HTMLElement{
 connectedCallback(){
 this.job=this.getAttribute('job')
 this.onclick=async e=>{
 const b=e.target.closest('[data-choice]');if(!b)return
 e.stopPropagation()
 if(!confirm(b.value+' im Testportal speichern? Die Antwort ist einmalig.'))return
 b.disabled=true
 try{await choice('reply',{job:this.job,id:b.dataset.choice,answer:b.value});await this.load('Antwort gespeichert.')}
 catch(err){b.disabled=false;this.querySelector('[data-proposals]').prepend(document.createTextNode(err.message))}}
 this.onchange=e=>{if(e.target.name==='topic')this.querySelector('[data-stars]').innerHTML=e.target.value==='Bewertung'?input('stars','Sterne',[['','Bitte auswählen'],1,2,3,4,5]):''}
 this.onsubmit=async e=>{
 e.preventDefault();e.stopPropagation()
 let f=e.target,b=f.querySelector('button'),v=Object.fromEntries(new FormData(f)),file=v.file;delete v.file
 b.disabled=true
 try{
 if(v.stars){v.note=v.stars+'/5 Sterne · '+v.note;delete v.stars}
 let data={job:this.job,data:v}
 if(file?.size){
 if(file.size>1048576)throw Error('Maximal 1 MiB pro Datei.')
 let bytes=new Uint8Array(await file.arrayBuffer())
 if(!gwFileCheck(bytes,file.type,file.name))throw Error('Dateiformat oder Dateiname prüfen.')
 data.upload={mime:file.type,filename:file.name,sha256:await gwFileHash(bytes),data:gwFileBase64(bytes)}
 }
 await api('submit',data);await this.load('Ergänzung in dieser Testakte gespeichert.')
 }catch(err){this.querySelector('[role=status]').textContent=err.message}finally{b.disabled=false}
 }
 this.load()
 }
 async load(msg=''){
 try{
 let rows=await api('customer',{job:this.job})
 this.innerHTML=shell('<section data-proposals>Vorschläge werden geladen …</section>'+block('Informationen nachreichen','<p>Nur fiktive Testdaten. Terminwünsche und Bewertungen sind unverbindlich.</p><form>'+grid(input('topic','Anliegen',['Ergänzung','Termin','Nachricht','Reklamation','Bewertung'])+input('title','Betreff','text','',true,'maxlength="150" minlength="2"'))+'<div data-stars></div>'+input('note','Mitteilung','area','',true,'minlength="3"')+input('file','Anlage bis 1 MiB · PDF, PNG, JPEG','file','',false,'accept=".pdf,.png,.jpg,.jpeg"')+'<button>Im Testportal einreichen</button><p role="status">'+E(msg)+'</p></form>')+each(rows,x=>row(x.title,x.note,status(x.state)+(x.reply?'<p>Antwort · '+E(x.reply)+'</p>':''))))
 const panel=this.querySelector('[data-proposals]')
 try{panel.innerHTML=block('Angebote und Termine','<p>Unverbindlicher Test · keine Auftragserteilung.</p>'+choiceRows(await choice('list',{job:this.job})||[],false))}
 catch{panel.textContent='Vorschläge konnten nicht geladen werden.'}
 }catch{this.innerHTML='<p>Ergänzungen sind für diese Akte aktuell nicht verfügbar.</p>'}
 }
}
customElements.define('gw-supplement',Supplement)
customElements.define('gw-preflight',class extends HTMLElement{
 connectedCallback(){
 let f=this.closest('form');if(!f)return
 this.innerHTML='<p aria-live="polite"></p><button type="button" class="alt" hidden>Erstes fehlendes Feld</button><details><summary>Formulartest in diesem Tab</summary><label><input type="checkbox"> Anonyme Zähler bis zum Schließen des Tabs aktivieren</label><small>Nur lokal. Ausschalten löscht die Zähler. Zusammenhängende Eingaben bis zum Versand zählen als ein Start.</small><p data-counts></p></details>'
 const cb=this.querySelector('input'),jump=this.querySelector('button')
 const display=s=>{cb.checked=!!s;this.querySelector('[data-counts]').textContent=s?'Gestartet '+s.starts+' · Versandbereit '+s.ready+' · Gesendet '+s.sent+(s.starts?' · Abschlussquote '+Math.round(100*s.sent/s.starts)+' %':''):''}
 display(gwFunnel())
 const attrs={zip:['postal-code','numeric'],phone:['tel','tel'],name:['name','text'],email:['email','email']}
 for(const [key,[autocomplete,inputMode]] of Object.entries(attrs)){
 let field=f.elements.namedItem(key);if(field){field.autocomplete=autocomplete;field.inputMode=inputMode}}
 const update=(e)=>{
 let fields=[...f.elements].filter(x=>x.required&&!x.disabled&&x.willValidate),missing=fields.filter(x=>!x.validity.valid||!x.value.trim())
 jump.hidden=!missing.length;jump.onclick=()=>{missing[0]?.focus();missing[0]?.reportValidity()}
 if(cb.checked&&e&&!this.contains(e.target)){
 let s=gwFunnel('start')
 if(!missing.length&&(f.dataset.form==='restored_sos'||projectStep===3))s=gwFunnel('ready')
 display(s)}
 let desc=f.elements.description?.value||'',advice=[]
 if(desc){if(!/\d/.test(desc))advice.push('Menge oder Fläche ergänzen');if(!/zugang|stock|etage|zufahrt|erdgeschoss|außen|innen/i.test(desc))advice.push('Zugang und Einsatzort beschreiben')}
 this.firstElementChild.textContent=(fields.length?(fields.length-missing.length)+' von '+fields.length+' Pflichtfeldern gültig':'')+(advice.length?' · Tipp: '+advice.join(', '):'')}
 cb.onchange=()=>{display(gwFunnel(cb.checked?'on':'off'));update()}
 f.addEventListener('input',update);queueMicrotask(update)
 }
})
const css=document.createElement('style')
css.textContent=`
gw-cockpit .suite40{margin:12px 0;padding:14px;border:1px solid #cde1e0;border-radius:16px;background:#f2faf8;overflow-wrap:anywhere}
gw-cockpit .suite40 summary,gw-review40 summary,gw-cockpit [data-results]>details>summary{cursor:pointer;padding:12px 0;font-weight:650;color:#145356}
gw-cockpit .suite40 .w-bar{display:flex;flex-wrap:wrap;gap:6px;margin-bottom:10px}
gw-cockpit .suite40 button{white-space:normal;max-width:100%}
gw-learning40 label,gw-learning40 textarea,gw-review40 label,gw-review40 textarea{display:block;width:100%;margin:8px 0}
gw-review40 details{overflow-wrap:anywhere}
gw-preflight button[hidden]{display:none}
@media(max-width:640px){form:has(gw-preflight) :is(input,textarea,select),gw-supplement :is(input,textarea,select){font-size:16px;max-width:100%}gw-preflight button,gw-supplement button{min-height:44px}}
gw-cockpit,gw-supplement,gw-preflight{display:block;min-width:0;max-width:100%;margin:16px 0}
gw-cockpit .w-panel article,gw-supplement article{display:block;background:#fff;border:1px solid #d5e0e9;border-radius:14px;padding:clamp(12px,2vw,22px);margin:14px 0;overflow-wrap:anywhere}
gw-cockpit .w-row strong{display:block;color:#183851;font-size:15px}gw-cockpit .w-row>div:first-child{flex:1 1 270px;color:#496377;font-size:14px}
gw-cockpit .w-panel nav{position:static;gap:4px;padding:10px 0;border-bottom:1px solid #dce5eb}
gw-cockpit .w-panel nav button{background:#edf4f6;color:#184463;border:1px solid #c9dde4}
gw-cockpit .w-panel nav button:hover{background:#d6e9ef}
gw-cockpit .w-panel nav span.green{padding:10px 14px;background:#046054;color:white;font-weight:650}
gw-cockpit [role=status]{color:#884010;font-weight:600}
gw-cockpit label,gw-supplement label{min-width:0;display:block;margin:8px 0}
gw-cockpit :is(input,textarea,select),gw-supplement :is(input,textarea,select){width:100%;min-width:0;max-width:100%;box-sizing:border-box;font:inherit;padding:10px;border:1px solid #bdcdd7;border-radius:8px}
gw-cockpit [data-editor] article{background:#f2f8f8;border-color:#86b7b3}
gw-cockpit [data-results] progress{accent-color:#057368}
@media(max-width:600px){gw-cockpit .w-panel,gw-supplement .w-panel{padding:10px}gw-cockpit .w-panel nav{display:grid;grid-template-columns:repeat(2,minmax(0,1fr))}gw-cockpit nav>*{text-align:center;overflow-wrap:anywhere;min-width:0}gw-cockpit button{max-width:100%}.wizard-panel :is(input,select,textarea){font-size:16px;min-width:0;max-width:100%}}
@media print{body:has(gw-cockpit) :is(header,nav,footer,button,[data-editor],.w-bar,.erp-sidebar){display:none!important}gw-cockpit article,gw-cockpit .w-row{break-inside:avoid}gw-cockpit .w-panel{padding:0;border:0}}
`
document.head.append(css)
})()
