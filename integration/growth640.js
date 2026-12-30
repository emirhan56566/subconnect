// R621–640 · private sales and workflow views share the protected ERP dialog.
const errors640=Object.fromEntries(Object.entries({
 contact:'Kontaktname, Telefonnummer und E-Mail-Adresse prüfen.',stale:'Der Stand hat sich geändert. Bitte neu laden.',source:'Quellenbindung, Anzeigenstatus oder Aktenstatus prüfen.',
 setup:'Zuerst die Marketingplanung initialisieren.',size:'Marketingarchiv erreicht die Speichergrenze. Keine Änderung übernommen.',
 lead:'Name, Potenzial und Phase prüfen. Bei Verlust einen Grund, zur Rückgewinnung einen Termin angeben.',
 cost:'Anzeige, Betrag, Datum und eindeutige Belegposition prüfen.',budget:'Summe aus Reserve und Anzeigen darf das Monatsbudget nicht überschreiten.',
 campaign:'Kanal, Zeitraum und Kampagnenname prüfen.',rule:'Bedingungswerte, Zeitangaben oder Zielphase prüfen.',
 simulate:'Vor Aktivierung innerhalb von 24 Stunden simulieren. Allgemeine Workflow-Pause beachten.',
 retry:'Die Regel muss unverändert und aktiv sein.',staff:'Keine verfügbare Person mit passenden Rechten.',
 link:'Für eine Mitarbeiteraufgabe ist eine ERP-Akte erforderlich.',closed:'Akte geschlossen.'
}).map(([k,v])=>['R640 '+k,v]))
const phases640=['Neu','Prüfung','Kontakt','Qualifiziert','Angebot','Verhandlung','Gewonnen','Verloren','Rückgewinnung']
const effects640={notice:'Prüfhinweis',task:'Aufgabe verteilen',advance:'Phase vorziehen'}
function report640(data,month){
 const {ads,costs,config,budgets}=data.board
 const plan=budgets?.[month]||{budget:Math.round((config?.[0]?.budget||0)*100),reserve:Math.round((config?.[0]?.reserve||0)*100),parts:{}}
 const from=month+'-01',to=new Date(Date.UTC(+month.slice(0,4),+month.slice(5),0)).toISOString().slice(0,10)
 const anchor=from>data.day?data.day:from,prior=nextDay580(anchor,-90)
 const sum=a=>a.reduce((s,x)=>s+Math.round(100*x.amount),0)
 const rows=ads.map(ad=>{
  const spend=costs.filter(c=>c.ad===ad.id),pool=data.leads.filter(x=>x.info.ad===ad.id)
  const leads=pool.filter(x=>x.info.date>=from&&x.info.date<=to)
  const used=sum(spend.filter(c=>c.date>=from&&c.date<=to))
  const won=leads.filter(x=>x.phase==='Gewonnen').length,lost=leads.filter(x=>x.phase==='Verloren').length
  const base=pool.filter(x=>x.info.date>=prior&&x.info.date<anchor),n=base.length
  const outlay=sum(spend.filter(c=>c.date>=prior&&c.date<anchor))
  const successes=base.filter(x=>x.phase==='Gewonnen').length,finished=successes+base.filter(x=>x.phase==='Verloren').length
  const budget=Number(plan.parts[ad.id]||0)
  const forecast=n>=20&&finished>=10&&budget>0&&outlay>0?{count:Math.round(budget*n/outlay),wins:Math.round(budget*successes/outlay)}:null
  return {ad,used,budget,won,lost,n,finished,forecast,count:leads.length,cpl:leads.length?Math.round(used/leads.length):null,cac:won?Math.round(used/won):null}
 })
 return {plan,rows,prior,anchor,spent:sum(costs.filter(c=>c.date>=from&&c.date<=to)),unassigned:data.leads.filter(x=>x.info.date>=from&&x.info.date<=to&&!ads.some(ad=>ad.id===x.info.ad)).length}
}
function create640(ctx){
 const {paint,h,card,grid,bar,field,btn,area,sel,table,call,safe,el,val,get,discard,jobLabel,dlg}=ctx
 const button=(k,label,v='',primary=false)=>btn('g-'+k,label,v,primary)
 const rpc=(op,p={})=>call(op,p,'gw_growth640')
 const write=(op,p={})=>rpc(op,{rev:data.rev,...p,confirm:'yes'})
 const options=xs=>xs.map(x=>[x,x]),money=money600
 const decimal=n=>((n||0)/100).toFixed(2).replace('.',',')
 const cents=k=>{const n=cents220(val(k)||'0');check600(n>=0,'Nur positive Beträge eingeben.');return n}
 const time=d=>d?new Date(d).toLocaleString('de-DE',{timeZone:'Europe/Berlin'}):'–'
 const label=id=>data.leads.find(l=>l.code===id)?.info.name||id||'–'
 const number=(k,l,v,min,max)=>field(k,l,v,'number','min="'+min+'" max="'+max+'" step="1"')
 const choice=(k,l,v)=>sel(k,l,[['no','Offen'],['yes','Bestätigt']],v)
 const advice=t=>'<p class="hint640">'+h(t)+'</p>'
 const stat=(l,v)=>'<div class="stat640"><small>'+h(l)+'</small><strong>'+h(v)+'</strong></div>'
 const ads=()=>data.board.ads.map(a=>[a.id,a.name])
 const def=()=>({name:'Erstprüfung',phase:'Neu',groups:[{mode:'all',terms:[{field:'score',value:'50'}]}],joiner:'all',delay:0,days:1,step:1,minutes:20,escalate:24,limit:10,effect:'notice',person:''})
 let data,page,month,query='',view='',current,rule,config,simulation,logRows=[],scope={},matches=[]
 async function open(tab){
  page=tab==='rules'?'rules':'pipeline';query=view=''
  await refresh()
 }
 async function refresh(next=page){
  data=await rpc('board')
  month=month||data.day.slice(0,7)
  for(const k of ['ads','plans','channels','costs'])data.board[k]??=[]
  page=next;current=null;rule=null;simulation=null
  return main()
 }
 function nav(){
  return bar(Object.entries({pipeline:'Pipeline',ads:'Kampagnen & Budget',review:'Vertriebserfolg',rules:'Workflows',queue:'Prüfkorb · '+data.items.length,log:'Protokoll'}).map(([k,l])=>button('page',l,k,k===page)).join(''))
 }
 function render(body){
  paint(nav()+body)
  const top=get('.work600 > .bar600:nth-child(2)')
  if(top&&page!=='pipeline')top.innerHTML=button('reload','Aktualisieren')+advice('Gesamter Testbestand · nur für die Inhabersitzung')
  get('#title600').textContent=['rules','queue','log'].includes(page)?'Vertriebsautomatisierung':'Marketing & Vertrieb'
 }
 function main(){
  if(!data.rev)return render(card('Vertriebsplanung einrichten',advice('Die ERP-Anfragen sind bereits verfügbar. Für die Planung ein leeres Marketingboard mit Kanälen und 0 € Budget anlegen. Es werden keine Anzeigen geschaltet.')+button('init','Planung einrichten','',true)))
  if(page==='pipeline')return pipeline()
  if(page==='ads'||page==='review')return analytics()
  if(page==='rules')return workflows()
  if(page==='queue')return queue()
  return log()
 }
 function pipeline(){
  const pool=data.leads.filter(x=>(!ctx.job||x.job===ctx.job)&&[x.info.name,x.info.trade,x.info.region,x.info.note640,x.info.loss].join(' ').toLowerCase().includes(query.toLowerCase()))
  matches=pool.filter(x=>!view||view==='fällig'&&x.info.follow&&x.info.follow<=data.day||view==='hoch'&&x.score>=70||view===x.phase)
  const stages=phases640.map(p=>[p,matches.filter(x=>x.phase===p)]).filter(([p,ls])=>ls.length||!view)
  const active=matches.filter(x=>!['Gewonnen','Verloren'].includes(x.phase))
  const controls=bar(field('query640','Suche',query,'search')+sel('view640','Filter',[['','Alle Phasen'],['fällig','Wiedervorlage fällig'],['hoch','Ab 70 Punkten'],...options(phases640)],view)+button('filter','Anzeigen')+button('lead','Lead anlegen','',true)+button('csv','CSV'))
  const lanes='<div class="lanes640">'+stages.map(([p,ls])=>'<section><h4>'+h(p)+' · '+ls.length+'</h4>'+ls.map(x=>{
   const i=x.info
   return '<button type="button" class="lead640" data-do600="g-lead" data-v="'+h(x.code)+'"><strong>'+h(i.name)+'</strong><span>'+h([i.trade,i.region].filter(Boolean).join(' · ')||'Manueller Lead')+'</span><meter min="0" max="100" value="'+x.score+'"></meter><span>'+x.score+' / 100 · '+money(i.potential640||0)+'</span>'+(i.follow?'<span class="'+(i.follow<=data.day?'late640':'')+'">'+h(day560(i.follow))+'</span>':'')+'</button>'
  }).join('')+'</section>').join('')+'</div>'
  render(controls+grid(stat('Anfragen',matches.length)+stat('Offen',active.length)+stat('Offenes Potenzial',money(active.reduce((s,x)=>s+(+x.info.potential640||0),0)))+stat('Gewonnen',matches.filter(x=>x.phase==='Gewonnen').length))+lanes+
   advice('Punkte für erreichbaren Kontakt (25), Gewerk (15), Region (10), geklärten Bedarf (20), Budget (15) und Termin oder SOS (15). Das Potenzial ist eine manuelle Schätzung.'))
 }
 async function lead(code){
  current=data.leads.find(x=>x.code===code)
  const x=current||{},i=x.info||{},phase=x.phase||'Neu',bound=x.job
  const lost=i.loss||'',contact=current?await rpc('contact',{code}):{}
  const details=bound?advice([contact.person,contact.email,contact.phone].filter(Boolean).join(' · ')||'Kein Aktenkontakt hinterlegt.'):grid(field('person640','Kontaktname',contact.person)+field('email640','E-Mail',contact.email,'email')+field('phone640','Telefon',contact.phone))
  render(card(current?'Lead bearbeiten · '+x.score+' Punkte':'Manueller Lead',bar(button('back','Zur Pipeline')+(current?button('history','Verlauf',code):''))+
   (bound?advice(jobLabel(ctx.jobs.find(j=>j.id===bound))+' · Kontakt, Gewerk und Region aus der Akte'):'')+details+
   grid(field('title640','Anfrage',i.name)+sel('stage640','Vertriebsphase',options(i.ordered?['Gewonnen','Verloren']:phases640),phase)+
    (i.fixed?advice('Feste Anzeigenquelle · '+(data.board.ads.find(a=>a.id===i.ad)?.name||'Kennung gespeichert')):sel('ad640','Anzeige',[['','Ohne Zuordnung'],...ads()],i.ad))+
    field('potential640','Erwarteter Erlös in €',decimal(i.potential640))+field('follow640','Wiedervorlage',i.follow,'date'))+
   grid((bound?'':field('trade640','Gewerk',i.trade)+field('region640','Region',i.region)+choice('reachable','Kontakt erreichbar',i.reachable))+
    choice('need','Bedarf',i.need)+choice('budgetOk','Budget',i.budgetOk)+choice('timing','Termin',i.timing))+
   grid(field('loss640','Verlustgrund bei Absage',lost)+sel('recover640','Rückgewinnung',options(['Offen','Hoch','Mittel','Gering','Ausgeschlossen']),i.recover))+
   area('note640','Nächster Schritt / Vermerk',i.note640,1000)+
   (i.available===false?advice('Diese Akte ist schreibgeschützt.'):bar(button('saveLead','Speichern','',true)))))
 }
 async function saveLead(){
  const i=current?.info||{},phase=val('stage640')
  check600(phase!=='Verloren'||val('loss640').length>=3,'Bitte den Verlustgrund festhalten.')
  check600(phase!=='Rückgewinnung'||val('follow640'),'Für die Rückgewinnung einen Termin wählen.')
  await write('lead',{...(current?.job?{}:{person:val('person640'),email:val('email640'),phone:val('phone640')}),code:current?.code,name:val('title640'),phase,ad:i.fixed?i.ad:val('ad640'),cents:cents('potential640'),follow:val('follow640'),
   trade:current?.job?i.trade:val('trade640'),region:current?.job?i.region:val('region640'),reachable:val('reachable'),need:val('need'),budgetOk:val('budgetOk'),timing:val('timing'),
   loss:val('loss640'),recover:val('recover640'),note:val('note640')})
  await refresh('pipeline');return 'Lead gespeichert. Bewertung aktualisiert.'
 }
 function analytics(){
  const {rows,plan,prior,anchor,spent,unassigned}=report640(data,month)
  const monthbar=bar(field('month640','Auswertungsmonat',month,'month')+button('month','Anzeigen')+button('report','CSV'))
  const reserved=+plan.reserve,available=plan.budget-reserved-spent
  const totals=grid(stat('Monatsrahmen',money(plan.budget))+stat('Reserve',money(reserved))+stat('Erfasst',money(spent))+stat('Rest nach Reserve',money(available)))
  if(page==='review'){
   const cohort=data.leads.filter(x=>x.info.date?.startsWith(month))
   const losses=cohort.filter(x=>x.phase==='Verloren'),won=cohort.filter(x=>x.phase==='Gewonnen').length
   const reasons=[...new Set(losses.map(x=>x.info.loss||'Unbekannt'))]
   const recovery=losses.filter(x=>['Hoch','Mittel'].includes(x.info.recover))
   return render(monthbar+totals+
    card('Erfolg nach Anfrageeingang',grid(stat('Anfragen',cohort.length)+stat('Gewonnen',won)+stat('Abschlussquote',cohort.length?(100*won/cohort.length).toFixed(1)+' %':'–')+stat('Ohne Anzeige',unassigned))+
     table(['Anzeige','Kosten','Anfragen','Gewonnen','Verloren','Je Anfrage','Je Gewinn'],rows.map(z=>[h(z.ad.name),money(z.used),z.count,z.won,z.lost,money(z.cpl),money(z.cac)])))+
    card('Verlustgründe und Rückgewinnung',table(['Grund','Anzahl'],reasons.map(reason=>[h(reason),losses.filter(x=>(x.info.loss||'Unbekannt')===reason).length]))+
     advice(recovery.length+' Leads mit hohem oder mittlerem Potenzial. Keine automatische Ansprache.')+bar(recovery.map(x=>button('recover',x.info.name+' · '+x.info.recover,x.code)).join('')))+
    card('Hochrechnung je Anzeige',advice('Vergleich ab '+day560(prior)+' bis '+day560(nextDay580(anchor,-1))+'. Bei mindestens 20 Anfragen, 10 Entscheidungen, Kosten und Planbudget wird das Verhältnis von Anfragen bzw. Gewinnen zu Ausgaben auf das Planbudget übertragen. Keine Garantie.')+
     table(['Anzeige','Anfragen / entschieden','Plan','Erwartete Anfragen','Erwartete Gewinne'],rows.map(z=>[h(z.ad.name),z.n+' / '+z.finished,money(z.budget),z.forecast?.count??'Basis fehlt',z.forecast?.wins??'–']))))
  }
  render(monthbar+totals+card('Kampagnen und Anzeigen',bar(button('campaign','Kampagne anlegen','',true))+
   table(['Anzeige','Kanal','Status','Plan','Ist',''],rows.map(z=>[h(z.ad.name),h(data.board.channels.find(c=>c.id===z.ad.channel)?.name),h(z.ad.status),money(z.budget),money(z.used),button('campaign','Öffnen',z.ad.id)])))+
   card('Budget für '+month,advice(data.board.budgets?.[month]?'Gespeicherter Monatsplan':'Vorschlag aus der allgemeinen Planung. Die Monatswerte werden getrennt gespeichert.')+
   grid(field('budget640','Gesamt in €',decimal(plan.budget))+field('reserve640','Reserve in €',decimal(plan.reserve))+rows.map((z,i)=>field('part'+i,z.ad.name+' in €',decimal(z.budget))).join(''))+button('budget','Monatsplan speichern'))+
   (ads().length?card('Werbekosten erfassen',grid(sel('ad640','Anzeige',ads())+field('date640','Datum',data.day,'date')+field('cost640','Betrag in €')+field('bill640','Belegposition'))+button('cost','Kosten speichern')):''))
 }
 function campaign(id){
  current=data.board.ads.find(x=>x.id===id)
  const i=current||{},frozen=['Online','Freigegeben'].includes(i.status)
  render(card(id?'Anzeige im Kampagnenplan':'Neue Kampagne mit erster Anzeige',grid(field('title640','Bezeichnung',i.name)+sel('channel640','Kanal',data.board.channels.map(x=>[x.id,x.name]),i.channel)+
   sel('state640','Interner Status',options([...new Set(['Entwurf','Geplant','Pausiert','Archiviert',...(i.status?[i.status]:[])])]),i.status)+field('start640','Start',i.start||data.day,'date')+field('end640','Ende',i.end,'date')+field('target640','Zielgruppe',i.target))+
   bar(button('back','Zurück')+(frozen?advice('Freigegebene und laufende Anzeigen nur in der ursprünglichen Kampagnenverwaltung ändern.'):button('saveAd','Intern speichern','',true)))))
 }
 const fieldNames={score:'Punkte ≥',below:'Punkte <',contact:'Kontakt vorhanden',trade:'Gewerk ist',region:'Region ist',sos:'SOS-Anfrage',linked:'Mit Akte',ad:'Anzeige',follow:'Wiedervorlage fällig'}
 const modes=[['all','UND · alle'],['any','ODER · mindestens eine']]
 function workflows(){
  const rules=data.rules.map(r=>[h(r.config.name),h(r.config.phase),h(effects640[r.config.effect]),'V'+r.rev+' · '+(r.enabled?'Aktiv':'Pausiert'),
   bar(button('edit','Editor',r.id)+button('historyRule','Historie',r.id)+(r.enabled?button('pause','Pausieren',r.id):''))])
  render(card('Vertriebsregeln',advice(data.stopped?'Gesamtsperre der Workflow-Zentrale ist aktiv.':data.scheduler?'Zeitplan aktiv · alle 10 Minuten. Neue Regeln bleiben bis zur Freigabe pausiert.':'Kein Zeitplan erkannt. Manuelle Ausführung möglich.')+
   bar(button('edit','Neue Regel','',true)+button('run','Aktive Regeln ausführen')+button('legacy','Weitere ERP-Workflows'))+
   table(['Regel','Auslöser','Aktion','Stand',''],rules))+
   card('Startvorlagen',bar(button('preset','Neue Leads prüfen','advance')+button('preset','Kontaktaufgabe zuweisen','task')+button('preset','Rückgewinnung vorlegen','notice'))))
 }
 function value(f,id){
  if(['contact','sos','linked'].includes(f.field))return sel(id,'Wert',[['true','Ja'],['false','Nein']],f.value)
  if(f.field==='follow')return '<input type="hidden" name="'+id+'" value="true">'+advice('Heute oder früher')
  if(f.field==='ad')return sel(id,'Anzeige',ads(),f.value)
  return field(id,'Wert',f.value)
 }
 function editor(){
  const c=config
  const join=(id,mode)=>sel(id,'Verknüpfung',modes,mode)
  const groups=c.groups.map((g,i)=>'<fieldset><legend>Gruppe '+(i+1)+'</legend>'+bar(join('mode'+i,g.mode)+(c.groups.length>1?button('dropGroup','Gruppe löschen',i):''))+
   g.terms.map((f,j)=>{const id=i+'-'+j;return bar(sel('key'+id,'Merkmal',Object.entries(fieldNames),f.field)+'<div class="value640">'+value(f,'value'+id)+'</div>'+(g.terms.length>1?button('drop','Entfernen',id):''))}).join('')+
   (g.terms.length<5?button('term','+ Bedingung',i):'')+'</fieldset>').join('')
  render(bar(button('back','Regelliste')+field('rule640','Regelname',c.name))+
   '<div class="flow640">'+card('1 · Wenn',sel('phase640','Lead in Phase',options(phases640.filter(p=>p!=='Gewonnen')),c.phase)+number('delay640','Wartezeit ab Phasenstart · Stunden',c.delay,0,8760))+
   card('2 · Bedingungen',join('join640',c.joiner)+groups+(c.groups.length<4?button('group','+ Gruppe'):'') )+
   card('3 · Dann',sel('effect640','Aktion',Object.entries(effects640),c.effect)+
    '<div id="task640">'+sel('person640','Zuweisung',[['','Geringste geplante Last'],...data.people.map(x=>[x.id,x.name])],c.person)+
    number('step640','Prozessschritt',c.step,1,35)+number('minutes640','Aufwand in Minuten',c.minutes,1,480)+number('days640','Frist in Tagen',c.days,0,90)+'</div>'+
    '<p id="effectNote640"></p>'+number('escalate640','Eskalationsabstand in Stunden',c.escalate,1,720)+number('limit640','Neue Treffer pro Tag',c.limit,1,100))+'</div>'+
   advice('Jede Regel greift je Lead und Phase einmal. Zwei Eskalationsstufen im Prüfkorb. Bei Fehlern folgen nach 10 und 30 Minuten weitere Versuche. Eine neue Simulation pausiert die bisherige Version.')+
   bar(button('simulate','Pausiert speichern und simulieren','',true))+'<div id="simulation640"></div>')
  function effect(){
   const type=val('effect640')
   get('#task640').hidden=type!=='task'
   get('#effectNote640').textContent=type==='advance'?'Nur Neu → Prüfung oder Prüfung → Qualifiziert. Kein Auftragsabschluss.':type==='task'?'Nur mit Akte und passenden Rechten. Genehmigte Abwesenheiten werden geprüft.':'Interner Hinweis ohne Kundenkontakt.'
  }
  effect();el('effect640').onchange=effect
  for(const node of dlg.querySelectorAll('select[name^=key]'))node.onchange=()=>{
   const k=node.value
   node.closest('.bar600').querySelector('.value640').innerHTML=value({field:k,value:['score','below'].includes(k)?'50':''},'value'+node.name.slice(3))
  }
 }
 function sync(){
  const n=k=>{check600(/^\d+$/.test(val(k+'640')),'Ganzzahl für Zeit, Limit und Aufwand angeben.');return +val(k+'640')}
  config={name:val('rule640'),phase:val('phase640'),joiner:val('join640'),delay:n('delay'),effect:val('effect640'),escalate:n('escalate'),days:n('days'),step:n('step'),minutes:n('minutes'),limit:n('limit'),person:val('person640'),
   groups:config.groups.map((g,i)=>({mode:val('mode'+i),terms:g.terms.map((_,j)=>({field:val('key'+i+'-'+j),value:val('value'+i+'-'+j)}))}))}
 }
 function queue(){
  render(card('Prüfkorb · interne Hinweise und Aufgaben',bar(button('run','Jetzt ausführen')+button('page','Protokoll','log'))+
   (data.items.length?data.items.map((x,i)=>'<fieldset><legend>'+h(x.config.name+' · '+label(x.lead))+'</legend>'+
    '<p>'+h((x.state==='open'?['Offen','Eskalation 1 · Dringend','Eskalation 2 · Inhaberprüfung'][x.level]:x.state==='failed'?'Automatische Versuche beendet':'Wiederholung geplant')+
     ' · '+x.tries+' Versuche · Nächster Termin '+time(x.next_at))+'</p>'+
    (x.problem?advice(errors640[x.problem]||'Prüfcode '+x.problem):'')+
    (x.task?advice('Aufgabe · '+(data.people.find(p=>p.id===x.person)?.name||'Mitarbeiter')+' · Quittieren beendet nur die Eskalation.'):'')+
    bar(field('memo'+i,'Begründung')+(x.state==='open'?'':button('retry','Erneut einplanen',i))+button('resolve','Quittieren',i)+button('historyRule','Protokoll',x.rule_id))+'</fieldset>').join(''):'<p>Keine offenen Hinweise.</p>')))
 }
 const event={lead:'Lead geändert',campaign:'Kampagne',budget:'Budgetplan',cost:'Werbekosten',simulation:'Simulation',enable:'Aktiviert',pause:'Pausiert',queued:'Treffer',applied:'Ausgeführt',run:'Lauf',escalated:'Eskaliert',resolved:'Abgeschlossen',retry:'Neu eingeplant',resolve:'Quittiert',error:'Fehler',abort:'Lauf zurückgerollt',obsolete:'Bedingung entfallen'}
 async function log(more=false){
  const res=await rpc('log',{...scope,before:more?logRows.at(-1)?.id:null})
  logRows=more?logRows.concat(res.rows):res.rows
  render(card('Protokoll · '+logRows.length+' Ereignisse',bar(button('page','Alle Ereignisse','log')+button('logFile','Vollständig als JSON'))+
   table(['Zeit','Ereignis','Regel / Lead','Details'],logRows.map(x=>[h(time(x.at)),h(event[x.event]||x.event),h([data.rules.find(r=>r.id===x.rule_id)?.config.name,x.lead?label(x.lead):''].filter(Boolean).join(' · ')),'<details><summary>#'+h(x.id)+'</summary><pre>'+h(JSON.stringify(x.detail,null,2))+'</pre></details>']))+
   (res.rows.length===100?button('more','Weitere 100'):'') ))
 }
 async function run(k,v){
  if(['page','back','reload','history','historyRule','legacy','run'].includes(k)&&!discard())return
  if(k==='init'){
   if(!confirm('Leeres Marketingboard im Testbetrieb anlegen?'))return
   const seed=gwMarketingSeed()
   seed.ads=[];seed.plans=[];seed.tasks=[]
   for(const c of seed.channels)c.budget=0
   Object.assign(seed.config[0],{budget:0,reserve:0,pool:0})
   await ownerSessionCheck();safe()
   await ownerActionRpc('gw_marketing_board',{p_rev:0,p_state:seed});safe();return refresh()
  }
  if(k==='page'||k==='back'||k==='reload'){scope={};return refresh(k==='page'?v:page)}
  if(k==='filter'){query=val('query640');view=val('view640');return pipeline()}
  if(k==='lead'||k==='recover'){page='pipeline';return lead(v)}
  if(k==='saveLead')return saveLead()
  if(k==='csv')return download400(csv620([['Anfrage','Phase','Punkte','Potenzial EUR','Termin','Verlustgrund'],...matches.map(x=>[x.info.name,x.phase,x.score,decimal(x.info.potential640),x.info.follow,x.info.loss])]),'Vertrieb.csv')
  if(k==='month'){check600(/^\d{4}-\d\d$/.test(val('month640')),'Monat auswählen.');month=val('month640');return analytics()}
  if(k==='campaign')return campaign(v)
  if(k==='saveAd'){
   await write('campaign',{ad:current?.id,name:val('title640'),state:val('state640'),date:val('start640'),end:val('end640'),channel:val('channel640'),target:val('target640')})
   await refresh('ads');return 'Kampagnenplan gespeichert.'
  }
  if(k==='cost'||k==='budget'){
   await write(k,k==='cost'?{ad:val('ad640'),date:val('date640'),note:val('bill640'),cents:cents('cost640')}:
    {month,cents:cents('budget640'),reserve:cents('reserve640'),parts:Object.fromEntries(data.board.ads.map((a,i)=>[a.id,cents('part'+i)]))})
   await refresh();return 'Gespeichert.'
  }
  if(k==='report')return download400(csv620([['Anzeige','Budget EUR','Kosten EUR','Anfragen','Gewonnen','Verloren','Kosten pro Anfrage EUR','Kosten pro Gewinn EUR','Prognose Anfragen','Prognose Gewinne'],
   ...report640(data,month).rows.map(z=>[z.ad.name,decimal(z.budget),decimal(z.used),z.count,z.won,z.lost,z.cpl==null?'':decimal(z.cpl),z.cac==null?'':decimal(z.cac),z.forecast?.count,z.forecast?.wins])]),'Marketing-'+month+'.csv')
  if(k==='legacy'){dlg.close();start350();return}
  if(k==='edit'||k==='preset'){
   rule=data.rules.find(z=>z.id===v);config=structuredClone(rule?.config||def())
   if(k==='preset'){
    config.effect=v
    if(v==='task'){config.name='Rückruf planen';config.groups.push({mode:'all',terms:[{field:'linked',value:'true'},{field:'contact',value:'true'}]})}
    if(v==='notice'){config.name='Rückgewinnung prüfen';config.phase='Verloren';config.groups=[{mode:'all',terms:[{field:'follow',value:'true'}]}]}
   }
   return editor()
  }
  if(['term','group','drop','dropGroup'].includes(k)){
   sync();const [i,j]=v.split('-').map(Number)
   if(k==='group')config.groups.push(def().groups[0])
   if(k==='term')config.groups[i].terms.push({field:'linked',value:'true'})
   if(k==='dropGroup')config.groups.splice(i,1)
   if(k==='drop')config.groups[i].terms.splice(j,1)
   editor();el('rule640').dispatchEvent(new Event('input',{bubbles:true}));return
  }
  if(k==='simulate'){
   sync()
   if(rule?.enabled&&!confirm('Aktive Regel pausieren und neue Fassung simulieren?'))return
   simulation=await write('simulate',{rule:rule?.id,rev:rule?.rev,config})
   rule={id:simulation.rule,rev:simulation.rev}
   simulation.snapshot=JSON.stringify(config)
   const ready=simulation.hits.filter(x=>!x.seen&&x.eligible&&Date.parse(x.due)<=Date.now())
   editor()
   get('#simulation640').innerHTML=card('Simulation · '+simulation.hits.length+' Treffer',advice(ready.length+' aktuell ausführbar vor Tageslimit. Keine Aktionen ausgelöst. Die Regel bleibt bis zur Aktivierung pausiert.')+
    table(['Lead','Punkte','Ab','Stand'],simulation.hits.map(x=>[h(label(x.code)),x.score,h(time(x.due)),x.seen?'Schon verarbeitet':!x.eligible?'Zuweisung blockiert':Date.parse(x.due)>Date.now()?'Wartet':'Bereit']))+
    button('enable','Für den Testbetrieb aktivieren','',true))
   get('#simulation640').scrollIntoView({block:'start'});return 'Simulation gespeichert.'
  }
  if(k==='enable'||k==='pause'){
   const x=k==='enable'?rule:data.rules.find(z=>z.id===v)
   if(k==='enable'){sync();check600(simulation.snapshot===JSON.stringify(config),'Änderungen zuerst neu simulieren.')}
   if(!confirm(k==='enable'?'Diese Regel für bestehende und neue Testanfragen aktivieren?':'Regel und Eskalationen pausieren?'))return
   await write(k,{rule:x.id,rev:x.rev});await refresh('rules');return k==='enable'?'Regel aktiviert.':'Regel pausiert.'
  }
  if(k==='run'){
   if(!confirm('Alle aktivierten Vertriebsregeln jetzt ausführen?'))return
   const res=await write('run')
   await refresh('queue')
   return res.blocked?'Workflow-Zentrale pausiert.':res.failed?'Lauf zurückgerollt. Protokoll prüfen.':res.processed+' ausgeführt · '+res.errors+' Fehler · '+res.escalated+' eskaliert'
  }
  if(k==='resolve'||k==='retry'){
   const x=data.items[v];check600(val('memo'+v).length>=3,'Begründung ergänzen.')
   await write(k,{item:x.id,state:x.state,tries:x.tries,note:val('memo'+v)})
   await refresh('queue');return k==='retry'?'Für den nächsten Lauf vorgemerkt.':'Quittiert.'
  }
  if(k==='history'||k==='historyRule'){scope=k==='history'?{code:v}:{rule:v};page='log';return log()}
  if(k==='more')return log(true)
  if(k==='logFile'){
   const all=[]
   for(;;){
    const res=await rpc('log',{...scope,before:all.at(-1)?.id})
    all.push(...res.rows)
    if(res.rows.length<100)break
   }
   safe();download400(new Blob([JSON.stringify(all,null,2)],{type:'application/json'}),'Automatisierungsprotokoll.json')
  }
 }
 return {open,run}
}
