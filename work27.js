async function work27(op,data={}){
 const response=await fetch(base+'/rest/v1/rpc/gw_work27',{method:'POST',headers:{apikey:cfg.publishableKey,Authorization:'Bearer '+token,'Content-Type':'application/json'},cache:'no-store',body:JSON.stringify({p_op:op,p_data:data})})
 const result=await response.json()
 if(!response.ok)throw Error(result.message||'Sitzung oder Freigabe prüfen.')
 return result
}
;(()=>{
const E=esc,all=(a,f)=>(a||[]).map(f).join(''),money=c=>(Number(c)/100).toLocaleString('de-DE',{style:'currency',currency:'EUR'}),sum=(a,f)=>a.reduce((n,x)=>n+Number(f(x)||0),0)
const date=n=>new Date(Date.parse(berlinDate())+86400000*n).toISOString().slice(0,10)
const norm=x=>String(x||'').trim().toLowerCase().replace(/\s+/g,' ')
const label=j=>[j?.ord||j?.ref,j?.title,j?.region].filter(Boolean).join(' · ')
const btn=(a,t,id='')=>'<button type="button" class="alt" data-a="'+a+'" data-key="'+E(id)+'">'+E(t)+'</button>'
const app=(id,t)=>opButton(t,'erp_app',id,true),open=j=>opButton('Zur Akte','ops_case',j,true)
const chip=(v,c='')=>'<span class="w-tag '+c+'">'+E(v)+'</span>'
const group=(heading,body,expanded=false)=>'<details '+(expanded?'open':'')+'><summary>'+E(heading)+'</summary>'+body+'</details>'
const input=(k,t,v='',type='text',required=false)=>'<label>'+E(t)+'<input name="'+k+'" type="'+type+'" '+(required?'required ':'')+(type==='number'?'step="0.01" ':'')+'maxlength="200" value="'+E(v)+'"></label>'
const area=(t,v='',k='text')=>'<label class="wide">'+E(t)+'<textarea rows="5" maxlength="6000" name="'+k+'">'+E(v)+'</textarea></label>'
const select=(k,t,options,v)=>'<label>'+E(t)+'<select name="'+k+'">'+all(options,o=>{let [id,l]=Array.isArray(o)?o:[o,o];return '<option value="'+E(id)+'" '+(id===v?'selected':'')+'>'+E(l)+'</option>'})+'</select></label>'
const form=(kind,body,title,r={})=>'<form data-kind="'+kind+'" data-id="'+E(r.id||'')+'" data-rev="'+E(r.rev||0)+'"><div class="w-grid">'+body+'</div><button type="submit">'+E(title)+'</button></form>'
const grid=s=>'<div class="w-grid">'+s+'</div>',row=(l,v,b='')=>'<div class="w-row"><div><strong>'+E(l)+'</strong><div>'+v+'</div></div><div>'+b+'</div></div>'
const table=(cols,rows)=>'<div style="overflow:auto"><table class="erp-data-table"><thead><tr>'+all(cols,c=>'<th>'+E(c)+'</th>')+'</tr></thead><tbody>'+all(rows,r=>'<tr>'+all(r,c=>'<td>'+c+'</td>')+'</tr>')+'</tbody></table></div>'
const labels={today:'Heute',crm:'Kunden & Vorgänge',cash:'Zahlungsplanung',team:'Team & Übergabe',mail:'Post & Dokumente',prefs:'Anpassen'}
const cards={late:'Frist erreicht',sleep:'Ohne Aktivität',support:'Reklamationen',free:'Ohne Fallleitung',offer:'Angebot läuft aus',sos:'Offene SOS-Fälle',all:'Alle Vorgänge'}
const status=j=>{let active=j.stage!=='done',due=[j.followup_on,j.deadline,j.assigned_due,j.reminder].filter(Boolean).sort()[0]
return {due,late:due&&due<=date(0)&&(active||+j.tasks>0||!!j.reminder),sleep:active&&j.activity?.slice(0,10)<=date(-3),support:+j.tickets>0,free:active&&!j.assignee,offer:active&&!j.ord&&j.offer_end&&j.offer_end<=date(3),sos:active&&j.kind==='sos',all:true}}
function download(name,content,type='application/json'){
 const a=document.createElement('a');a.href=URL.createObjectURL(new Blob([content],{type}));a.download=name;a.click();setTimeout(()=>URL.revokeObjectURL(a.href),30000)
}
function csv(rows){return '\uFEFF'+rows.map(row=>row.map(x=>{let s=String(x??'');return '"'+(/^[\s]*[=+@-]/.test(s)?"'":'')+s.replaceAll('"','""')+'"'}).join(';')).join('\r\n')}
const reasons=j=>Object.keys(cards).filter(k=>k!=='all'&&j.flags[k])
class Hub extends HTMLElement{
 connectedCallback(){
 if(!profile?.owner)return
 this.page='today';this.filter='all';this.q='';this.job=this.getAttribute('job')||''
 this.onclick=e=>this.click27(e);this.onsubmit=e=>this.submit27(e)
 this.onchange=async e=>{if(!e.target.matches('[data-import27]'))return
 try{let file=e.target.files[0];if(!file)return
 if(file.size>24000||!/\.(txt|eml)$/i.test(file.name))throw Error('Nur kleine TXT- oder EML-Dateien verwenden.')
 let raw=await file.text();if(raw.length>6000||/content-type:\s*(multipart|text\/html)|content-transfer-encoding:\s*(base64|quoted-printable)|\u0000/i.test(raw))throw Error('Nur reiner Nachrichtentext wird unterstützt. Bitte den relevanten Text kopieren.')
 this.querySelector('[name=paste]').value=raw;this.querySelector('[data-matches]').innerHTML=''
 }catch(err){this.error(err)}}
 this.oninput=e=>{if(e.target.name==='paste')this.querySelector('[data-matches]').innerHTML='';if(e.target.name==='q'){this.q=e.target.value;this.list()}}
 this.ondragstart=e=>{this.drag=e.target.closest('[draggable]')?.dataset.widget}
 this.ondragover=e=>{if(this.drag&&e.target.closest('[draggable]'))e.preventDefault()}
 this.ondrop=e=>{let k=e.target.closest('[draggable]')?.dataset.widget;if(this.drag&&k){e.preventDefault();this.move(this.drag,this.order.indexOf(k));this.drag=null}}
 if(this.job){this.innerHTML=btn('detail','Arbeitsmappe öffnen · Kunden, Nachträge, Angebote und Verlauf',this.job);return}
 this.load()
 }
 async load(msg=''){
 let ticket=this.ticket=Symbol();const account=token
 this.innerHTML='<p role="status">Arbeitsübersicht wird geladen …</p>'
 try{let [data,detail]=await Promise.all([work27('overview'),this.job?work27('detail',{job:this.job}):null])
 if(!this.isConnected||ticket!==this.ticket||account!==token)return
 this.d=data;this.x=detail;this.layout=data.layout?.data||{};this.order=[...new Set([...(this.layout.order||[]),...Object.keys(cards)])].filter(k=>Object.hasOwn(cards,k))
 this.d.cases.forEach(j=>{j.reminder=data.reminders.filter(r=>r.job===j.id).map(r=>r.due).sort()[0];j.flags=status(j)})
 this.draw(msg)
 }catch(e){this.innerHTML='<p role="alert">'+E(e.message)+'</p>'+btn('reload','Neu laden')+(this.hasAttribute('job')?'':btn('reset','Zur Übersicht'))}}
 find(id){return this.d.cases.find(j=>j.id===id)}
 draw(msg=''){
 const wrap=this.hasAttribute('job')
 this.innerHTML='<section class="w-panel">'+(wrap?btn('collapse','Arbeitsmappe schließen'):('<div class="w-head"><div><small>GEWERKORA · '+E(berlinDate())+'</small><h2>Arbeitsübersicht</h2></div>'+btn('reload','Aktualisieren')+'</div><nav>'+all(Object.entries(labels),([k,t])=>k===this.page&&!this.job?chip(t,'green'):btn('page',t,k))+'</nav>'))+'<p role="status">'+E(msg)+'</p>'+(this.job?this.detail():this[this.page]())+'</section>'
 if(!this.job&&['today','crm'].includes(this.page))this.list()
 }
 today(){let d=this.d
 return '<p>Aktive Akten einschließlich Testdaten. Ein Vorgang kann mehrere Hinweise haben.</p>'+grid(all(this.order.filter(k=>!(this.layout.hide||[]).includes(k)),k=>'<button type="button" class="w-tile '+(k===this.filter?'picked':'')+'" data-a="filter" data-key="'+k+'">'+E(cards[k])+'<strong>'+d.cases.filter(j=>j.flags[k]).length+'</strong></button>'))+
 '<p>'+all(this.layout.fav,id=>{let x=erpApps.find(i=>i[0]===id);return x?app(x[0],x[1]):''})+'</p>'+
 group('Unterlagen, Prüfungen und Betrieb · '+(d.checks.length+d.queue+d.files+d.questions+d.invites),row('Team',chip(d.queue+' Freigaben')+chip(d.files+' Unterlagen')+chip(d.invites+' Einladungen prüfen'),app('r26_team','Team')+app('team','Einladungen'))+row('Wissen',chip(d.questions+' unbeantwortete Fragen'),app('r26_help','FAQ öffnen'))+row('Letzter Sicherungsnachweis',E(d.backups||'Noch kein Nachweis hinterlegt'),app('erp_capacity','Infrastruktur'))+all(d.checks,x=>row(x.name,E(x.title)+chip(x.due,x.due<date(0)?'red':'amber'))))+
 this.search()}
 crm(){return '<p>Gemeinsame Kundennummern werden erst nach deiner Zuordnung gruppiert. Ein übereinstimmender Kontakt ist nur ein Prüfhinweis.</p>'+this.search()}
 search(){return '<div class="w-row">'+input('q','Suche nach Kundenkennung, Vorgang, Ort oder Mitarbeiter',this.q,'search')+btn('filter','Alle Vorgänge','all')+'</div><div data-list></div>'}
 list(){let rows=this.d.cases.filter(j=>j.flags[this.filter]&&norm([label(j),j.ref,j.client,j.assignee].join(' ')).includes(norm(this.q))).sort((a,b)=>Number(b.flags.sos)-Number(a.flags.sos)||Number(b.flags.late)-Number(a.flags.late)||(a.flags.due||'z').localeCompare(b.flags.due||'z'))
 let line=j=>row(label(j),all(reasons(j),k=>chip(cards[k],['sos','late','support'].includes(k)?'red':'amber'))+'<p>'+E([j.assignee,j.flags.due,j.next_action].filter(Boolean).join(' · '))+'</p>',btn('detail','Arbeitsmappe',j.id)+open(j.id))
 const groups=new Map;for(let j of rows){let key=norm(j.client)||j.id;if(!groups.has(key))groups.set(key,[]);groups.get(key).push(j)}
 this.querySelector('[data-list]').innerHTML=chip(rows.length+' · '+cards[this.filter])+(this.page==='crm'?all([...groups.values()],g=>{let bills=this.d.bills.filter(b=>g.some(j=>j.id===b.job));return group((g[0].client||'Nicht zugeordnet · '+g[0].title)+' · '+g.length+' Vorgänge · '+g.filter(j=>j.ord).length+' Aufträge',chip('Testrechnungen '+money(sum(bills,b=>b.gross)))+chip('Testzahlungen '+money(sum(bills,b=>b.paid)))+all(g,line))}):all(rows,line))+(rows.length?'':'<p>Keine passenden Vorgänge.</p>')}
 prefs(){return form('layout','<div class="wide"><h3>Kennzahlen anordnen</h3><p>Verschiebe die Zeilen oder verwende die Pfeile. Abgewählte Kacheln werden ausgeblendet.</p><div data-sort>'+all(this.order,k=>'<div draggable="true" data-widget="'+k+'" class="w-row"><label><input type="checkbox" name="show" value="'+k+'" '+((this.layout.hide||[]).includes(k)?'':'checked')+'> '+E(cards[k])+'</label><div>'+btn('up','↑',k)+btn('down','↓',k)+'</div></div>')+'</div><h3>Favoriten</h3></div>'+all(erpApps.filter(x=>x[0]!=='erp_hub27'),x=>'<label><input type="checkbox" name="fav" value="'+E(x[0])+'" '+((this.layout.fav||[]).includes(x[0])?'checked':'')+'> '+E(x[1])+'</label>'),'Ansicht speichern',this.d.layout||{})}
 move(key,pos){let i=this.order.indexOf(key);if(i<0||pos<0||pos>=this.order.length)return;this.order.splice(i,1);this.order.splice(pos,0,key);let root=this.querySelector('[data-sort]');this.order.forEach(k=>root.append(root.querySelector('[data-widget="'+k+'"]')))}
 bills(){return this.d.bills.map(b=>({...b,left:+b.gross-Number(b.paid)})).sort((a,b)=>(a.due||'z').localeCompare(b.due||'z'))}
 cash(){let bills=this.bills(),openItems=bills.filter(b=>b.left>0),forecast=[['Überfällig','',date(-1)],['Heute bis Tag 7',date(0),date(7)],['Tag 8 bis 30',date(8),date(30)],['Später',date(31),'9999'],['Ohne Termin',null,null]]
 return '<h3>Offene Testforderungen</h3><p>Fälligkeiten aus nicht stornierten Testrechnungen abzüglich erfasster Teilzahlungen. Keine Bankbewegungen oder Zahlungsgarantie.</p>'+grid(all(forecast,([t,a,z])=>'<div class="w-tile">'+E(t)+'<strong>'+money(sum(openItems.filter(b=>a===null?!b.due:b.due&&b.due>=a&&b.due<=z),b=>b.left))+'</strong></div>'))+group('Liquidität für 30 Tage planen','<div data-plan27><p>Lokale Szenariorechnung in Euro. Eingaben werden nicht gespeichert.</p>'+grid(input('opening','Anfangsbestand',0,'number')+input('costs','Geplante Ausgaben',0,'number')+input('reserve','Rückstellungen',0,'number'))+btn('cashplan','Szenarien berechnen')+'<div role="status" data-estimate></div></div>')+btn('csv','Testdaten als CSV')+app('finance_review','Finanzcockpit')+table(['Beleg','Fällig','Brutto','Bezahlt','Rest','Aktion'],bills.map(b=>[E(b.num),E(b.due||'–'),money(b.gross),money(b.paid),chip(money(b.left),b.left<0||b.left>0&&b.due&&b.due<date(0)?'red':'green'),this.find(b.job)?btn('detail','Prüfen',b.job):'Archiv']))}
 team(){return app('r26_people','Rechte')+app('r26_team','Teamstruktur')+all(this.d.team,m=>group(m.name+' · '+(m.position||'Rolle offen')+' · '+(m.active?'Aktiv':'Gesperrt'),chip(m.lessons+' / 8 Praxisübungen')+chip(m.assigned+' Zuweisungen')+chip(m.open_tasks+' offene Aufgaben')+(m.active?form('handover',select('target','Übergabe an',[['','Bitte wählen'],...this.d.team.filter(t=>t.active&&t.released&&t.uid!==m.uid).map(t=>[t.uid,t.name])])+'<p>Alle Akten, Phasen und offenen Aufgaben übergeben. Persönliche Unterlagen bleiben getrennt. Das alte Konto verliert den Teamzugang. Zielrechte bitte vorab prüfen.</p>','Übergabe und Sperre prüfen',{id:m.uid}):'')))}
 mail(){return '<h3>Referenzen zuordnen</h3><p>Füge einen Testnachrichtentext oder aus einer Datei kopierten Text ein. Die Suche läuft im Browser. Vor dem Speichern die Zuordnung und den Absender prüfen.</p><label>Lokale Textdatei · UTF-8, max. 6.000 Zeichen<input type="file" accept=".txt,.eml,text/plain,message/rfc822" data-import27></label>'+area('Text mit Anfrage- oder Auftragsnummer','', 'paste')+btn('match','Akte finden')+'<div data-matches></div><h3>Offene Wiedervorlagen</h3>'+all(this.d.reminders.sort((a,b)=>a.due.localeCompare(b.due)),r=>this.find(r.job)?row(r.title,chip(r.due,r.due<=date(0)?'red':'')+E(label(this.find(r.job))),btn('detail','Öffnen',r.job)):'')}

 detail(){const j=this.find(this.job),x=this.x;if(!j||!x)return 'Akte nicht verfügbar.'
 let p=x.records.find(r=>r.kind==='profile'),v=p?.data||{},rel=this.d.cases.filter(c=>c.id!==j.id&&(c.parent===j.id||c.id===j.parent||j.parent&&c.parent===j.parent||j.client&&norm(c.client)===norm(j.client))),next=x.progress.find(s=>!s.done)
 const notes=x.records.filter(r=>!['profile','risk','task','exception','ended'].includes(r.kind))
 const opts=[['','Kein Hauptauftrag'],...this.d.cases.filter(c=>c.id!==j.id&&!c.parent).map(c=>[c.id,label(c)])]
 const suggest=next?next.title+(next.pilot_block?' · Pilotregel beachten':''):'Prüfung abgeschlossen'
 const types={contact:'Ansprechpartner',amendment:'Nachtrag',draft:'Mailentwurf',record:'Vermerk / Posteingang'}
 const build=(kind,r={})=>{
 let b=r.data||{},fixed=kind==='amendment'&&r.id
 if(fixed)return '<p>'+E(b.text)+'</p>'+chip(b.amount+' €')+chip('Pflichtaufgabe · '+b.due)+open(j.id)
 return form(kind,input('title',kind==='contact'?'Name':'Betreff',b.title||'','text',true)+(kind==='contact'?input('role','Funktion',b.role)+input('phone','Telefon',b.phone,'tel'):'')+(['draft','contact','record'].includes(kind)?input('email',kind==='record'?'Absender':'E-Mail',b.email,'email'):'')+(kind==='amendment'?input('amount','Änderung in Euro',b.amount,'number',true):select('state','Stand',['Offen','In Prüfung','Erledigt','Verworfen'],b.state))+input('due','Frist / Wiedervorlage',b.due,'date',kind==='amendment')+area(kind==='draft'?'Entwurf · kein Versand':'Notiz',b.text),kind==='amendment'?'Nachtrag mit Pflichtaufgabe anlegen':'Speichern',r)}
 const cmp=x.offers.sort((a,b)=>a.basis.localeCompare(b.basis)||a.amount_cents-b.amount_cents)
 const today=bij=>bij&&bij<date(0)
 const offers=table(['Betrieb','Preisart','Betrag','Leistungsumfang','Zeitraum','Hinweise'],cmp.map(o=>{
 let issues=[],b=x.budget||{},cap=b.max_cents||b.min_cents
 if(o.basis!==b.basis||!cap)issues.push('Budget nicht vergleichbar')
 else if((b.mode==='fixed'||b.max_cents)&&+o.amount_cents>+cap)issues.push('Über Budget')
 if(o.basis==='unknown')issues.push('Preisart offen')
 if(today(o.valid_until))issues.push('Abgelaufen')
 if(!o.valid_until)issues.push('Gültigkeit offen')
 if(o.qualification!=='reviewed')issues.push('Qualifikation prüfen')
 if(o.capacity!=='available')issues.push('Kapazität prüfen')
 if(o.end_on&&b.end&&o.end_on>b.end)issues.push('Nach Wunschende')
 return [E(o.name)+' · '+E(o.reference),E(({gross:'Brutto',net:'Netto',unknown:'Unbekannt'})[o.basis]),money(o.amount_cents),E(o.description),E([o.start_on,o.end_on].filter(Boolean).join(' – ')),all(issues,t=>chip(t,'amber'))||chip('Manuell abgleichen','green')]}))
 let firms=x.firms.map(f=>({...f,score:(f.nearby?3:0)+Math.min(+f.uses,3)+Number(f.rating||0)-(f.expired?5:0)-(f.risk==='Zurückstellen'?20:0)})).sort((a,b)=>b.score-a.score)
 let matching='<p>Sortierung nach Erfahrung am selben Ort, bisherigen Verknüpfungen und Bewertung. Veraltete Zertifikate und zurückgestellte Betriebe werden nach hinten sortiert. Gewerk und freie Kapazität separat prüfen.</p>'+all(firms,f=>group(f.name+' · '+(f.risk||'Prüfung offen')+(f.linked?' · bereits zugeordnet':''),chip(f.uses+' Vorgänge')+chip(f.nearby?'Region bekannt':'Region prüfen')+chip(f.rating?f.rating+' / 5':'Keine Bewertung')+(f.expired?chip('Nachweis abgelaufen','red'):'')+form('risk',input('title','Begründung','','text',true)+select('state','Hinweis für alle Akten',['Prüfen','Zurückstellen','Geprüft'],f.risk)+'<input type="hidden" name="firm" value="'+E(f.id)+'">','Hinweis speichern')+(!f.linked&&!f.expired&&f.risk!=='Zurückstellen'?btn('reuse','Als Kandidaten übernehmen',f.id):'')))
 let timeline=[...x.history,...notes.map(r=>({at_time:r.changed,kind:types[r.kind],title:r.data.title}))].sort((a,b)=>b.at_time.localeCompare(a.at_time))
 return '<h3>'+E(label(j))+'</h3>'+(!this.hasAttribute('job')?open(j.id):'')+btn('export','Aktenübersicht herunterladen')+
 row('Prozess · '+x.progress.filter(s=>s.done).length+' / '+x.progress.length,chip(suggest,'green')+E(next?.guide||'')+all(reasons(j),k=>chip(cards[k],'amber')),app('r26_help','Hilfe'))+
 group('Zeitlich begrenzte Rechte', '<p>Nur in dieser Akte innerhalb des zugewiesenen Bereichs. Das Sonderrecht ersetzt das reguläre Schrittrecht bis zum Enddatum, längstens 31 Tage. Eine Profiländerung beendet die Ausnahme. Finanzschritte bleiben ausgeschlossen.</p>'+all(x.records.filter(r=>r.kind==='exception'),r=>{let b=r.data,m=this.d.team.find(t=>t.uid===b.person);return row((m?.name||'Inaktiv')+' · '+b.step+' · '+b.title,chip(b.start+' – '+b.end)+chip(!m?.released||String(m.version)!==String(b.profile)||b.end<date(0)?'Beendet':({none:'Gesperrt',read:'Lesen',submit:'Zur Prüfung'})[b.level]),btn('cancel','Zurücksetzen',r.id))})+form('exception',select('person','Person',[['','Auswählen'],...this.d.team.filter(t=>t.active&&t.released).map(t=>[t.uid,t.name])])+select('step','Schritt',x.progress.filter(s=>s.ord<27||s.ord>31).map(s=>[s.ord,s.ord+' · '+s.title]))+select('level','Zugriff',[['read','Lesen'],['submit','Zur Prüfung'],['none','Sperren']])+input('start','Beginn',date(0),'date',true)+input('end','Ende',date(1),'date',true)+input('title','Begründung','','text',true),'Sonderrecht speichern'))+
 group('Nächste Aufgabe',form('task',input('title','Pflichtaufgabe',next?.title||'Nachbetreuung prüfen','text',true)+input('due','Fällig am',date(j.kind==='sos'?0:2),'date',true),'Aufgabe in der Akte anlegen'))+
 group('Kunde und Teilaufträge · '+(j.client||x.contact||'Zuordnung offen'),'<p>Eine gemeinsame interne Kundenkennung gruppiert Akten. Portalzugänge und Verträge bleiben unverändert.</p>'+form('profile',input('client','Interne Kundenkennung',j.client)+select('parent','Zugehöriger Hauptauftrag',opts,j.parent)+select('class','Kundentyp',['Neu','Bestandskunde','Stammkunde','Partner'],v.class)+area('Betreuung und Vereinbarungen',v.text),'Zuordnung speichern',p)+all(rel,c=>row(label(c),chip(c.parent===j.id?'Teilauftrag':c.id===j.parent?'Hauptauftrag':'Verknüpft'),open(c.id)))+all(x.duplicates.map(id=>this.find(id)).filter(Boolean),c=>row(label(c),chip('Kontakt stimmt überein · prüfen','amber'),open(c.id))))+
 group('Kontakte, Nachträge und Schriftverkehr · '+notes.length,all(Object.entries(types),([kind,t])=>group('+ '+t,build(kind)))+btn('generate','Rückfrage vorbereiten')+btn('supplier','Kapazität anfragen · Entwurf')+'<div data-draft></div>'+all(notes,r=>group(types[r.kind]+' · '+r.data.title+' · '+(r.data.state||r.data.due||''),build(r.kind,r))))+
 group('Angebotsvergleich · '+cmp.length,(cmp.length?offers:'Noch keine intern erfassten Angebote.')+'<p>Nur Angebote mit identischer Preisart und vergleichbarem Leistungsumfang gegenüberstellen.</p>')+
 group('Fachbetriebe aus früheren Aufträgen · '+firms.length,matching)+
 group('Verlauf · '+timeline.length,all(timeline,r=>row(r.kind,E(r.title),chip(r.at_time.slice(0,10)))))}
 error(e){let out=this.querySelector('[role=status]');if(out){out.textContent=e.message;out.scrollIntoView({block:'center'})}}
 async click27(e){
 const b=e.target.closest('[data-a]');if(!b||this.pending)return
 e.preventDefault();e.stopPropagation()
 const a=b.dataset.a,id=b.dataset.key
 try{
 if(a==='collapse'){this.connectedCallback();return}
 if(a==='page'){this.page=id;this.job='';this.q='';this.filter='all';this.draw();return}
 if(a==='reload')return this.load()
 if(a==='reset'){this.job='';this.page='today';this.q='';this.filter='all';return this.load()}
 if(a==='filter'){this.filter=id;this.draw();return}
 if(a==='detail'){this.job=id;return this.load()}
 if(a==='up'||a==='down'){this.move(id,this.order.indexOf(id)+(a==='up'?-1:1));return}
 if(a==='match'){
 let val=this.querySelector('[name=paste]').value,refs=new Set(val.toUpperCase().match(/\b(?:AN|AU)-\d{4}-\d{6,}\b/g)||[])
 const hits=this.d.cases.filter(j=>refs.has(j.ord)||refs.has(j.ref))
 const h=hints27(val)
 this.querySelector('[data-matches]').innerHTML=all([h.subject,h.mail,h.amount,h.deadline].filter(Boolean),v=>chip(v))+(all(hits,j=>row(label(j),chip('Unbestätigter Treffer'),btn('route','Zuordnung prüfen',j.id)))||'Keine vollständige Referenz in den aktiven Akten gefunden.');return}
 if(a==='route'){
 let val=this.querySelector('[name=paste]').value;if(!confirm('Testnachricht in der Akte „'+label(this.find(id))+'“ als Vermerk speichern?'))return
 b.disabled=true;await work27('save',{kind:'record',job:id,data:{email:hints27(val).mail,title:hints27(val).subject||val.split('\n')[0].trim().slice(0,140)||'Posteingang',text:val,state:'Offen',due:date(1)}});this.job=id;return this.load('Zuordnung gespeichert.')}
 if(a==='cashplan'){let f=this.querySelector('[data-plan27]'),values=['opening','costs','reserve'].map(k=>Number(f.querySelector('[name="'+k+'"]').value));if(values.some(x=>!Number.isFinite(x)||x<0))throw Error('Bitte positive Beträge angeben.')
 const [opening,costs,reserve]=values.map(x=>Math.round(x*100)),due=sum(this.bills().filter(b=>b.left>0&&b.due>=date(0)&&b.due<=date(30)),b=>b.left),safe=opening-costs-reserve
 f.querySelector('[data-estimate]').innerHTML=chip('Ohne weitere Eingänge '+money(safe),safe<0?'red':'green')+chip('Mit fristgerechten Eingängen '+money(safe+due),safe+due<0?'red':'green')+'<p>Forderungen mit Termin heute bis Tag 30 · '+money(due)+'. Überfällige Posten und unbestätigte künftige Aufträge bleiben außen vor.</p>';return}
 if(a==='csv'){download('Testforderungen-'+date(0)+'.csv',csv([['Beleg','Datum','Fälligkeit','Bruttocent','Bezahlt in Cent','Rest in Cent'],...this.bills().map(b=>[b.num,b.issued,b.due,b.gross,b.paid,b.left])]),'text/csv');return}
 if(a==='export'){let j=this.find(this.job);download('Aktenstand-'+(j.ord||j.ref||j.id)+'.json',JSON.stringify({erstellt:new Date(),vorgang:j,verlauf:this.x.history,einträge:this.x.records,angebote:this.x.offers,schritte:this.x.progress.map(s=>({schritt:s.title,erledigt:s.done,zeit:s.recorded_at}))},null,2));return}
 if(a==='cancel'){if(confirm('Reguläres Rollenrecht wiederherstellen?')){await work27('cancel_access',{job:this.job,id});return this.load('Zurückgesetzt.')}return}
 if(a==='reuse'){if(!confirm('Betrieb als Kandidaten übernehmen? Es wird keine Nachricht versendet.'))return
 await ownerSessionCheck();await ownerActionRpc('gw_erp_partner_master_write',{p_job:this.job,p_master:id,p_action:'reuse',p_data:{master_choice:id,confirmed:true}});return this.load('Kandidat übernommen. Akte zum Abgleich neu öffnen.')}
 if(a==='generate'||a==='supplier'){
 let j=this.find(this.job),next=this.x.progress.find(x=>!x.done),body=a==='supplier'?'Können Sie für das Vorhaben „'+j.title+'“ in '+j.region+' einen Ausführungszeitraum nennen? Bitte teilen Sie uns mit, welche Unterlagen Sie für ein Angebot benötigen.':'wir möchten die nächsten Schritte für „'+j.title+'“ mit Ihnen abstimmen. Wann sind Sie für einen kurzen Rückruf erreichbar?'
 this.querySelector('[data-draft]').innerHTML=form('draft',input('title','Betreff',(j.ord||j.ref||'Projekt')+' · '+(a==='generate'?'Rückfrage':'Verfügbarkeit'),'text',true)+input('email','Empfänger','','email')+input('due','Nachfassen',date(3),'date')+area('Entwurf · vor Verwendung prüfen','Guten Tag,\n\n'+body+'\n\nFreundliche Grüße\nGewerkora')+'<p>Interner Hinweis · '+E(next?.guide||'Abschluss prüfen')+'</p>','Entwurf speichern');return}
 }catch(err){b.disabled=false;this.error(err)}}
 async submit27(e){let f=e.target;if(!f.dataset.kind)return;e.preventDefault();e.stopPropagation();if(this.pending)return
 let raw=new FormData(f),data=Object.fromEntries(raw),{kind,id,rev}=f.dataset
 let payload={kind,id,rev,job:this.job,data},op='save'
 if(kind==='layout')payload.data={title:'Ansicht',order:this.order,hide:this.order.filter(k=>!raw.getAll('show').includes(k)),fav:raw.getAll('fav')}
 if(kind==='profile')data.title='Kundenprofil'
 if(kind==='handover'){
 let m=this.d.team.find(x=>x.uid===id),to=this.d.team.find(x=>x.uid===data.target);if(!to){this.error(Error('Zuerst ein freigegebenes Zielkonto auswählen.'));return}
 if(!to||!confirm(m.name+' für das Team sperren und '+m.assigned+' Zuweisungen und '+m.open_tasks+' offene Aufgaben an '+to.name+' übergeben?'))return
 op='handover';payload={id,target:data.target,count:m.assigned}}
 this.pending=true
 try{await work27(op,payload);await this.load(kind==='amendment'?'Nachtrag angelegt. Abschluss erst nach Klärung der Pflichtaufgabe.':'Gespeichert.')}catch(err){this.error(err)}finally{this.pending=false}
 }
}
customElements.define('gw-hub',Hub)
})();



