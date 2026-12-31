(()=>{
const steps=[["1","1","Anfrageeingang","request","Anfrage erfasst","Vorgang mit Titel, Gewerk, Beschreibung und Ort muss tatsächlich in der Datenbank vorhanden sein."],["2","1","Anfrageeingang","inquiry_number","Anfragenummer vergeben","Die Nummer wird automatisch aus der Vorgangsnummerierung übernommen."],["3","1","Anfrageeingang","contact","Kontaktdaten aufgenommen","Name und erreichbaren Kontakt erfassen; bloße Existenz ist noch keine Identitätsprüfung."],["4","2","Anfrageprüfung","customer_review","Kundendaten geprüft","Identität und Erreichbarkeit plausibilisieren, Rückfragen klären und Ergebnis dokumentieren."],["5","2","Anfrageprüfung","scope_review","Leistungsumfang geklärt","Gewerk, Leistungsbeschreibung und Ort mit dem Auftraggeber klären."],["6","2","Anfrageprüfung","budget_review","Budget und Termine geklärt","Budget, Starttermin und Frist bestätigen oder begründet als noch offen vereinbaren."],["7","2","Anfrageprüfung","lv_created","Leistungsverzeichnis erstellt","Kundenanforderungen und mindestens eine konkrete Leistungsposition im Leistungsverzeichnis erfassen."],["8","2","Anfrageprüfung","lv_review","Leistungspositionen auf Vollständigkeit geprüft","Mengen, Materialien, Ausschlüsse und offene Fragen kontrollieren. Unbekannte Angaben ausdrücklich kennzeichnen."],["9","2","Anfrageprüfung","lv_customer","Kundenanforderungen bestätigt","Tatsächliche Abstimmung mit dem Kunden dokumentieren; keine automatische Zustimmung."],["10","2","Anfrageprüfung","lv_approved","Leistungsverzeichnis intern freigegeben","Nach Vollständigkeitsprüfung und Kundenabstimmung aktuelle Version intern freigeben. Kein externer Versand."],["11","3","Fachbetriebsrecherche","candidates","Geeignete Fachbetriebe erfasst","Mindestens einen passenden Fachbetrieb im Vorgang recherchieren und zuordnen."],["12","3","Fachbetriebsrecherche","qualification_review","Qualifikationen geprüft","Mindestens einen geeigneten Betrieb mit geprüftem Nachweis erfassen; die fachliche Eignung zusätzlich prüfen."],["13","3","Fachbetriebsrecherche","capacity","Verfügbarkeit bestätigt","Beim geeigneten, geprüften Betrieb die bestätigte Kapazität mit tatsächlicher Rückmeldung dokumentieren."],["14","4","Kontaktaufnahme","contacted","Kontaktaufnahme dokumentiert","Tatsächlichen Kontakt mit Fachbetrieb, Datum und Inhalt dokumentieren. Ein Entwurf reicht nicht."],["15","4","Kontaktaufnahme","response","Rückmeldungen dokumentiert","Tatsächliche Rückmeldungen mit Datum und Inhalt festhalten."],["16","4","Kontaktaufnahme","offers","Angebot hinterlegt","Mindestens ein tatsächlich erhaltenes Angebot erfassen. Eigene Entwürfe sind keine erhaltenen Angebote."],["17","5","Angebotsvergleich & Auswahl","compare","Angebote verglichen","Preis, Leistungsumfang, Qualifikation und Kapazität vergleichen; bei Einzelangebot Auswahl begründen."],["18","5","Angebotsvergleich & Auswahl","decision","Kundenentscheidung dokumentiert","Auswahlentscheidung des Kunden mit Nachweis festhalten. Keine automatische Auftragsvergabe."],["19","6","Auftrag & Verträge","order_number","Auftragsnummer vergeben","Anfrage intern in einen Auftrag übernehmen oder manuell anlegen."],["20","6","Auftrag & Verträge","contract_review","Vertragsgrundlagen geprüft","Vermittlungsbedingungen, Rollen und erforderliche Unterlagen prüfen und intern dokumentieren; keine rechtliche Freigabe."],["21","6","Auftrag & Verträge","fee","Vergütung geplant","Gebührenschuldner, Bruttobetrag und Bedingungen im Vergütungsentwurf hinterlegen."],["22","7","Auftragsbegleitung","schedule","Termine abgestimmt","Verbindliche Ausführungstermine und Zuständigkeit mit den Beteiligten abstimmen und dokumentieren."],["23","7","Auftragsbegleitung","monitor","Leistungsfortschritt dokumentiert","Rückmeldungen, Abweichungen und nächste Schritte nachvollziehbar dokumentieren."],["24","7","Auftragsbegleitung","support","Offene Supportfälle geklärt","Offene Beschwerden und Supportfälle prüfen; auch bei keinem Fall ausdrücklich bestätigen."],["25","8","Leistungsabschluss","success","Vermittlungserfolg bestätigt","Vereinbarte Erfolgsbedingungen anhand von Rückmeldung und Nachweis prüfen."],["26","8","Leistungsabschluss","proof","Abschlussnachweise vorhanden","Aktuellen Vermittlungs-, Leistungsnachweis oder Abschlussbericht erstellen und intern prüfen."],["27","9","Rechnung & Zahlung","invoice","Rechnung generiert","Nur aktive, verknüpfte Testrechnung; Storno oder Widerruf öffnet den Schritt erneut."],["28","9","Rechnung & Zahlung","approval","Rechnung freigegeben","Original-PDF prüfen und in der Auftragsakte freigeben."],["29","9","Rechnung & Zahlung","sent","Testversand dokumentiert","Erfolgreichen Testversand oder ausdrücklich dokumentierten manuellen Testversand prüfen. Kein echter Kundenversand."],["30","9","Rechnung & Zahlung","paid","Zahlung vollständig erfasst","Zahlung im Testledger vollständig erfassen. Teilzahlung reicht nicht."],["31","9","Rechnung & Zahlung","commission","Provision kontrolliert","Freigegebenen und vollständig bezahlten Testbetrag mit der Provisionsübersicht abgleichen und bestätigen."],["32","10","Endgültiger Abschluss","tasks","Keine offenen Pflichtaufgaben","Alle offenen Vorgangsaufgaben erledigen. Aufgaben dürfen nicht einfach als Nachweis der Prozessphase gelten."],["33","10","Endgültiger Abschluss","report","Abschlussdokumentation erstellt","Aktuellen Abschlussbericht intern prüfen; ungeprüfte Dokumententwürfe bereinigen."],["34","10","Endgültiger Abschluss","internal_stage","Interne Bearbeitung beendet","Erst nach Prüfung aller operativen Aufgaben die interne Phase auf Erledigt setzen."],["35","10","Endgültiger Abschluss","closed","Abschlussprüfung bestätigt","Alle Pflichtschritte und Abschlussbedingungen prüfen und die interne Abschlussprüfung bestätigen."]]
const roles={
'Vertrieb':['1-18,20,22,25','1,4,5,6,9,14,15','7,16,18,19'],
'Buchhaltung':['2,6,16,18-21,25-35','31','21,33'],
'Auftragsmanagement':['1-35','1,3-26,31-35',''],
'Teamleitung':['1-35','22-25,34,35','', '1,4-21,26,31,33'],
'Recherche':['1,7,11-16','11,13,14,15','12,16'],
'Kundenservice':['1-10,15,18,22-26','1,4,5,9,24','6,22'],
'Disposition':['1-3,7,11-26,32','13-15,22,23','19,24'],
'Einkauf':['1,5-18','11-17','18'],
'Angebotsprüfung':['1,5-18','8,12,17','18'],
'Projektleitung':['1-26,32-35','5-10,17-26,33-35','', '11-16'],
'Qualitätssicherung':['1,5-13,17,20,22-26,32-35','8,12,23-26','33,35'],
'Abrechnung':['2,6,16-21,25-33','21,31','33'],
'Controlling':['2,6,16-21,25-35','','','31'],
'Marketing':['1,2','',''],
'Personal':['','',''],
'Assistenz':['1-10,22-24,32','1,4,5','7,22'],
'Externer Partner':['1,5,7,22-26','','23,26']}
const levels={none:'Kein Zugriff',read:'Lesen',submit:'Zur Prüfung',approve:'Nur prüfen',direct:'Bearbeiten'}
function recommend(role){let parts=roles[role].map(s=>s.split(',').flatMap(v=>{let [a,b=a]=v.split('-').map(Number);return Array.from({length:b-a+1},(_,i)=>a+i)}));return steps.map(([n])=>['approve','direct','submit','read','none'][[3,1,2,0,4].findIndex(i=>i===4||parts[i]?.includes(+n))])}
const phases=Object.fromEntries([[0,'Ganze Akte'],...steps.map(s=>[s[1],s[1]+' · '+s[2]])])
const E=v=>esc(String(v??'')),keys=Object.keys,each=(a,f)=>(a||[]).map(f).join(''),opts=a=>Object.fromEntries(a.map(v=>[v,v]))
const btn=(a,t,v='')=>'<button type="button" data-do="'+a+'" data-val="'+E(v)+'">'+E(t)+'</button>'
const field=(k,l,t='text',v='',req=false)=>'<label>'+E(l)+'<input name="'+E(k)+'" type="'+t+'" '+(req?'required ':'')+(t==='checkbox'?(v?'checked':''):'value="'+E(v)+'"')+'></label>'
const sel=(k,l,o,v='',req=false)=>'<label>'+E(l)+'<select name="'+E(k)+'" '+(req?'required':'')+'>'+each(Object.entries(o),([id,n])=>'<option value="'+E(id)+'" '+(String(v)===id?'selected':'')+'>'+E(n)+'</option>')+'</select></label>'
const form=(a,s,t='Speichern',id='')=>'<form data-op="'+a+'" data-id="'+E(id)+'"><div class="rg">'+s+'</div><button type="submit">'+E(t)+'</button></form>'
const box=(t,s)=>'<article><h3>'+E(t)+'</h3>'+s+'</article>', badge=(t,i=0)=>'<span class="b b'+i+'">'+E(t)+'</span>'
const pretty=v=>'<pre>'+E(JSON.stringify(v,null,2))+'</pre>'
const tabs={r26_people:'Benutzer & Rechte',r26_team:'Team & Freigaben',r26_jobs:'Auftragsakten',r26_profile:'Mein Konto',r26_learn:'Einarbeitung',r26_help:'FAQ & Prozesse'}
const types=['Angestellt','Minijob','Ausbildung','Selbstständig','Partnerunternehmen']
const account=['Stammdaten','Bankverbindung','Unternehmen','Unterlagen','Einstellungen']
const api=async(op,d={})=>{
 if(!token)throw Error('Anmeldung erforderlich')
 const res=await fetch(base+'/rest/v1/rpc/gw_team_26',{method:'POST',headers:{apikey:cfg.publishableKey,Authorization:'Bearer '+token,'Content-Type':'application/json'},cache:'no-store',body:JSON.stringify({p_op:op,p_data:d})})
 const v=await res.json();if(!res.ok)throw Error(v.message||'Keine Berechtigung');return v}
class Team extends HTMLElement{
 static catalog580(){return steps.map(row=>row.slice(0,5))}
 connectedCallback(){this.page=this.getAttribute('page');this.accountSection=0;this.onclick=e=>this.click26(e);this.onsubmit=e=>this.submit26(e);this.onchange=e=>this.change26(e);this.oninput=e=>{if(e.target.name==='search')this.search(e.target.value)};this.load()}
 async load(msg=''){this.innerHTML='<p>Teambereich wird geladen …</p>';try{const overview=await api('overview')
 if(!Array.isArray(overview?.people))throw Error('Die Mitarbeiterübersicht ist unvollständig. Bitte neu laden.')
 this.o=overview;this.knowledge=await work27('knowledge').catch(()=>null);this.me=this.o.people.find(p=>p.uid===this.o.actor);this.names=Object.fromEntries(this.o.people.map(p=>[p.uid,p.name]));if(this.job&&this.page==='r26_jobs'){
 this.case=await api('case',{job:this.job})
 this.tasks28=[]
 if(!this.case.pilot&&this.case.steps.some(x=>x.ord===32&&!x.done&&x.right==='direct'))this.tasks28=await rpc29('gw_staff28',{p_job:this.job,p_step:32})
 }this.draw(msg)}catch(e){this.innerHTML='<p>'+E(e.message)+'</p>'+btn('reload','Neu laden')}}
 draw(msg=''){let o=this.o
 this.innerHTML='<style>gw-team{display:block;color:#19354a;max-width:1180px;margin:18px auto}gw-team article,gw-team details{background:white;border:1px solid #d5e0e6;border-radius:14px;padding:16px;margin:10px 0;overflow-wrap:anywhere}gw-team .rg{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(230px,100%),1fr));gap:12px;align-items:end}gw-team label{display:block;font-size:14px;margin:5px 0}gw-team input:not([type=checkbox]),gw-team select,gw-team textarea{width:100%;padding:10px;background:#f7fafb;color:#15394a;border:1px solid #bccfd8;border-radius:8px}gw-team button{background:#125d68;color:white;border:0;border-radius:9px;padding:10px 14px;margin:4px;cursor:pointer}gw-team button:hover{background:#16354f}gw-team summary{cursor:pointer;font-weight:650}gw-team .b{display:inline-block;font-size:13px;border-radius:8px;padding:5px 9px;margin:4px;background:#e6eefb;color:#194988}gw-team .b1{color:#146045;background:#d9f6e8}gw-team .b2{background:#fff0c8;color:#825300}gw-team .b3{background:#ffe5e4;color:#9e2926}gw-team pre{white-space:pre-wrap;overflow-wrap:anywhere;max-height:300px;overflow:auto;background:#f4f8fa;padding:12px}gw-team .tree{border-left:3px solid #47969a;padding-left:14px;margin-left:10px}gw-team h2{margin-top:20px}</style><nav>'+each(keys(tabs).filter(i=>o.owner?i!=='r26_profile'&&i!=='r26_learn':i!=='r26_people'&&(o.leader||i!=='r26_team')),i=>this.page===i?badge(tabs[i],1):btn('page',tabs[i],i))+'</nav><h2>'+E(tabs[this.page])+'</h2><p role="status">'+E(msg)+'</p>'+this[this.page.slice(4)]()
 if(!o.owner&&this.page==='r26_learn')this.insertAdjacentHTML('afterbegin','<gw-learning40></gw-learning40>')
 if(!o.owner&&this.page==='r26_jobs')this.insertAdjacentHTML('afterbegin','<gw-review40></gw-review40>')
 if(!o.owner&&o.personal?.data?.alerts!==false){
 let due=o.assignments.filter(g=>g.due&&g.due<=berlinDate()).length,exp=o.files.filter(f=>f.expires&&f.expires<=new Date(Date.now()+2592e6).toISOString().slice(0,10)).length
 if(due||exp)this.querySelector('nav').insertAdjacentHTML('afterend',badge(due+' fällige Zuweisungen · '+exp+' Nachweise abgelaufen oder in 30 Tagen fällig',3))}
 if(this.page==='r26_help')this.search(this.query||'')}
 people(){let o=this.o;if(!o.owner)return ''
 let m=o.people.find(p=>p.uid===this.uid)||o.people[0]
 if(!m)return '<gw-invites></gw-invites>'+'<h3>Rollen vorab ansehen</h3>'+each(keys(roles),r=>'<details><summary>'+E(r)+'</summary>'+this.preview(recommend(r))+'</details>')
 this.uid=m.uid;let c=m.cfg||{},role=c.role||'Assistenz',rights=c.rights||recommend(role),others={'':'Keine Zuordnung',...this.names};delete others[m.uid]
 return '<gw-invites></gw-invites>'+sel('person','Konto',this.names,m.uid)+badge(m.active?'Aktiv':'Im Mitarbeiterbereich deaktiviert',m.active?1:3)+badge(m.released?'Freigegeben':'Freigabe ausstehend',m.released?1:2)+badge(m.passed?'Schulung bestanden':'Schulung offen',m.passed?1:2)+
 box('Rollenprofil',form('configure',sel('role','Position · setzt die Empfehlungen neu',opts(keys(roles)),role)+sel('type','Beschäftigung',opts(types),c.type)+field('department','Abteilung','text',c.department,true)+field('team','Team','text',c.team,true)+sel('boss','Berichtet an',others,c.boss)+sel('scope','Sichtbereich',opts(['Eigene','Team','Abteilung','Alle']),c.scope)+field('leader','Teamleitung','checkbox',c.leader)+field('enabled','Aktiv · Abwahl sperrt auch den Mitarbeiterzugang','checkbox',c.enabled??true)+field('finance28','Testfinanzen · Simulation für Schritte 27–30 erlauben','checkbox',c.finance28)+field('mail29','Post & Dokumente in zugewiesenen Akten bearbeiten','checkbox',c.mail29)+field('limit','Betragsgrenze in Cent · leer ohne Grenze','number',c.limit)+sel('required','Erforderlicher Nachweis',{'':'Keiner',Ausweis:'Identitätsnachweis',Gewerbeanmeldung:'Gewerbeanmeldung',Vertrag:'Vertrag'},c.required)+sel('deputy','Vertretung mit eigenen Rechten',others,c.deputy)+field('start','Vertretung ab','date',c.start)+field('end','Vertretung bis','date',c.end)+sel('template','Vorlage laden',{'':'Rollenempfehlung',...opts(o.presets.map(t=>t.name))})+field('preset','Auch als Vorlage speichern')+'<div style="grid-column:1/-1">Änderungen erfordern eine erneute Freigabe. Testfinanzen erfordern zusätzlich „Bearbeiten“ für jeden freigegebenen Schritt. Post & Dokumente benötigen Bearbeiten in Schritt 1 und 3. Die bisherigen Aufgabenrechte bleiben separat bestehen.</div>'+each(steps,([n,p,t,k,l])=>sel('r'+n,n+' · '+l,+n>=27&&+n<=30?{none:levels.none,read:levels.read,direct:'Bearbeiten · nur Simulation'}:levels,rights[n-1]))+'<div style="grid-column:1/-1">'+btn('preview','Sicht simulieren')+'<div id="view26"></div></div>','Profil speichern',m.uid))+form('release','','Operativen Zugriff freigeben',m.uid)}
 preview(rights){return each(steps.filter(s=>rights[s[0]-1]!=='none'),s=>'<p>'+E(s[4])+badge(levels[rights[s[0]-1]])+'</p>')||'Kein Aktenzugriff'}
 change26(e){let f=e.target.form,n=e.target.name,v=e.target.value
 if(n==='person'){this.uid=v;this.draw()}
 if(n==='finance28'){for(let i=27;i<=30;i++)f.elements['r'+i].value=e.target.checked?'direct':'read'}
 if(n==='role'||n==='template'){f.elements.finance28.checked=false;f.elements.mail29.checked=false;let rights=n==='template'&&v?this.o.presets.find(t=>t.name===v).rights:recommend(f.elements.role.value)
 steps.forEach(([i])=>f.elements['r'+i].value=+i>=27&&+i<=30&&rights[i-1]!=='none'?'read':rights[i-1])
 if(n==='role'){f.elements.template.value='';f.elements.leader.checked=['Teamleitung','Projektleitung'].includes(v);f.elements.scope.value=f.elements.leader.checked?'Team':'Eigene'}
 this.querySelector('#view26').innerHTML=''}
 if(n==='type')f.elements.required.value=types.indexOf(v)>=3?'Gewerbeanmeldung':''}
 team(){let o=this.o;if(!o.leader)return box('Meine Zuständigkeiten',this.assignments()||'Noch keine Zuweisungen')+box('Meine Prüfungen',this.queue()||'Keine offenen Prüfungen')
 let tree=(id='',depth=0)=>depth>12?'':each(o.people.filter(p=>(this.names[p.cfg?.boss]?p.cfg.boss:'')===id),p=>'<div class="tree"><b>'+E(p.name)+'</b> '+E([p.cfg?.department,p.cfg?.team,p.cfg?.role].filter(Boolean).join(' / '))+badge(!p.active?'Inaktiv':p.released?'Freigegeben':'Einarbeitung',!p.active?3:p.released?1:2)+badge(o.assignments.filter(g=>g.person===p.uid).length+' Zuweisungen')+tree(p.uid,depth+1)+'</div>')
 let late=o.assignments.filter(g=>g.due&&g.due<=berlinDate())
 return badge(o.people.length+' Personen')+badge(late.length+' fällige Zuweisungen',late.length?3:1)+badge(o.queue.length+' Prüfungen',2)+box('Organisation',tree()||'Noch keine Zuordnungen')+box('Aufträge & Fristen',this.assignments()+this.delegate())+box('Zur Prüfung',this.queue()||'Keine offenen Prüfungen')+(o.owner?box('Bankänderungen',each(o.banks,t=>form('verify','<b>'+E(this.names[t.uid])+'</b>'+pretty(t.pending)+this.decision(),'Entscheiden',t.uid))||'Keine Änderungen')+box('Unterlagen',this.files()):'')+box('Letzte Aktivitäten',each(o.history,h=>'<p>'+E(new Date(h.created).toLocaleString('de-DE')+' · '+(this.names[h.actor]||'Inhaber')+' · '+h.op+' '+h.detail+' · '+(this.names[h.subject_id]||''))+'</p>'))}
 decision(){return sel('accept','Entscheidung',{'':'Bitte wählen',no:'Zurückgeben',yes:'Freigeben'},'',true)}
 assignments(){return each(this.o.assignments,g=>'<p>'+E(this.o.jobs.find(j=>j.id===g.job)?.title||'Akte')+' · '+E(phases[g.phase])+' → '+E(this.names[g.person]||'Vertretung')+badge(g.due||'Ohne Frist',g.due&&g.due<=berlinDate()?3:0)+'</p>')}
 delegate(){return this.o.jobs.length?form('assign',sel('job','Akte',Object.fromEntries(this.o.jobs.map(j=>[j.id,j.title+' · '+j.region])),this.job)+sel('phase','Einzelphase geht vor Gesamtakte',phases)+sel('uid','Zuständig',Object.fromEntries(this.o.people.filter(p=>p.cfg&&p.active).map(p=>[p.uid,p.name])),'',true)+field('due','Frist','date')+(this.o.owner?field('remove','Zuweisung entfernen','checkbox'):''),'Zuweisung speichern'):''}
 queue(){return each(this.o.queue,q=>'<details><summary>'+E((this.o.jobs.find(j=>j.id===q.job)?.title||'Akte')+' · '+steps[q.body.ord-1][4]+' · '+this.names[q.person])+'</summary>'+pretty(q.body.data)+(q.person===this.o.actor?'In Prüfung':form('decide',this.decision(),'Entscheiden',q.id))+'</details>')}
 files(){return each(this.o.files,f=>'<p>'+E(this.names[f.person]+' · '+f.kind)+badge(f.state,f.state==='geprüft'?1:2)+(f.expires?badge('Bis '+f.expires,f.expires<=new Date(Date.now()+2592e6).toISOString().slice(0,10)?3:0):'')+E(f.note)+btn('download','Herunterladen',f.id)+'</p>'+(this.o.owner&&f.state==='offen'?form('document',field('note','Hinweis')+this.decision(),'Prüfung abschließen',f.id):''))||'Noch keine Dokumente'}
 profile(){let p=this.o.personal||{},d=p.data||{},i=this.accountSection
 return each(account,(t,n)=>btn('part',t,n))+box(account[i],i===0?form('personal',field('name','Vollständiger Name','text',d.name||this.me.name,true)+field('address','Anschrift','text',d.address)+field('phone','Telefon','tel',d.phone)+field('intro','Einführung gelesen','checkbox',d.intro)):i===1?(p.bank?'Bestätigt · …'+E(p.bank.iban.slice(-4)):'Noch keine bestätigte Verbindung')+(p.pending?badge('Prüfung offen',2):'')+form('bank',field('name','Kontoinhaber','text','',true)+field('iban','IBAN','text','',true),'Zur Prüfung einreichen'):i===2?form('personal',field('company','Firma','text',d.company)+field('companyAddress','Geschäftsanschrift','text',d.companyAddress)+field('register','Registernummer','text',d.register)+field('vat','USt-IdNr.','text',d.vat)):i===3?this.files()+form('upload',field('kind','Nachweis','text',this.me.cfg?.required,true)+field('expires','Gültig bis','date')+field('file','PDF, JPG oder PNG · max. 1 MB','file','',true),'Vertraulich einreichen'):form('auth',field('email','Neue E-Mail','email','',true),'E-Mail ändern')+form('auth',field('password','Neues Passwort','password','',true)+field('repeat','Passwort wiederholen','password','',true),'Passwort ändern')+form('personal',field('alias','Anzeigename im Profil','text',d.alias)+field('alerts','Fristhinweise im Konto','checkbox',d.alerts??true)))}
 learn(){let m=this.me,c=m.cfg||{},d=this.o.personal?.data||{}
 if(!c.role)return 'Der Inhaber muss zunächst deine Position festlegen.'
 let focus=steps.filter(s=>['direct','submit','approve'].includes(c.rights[s[0]-1]))[0]
 return box('Willkommen · '+c.role,'<p>Öffne dein Konto, prüfe die Stammdaten und hinterlege nur angeforderte Unterlagen. Kläre offene Punkte mit deiner Teamleitung. Lies die Schritte deiner Position und bearbeite den Wissenstest. Erst danach kann der Inhaber den operativen Zugang freigeben.</p>'+badge(c.type)+badge('Stammdaten',d.name&&d.intro?1:2)+badge(c.required||'Kein Pflichtnachweis',!c.required||this.o.files.some(f=>f.kind===c.required&&f.state==='geprüft'&&(!f.expires||f.expires>=berlinDate()))?1:2)+badge('Wissenstest',m.passed?1:2)+badge('Freigabe',m.released?1:2)+btn('page','Zum Konto','r26_profile'))+
 box('Deine Arbeitsschritte',each(steps.filter(s=>c.rights[s[0]-1]!=='none'),s=>'<details><summary>'+E(s[4])+badge(levels[c.rights[s[0]-1]])+'</summary>'+E(s[5])+'</details>')||'Keine Auftragsrechte. Nutze die zugewiesenen Aufgaben.')+
 this.academy()+box('Wissenstest',form('quiz',sel('one','Eine Pflichtangabe fehlt. Was tun?',{'':'Auswählen',a:'Platzhalter eintragen',b:'Rückfrage dokumentieren',c:'Schritt überspringen'},'',true)+sel('two',focus?'Was gehört zu „'+focus[4]+'“?':'Wer legt deine Rechte fest?',{'':'Auswählen',a:focus?focus[5]:'Inhaber',b:'Selbst freigeben',c:'Ein Kollege ohne Zuweisung'},'',true)+sel('three','Wohin gehört eine neue IBAN?',{'':'Auswählen',a:'Teamchat',b:'Kundenakte',c:'Mein Konto mit Prüfung'},'',true),'Antworten prüfen'))}

 jobs(){let o=this.o,s=this.case
 if(!this.job)return box('Meine Akten',each(o.jobs,j=>btn('job',j.title+' · '+j.region,j.id))||'Keine Akten sichtbar. Bitte Freigabe und Zuweisung prüfen.')+box('Fristen',this.assignments())+box('Prüfungen',this.queue()||'Keine offenen Prüfungen')
 const first=s.steps.find(x=>!x.done),prior={scope_review:'lv_created',qualification_review:'capacity'},next=s.steps.find(x=>x.key===prior[first?.key]&&!x.done)||first
 return btn('job','Alle Akten')+(!s.pilot?'<details class="gw-ops81"><summary>Betriebszentrale für diese Akte öffnen</summary><div data-gw81="'+E(this.job)+'"></div></details>':'')+badge(o.jobs.find(j=>j.id===this.job)?.title)+badge(s.steps.filter(x=>x.done).length+' / '+s.steps.length+' sichtbare Schritte',s.closed?1:0)+(s.pilot?badge('Pilotregeln aktiv',2):'')+(s.closed?badge('Abgeschlossen',1):'')+(!s.pilot&&(o.owner||this.me?.cfg?.mail29)?'<gw-post job="'+E(this.job)+'"></gw-post>':'')+(next?'<p>Nächster Schritt · '+E(next.ord+' · '+next.title)+'</p>':'')+each(s.steps,x=>'<details '+(x===next?'open':'')+'><summary>'+badge(x.done?'✓ Erledigt':x.pilot_block?'Gesperrt':x.current?'Jetzt':'Offen',x.done?1:x.pilot_block?3:x.current?2:0)+E(x.ord+' · '+x.title)+badge(levels[x.right])+'</summary><p>'+E(x.ord===28&&s.invoice?.simulation?'Prüfe Referenz, Betrag und Fälligkeit im PDF-Entwurf. Bestätige hier nur die Simulation.':x.guide)+'</p>'+btn('help','Hilfe zum Schritt',x.ord)+this.work(x)+'</details>')+(s.steps.length?'':'Deine operativen Rechte sind noch nicht freigegeben oder ein Nachweis ist abgelaufen.')}
 work(x){let s=this.case,k=x.key,doc=s[k],data=({request:s.intake,inquiry_number:s.numbers,contact:s.contact,budget_review:s.budget?.payload,lv_created:s.lv,lv_review:s.lv,candidates:s.candidates,capacity:s.candidates,contacted:s.contacts,offers:s.offers,compare:s.offers,decision:s.offers,schedule:s.schedule,invoice:s.invoice})[k]
 let out=(data?pretty(data):'')+(x.review?pretty(x.review.payload):'')+E(x.annotation?.note)+(doc?.body&&doc.state!=='draft'?'<h4>'+E(doc.title)+'</h4><pre>'+E(doc.body)+'</pre>':'')
 if(x.ord===28&&s.invoice?.simulation)out+=btn('simPDF','Testrechnung als PDF-Entwurf prüfen')
 if(doc?.body)out+=btn('pdf28','PDF-Entwurf herunterladen',k)
 if(!x.done&&!s.closed&&!s.pilot&&x.right==='direct'){
 if(x.ord===32)out+=each(this.tasks28,t=>t.linked&&t.linked!=='incident'?'<p>'+E(t.title)+' · Prüfung durch Inhaber in der Unternehmenssteuerung erforderlich.</p>':form('action28',E(t.title)+' · '+E(t.due||'Ohne Frist')+field('note','Ergebnis','text','',true)+field('confirmed','Aufgabe geprüft','checkbox',false,true),'Aufgabe erledigen','32:'+t.id))
 if(x.ord>=27&&x.ord<=30){
 let label=['Testrechnung erzeugen','Simulierte Rechnung bestätigen','Versand simulieren','Testzahlung erfassen'][x.ord-27]
 out+=badge('Nur Simulation · kein Versand oder Geldfluss',2)
 if(this.me?.cfg?.finance28&&s.fee28&&(x.ord===27||s.invoice?.simulation))out+=form('action28',E((s.invoice?.number||'Testrechnung')+' · '+(Number(s.fee28)/100).toLocaleString('de-DE',{style:'currency',currency:'EUR'}))+field('note','Prüfvermerk · mind. 4 Zeichen','text','',true)+field('confirmed','Betrag und Testdaten geprüft','checkbox',false,true),label,String(x.ord))
 else out+='<p>Vergütungsplan, Rechte und Zuordnung der Testrechnung prüfen.</p>'
 }}
 if(!['submit','direct'].includes(x.right)||x.pilot_block||s.closed||[27,28,29,30].includes(x.ord))return out
 let input=(n,l,t='text',v='')=>field(n,l,t,v,true),candidate=sel('candidate','Betrieb',Object.fromEntries((s.candidates||[]).map(c=>[c.id,c.name])),'',true),basis=sel('basis','Preisart',{gross:'Brutto',net:'Netto'}),today=input('date','Datum','date',berlinDate())
 let add=(m,l,f='')=>{out+=form('work',f+input('confirmed','Angaben geprüft · '+l,'checkbox'),x.right==='submit'?'Zur Prüfung einreichen':l,k+':'+m)}
 if(x.mode==='manual'&&x.eligible&&s.fields[k])add('review','Fachprüfung bestätigen',each(s.fields[k],([n,l,t,ch])=>t==='positions'?each(s.lv?.positions,(p,i)=>input('pos'+i,p.title+' · '+p.quantity+' '+p.unit+' · Prüfvermerk')):t==='choice'?sel(n,l,{'':'Bitte auswählen',...opts(ch)},'',true):['candidate','offer'].includes(t)?sel(n,l,Object.fromEntries((s[t+'s']||[]).map(r=>[r.id,r.name+(r.amount_cents?' · '+r.amount_cents/100+' €':'')])),'',true):t==='area'?'<label>'+E(l)+'<textarea required name="'+E(n)+'"></textarea></label>':input(n,l,({check:'checkbox',date:'date',percent:'number'})[t]||'text')))
 if(k==='request'&&s.intake?.editable)add('request_edit','Anfrage korrigieren',each(['title','region','description'],(n,i)=>input(n,['Titel','Region','Beschreibung'][i],'text',s.intake[n])))
 if(k==='budget_review')add('budget','Festbudget bestätigen',input('min_cents','Betrag in Cent','number')+basis+input('start','Beginn','date')+input('end','Ende','date')+input('confirmed_on','Bestätigt am','date')+input('reason','Abstimmung'))
 if(k==='lv_created')add('lv','Leistungsverzeichnis speichern',input('description','Leistung')+input('location','Ort')+input('materials','Material')+input('conditions','Bedingungen')+input('responsibilities','Zuständigkeiten')+'<label>Positionen · eine je Zeile, getrennt durch |<textarea name="lines" required placeholder="Gewerk | Titel | Beschreibung | Menge | Einheit"></textarea></label>')
 if(k==='candidates')add('candidate','Betrieb aufnehmen',input('name','Name des Betriebs'))
 if(k==='capacity')add('capacity','Qualifikation und Kapazität bestätigen',candidate+input('evidence','Qualifikationsnachweis')+input('capacity_note','Verfügbarkeit'))
 if(k==='contacted')add('contact','Kontakt dokumentieren',candidate+today+sel('channel','Kanal',opts(['Telefon','E-Mail','Persönlich','Schriftlich']))+input('result','Ergebnis')+field('due','Rückmeldung bis','date'))
 if(k==='offers')add('offer','Angebot speichern',candidate+today+input('amount_cents','Betrag in Cent','number')+basis+input('reference','Referenz')+input('description','Umfang')+input('source_note','Quelle')+field('valid_until','Gültig bis','date')+field('start_on','Angebotsbeginn','date')+field('end_on','Angebotsende','date'))
 if(k==='order_number'&&!x.done)add('convert','In Auftrag umwandeln')
 if(k==='schedule')add('plan','Terminplan speichern',input('start','Geplanter Start','date')+input('end','Geplantes Ende','date')+input('amount_cents','Vereinbarter Betrag in Cent','number'))
 if(k==='fee')add('fee','Vergütung planen',sel('payer_side','Schuldner',{buyer:'Auftraggeber',supplier:'Betrieb'})+input('gross_cents','Bruttocent','number')+input('scope','Umfang')+input('success_condition','Erfolg')+input('due_condition','Fälligkeit'))
 if(k==='proof')add('acceptance','Abnahme dokumentieren',input('start','Beginn','date')+input('end','Ende','date')+input('customer','Kundenbestätigung')+input('protocol','Protokoll')+input('photos','Bildnachweise')+input('defects','Mängel')+input('deviation','Terminabweichung / Grund'))
 if(k==='report')add('final','Auswertung speichern',input('feedback','Feedback')+input('margin','Marge')+input('archive','Archiv')+input('followup','Nachbetreuung'))
 if(['contract_review','proof','report'].includes(k)){if(doc?.state==='draft'){out+=btn('doc','Aktuelle Vorschau öffnen',k);add('checkdoc','Vorschau geprüft')}else if(!x.done)add('generate','Dokument erstellen')}
 if(k==='internal_stage'&&!x.done)add('finish','Bearbeitung beenden')
 if(k==='closed'&&x.eligible)add('close','Auftrag abschließen')
 add('note','Vermerk speichern',input('note','Interner Vermerk'))
 return out}
 academy(){
 let modules=[
 ['Anfrage prüfen','Der Kunde nennt zuerst nur einen Ort. Welche Informationen brauchst du vor der Suche?','Prüfe Leistung, Ausführungsort, Ansprechpartner und Zeitfenster. Dokumentiere offene Punkte und vereinbare eine Rückfrage.','Pauschalpreis versprechen','Leistungsumfang und Termin erfragen','Alle Betriebe sofort anschreiben'],
 ['Daten schützen','Eine Bankverbindung wird im Teamchat mitgeteilt. Was tust du?','Kontodaten gehören ins eigene Profil. Korrekturen werden erst nach Prüfung wirksam. Verbreite die Kontodaten nicht weiter.','In die Akte kopieren','An die Gruppe senden','Auf den geschützten Kontobereich verweisen'],
 ['Kundenentscheidung','Der günstigste Betrieb hat geantwortet. Der Kunde hat sich noch nicht entschieden.','Erst Angebote vergleichbar machen. Die Wahl des konkreten Angebots mit Datum und Entscheidungsgrund belegen.','Kundenentscheidung abwarten','Automatisch zusagen','Rechnung erstellen'],
 ['Kosten vergleichen','Ein Betrieb bietet netto an, der andere brutto. Wie gehst du vor?','Vergleiche nur bei gleicher Preisbasis, Leistungsumfang und Einheit. Nebenleistungen und Fristen separat prüfen.','Kleinsten Betrag wählen','Beide Beträge mitteln','Preisart und Leistungen angleichen'],
 ['Reklamation','Der Kunde meldet nach der Ausführung einen Schaden.','Halte Zeitpunkt, betroffene Leistung und gewünschte Lösung fest. Übergib den Vorgang an die zuständige Person und dokumentiere die Rückmeldung.','Auftrag abschließen','Supportfall aufnehmen','Entschädigung zusagen'],
 ['Auftrag abschließen','Eine Rechnung ist nur teilweise bezahlt. Welche Folge hat das?','Nur bestätigte Zahlungseingänge gehören in den Abgleich. Bei einer Differenz bleibt die Zahlung offen.','Restbetrag prüfen lassen','Als bezahlt markieren','Provision auszahlen'],
 ['Rückruf','Ein Betrieb sagt kurzfristig ab. Was ist der nächste Schritt?','Dokumentiere die Absage, aktualisiere die Verfügbarkeit, informiere die Leitung und stimme Ersatzoptionen mit dem Kunden ab.','Auftrag löschen','Zusage stehen lassen','Absage dokumentieren und Ersatz prüfen'],
 ['Dateien prüfen','Ein neuer Entwurf ersetzt eine bereits kontrollierte Fassung.','Eine Prüfung gilt für eine konkrete Fassung. Vorschau erneut öffnen und mit der aktuellen Akte abgleichen.','Alte Freigabe übernehmen','Neue Fassung prüfen','Ungeprüft versenden']]
 let lessons=(this.knowledge||[]).filter(r=>r.kind==='lesson'&&r.actor===this.o.actor)
 let done=modules.filter(([t])=>lessons.some(r=>r.data.title===t&&Date.parse(r.changed)>Date.now()-365*864e5)).length
 let priority=({Vertrieb:2,Buchhaltung:5,Abrechnung:5,Recherche:6,Kundenservice:4,Personal:1,Einkauf:3,Qualitätssicherung:7})[this.me.cfg.role]||0
 modules.unshift(...modules.splice(priority,1))
 return box('Gewerkora Akademie · '+done+' von '+modules.length,'<progress max="8" value="'+done+'"></progress><p>Praxisübungen mit jährlicher Wiederholung. Die Freigabe erfolgt separat nach dem Wissenstest.</p>'+each(modules,([t,q,h,a,b,c])=>{let r=lessons.find(x=>x.data.title===t),ok=r&&Date.parse(r.changed)>Date.now()-365*864e5;return '<details><summary>'+badge(ok?'Bestanden':r?'Auffrischen':'Üben',ok?1:2)+E(t)+'</summary><p>'+E(q)+'</p><p>'+E(h)+'</p>'+(ok?'Bestanden am '+E(r.changed.slice(0,10)):form('lesson',sel('answer','Deine Entscheidung',{'':'Bitte auswählen',a,b,c},'',true),'Antwort prüfen',t))+'</details>'})+(done===8?btn('certificate','Lernnachweis drucken'):''))
 }
 article(r={},q=''){let d=r.data||{};return form('article',field('category','Kategorie','text',d.category||'Intern',true)+field('title','Frage','text',d.title||q,true)+'<label>Antwort<textarea name="text" required minlength="5" maxlength="6000">'+E(d.text)+'</textarea></label>','Für das Team veröffentlichen',r.id||'')}
 help(){let rows=this.knowledge||[],unanswered=rows.filter(q=>q.kind==='question'&&!rows.some(x=>x.kind==='article'&&x.data.title.toLowerCase()===q.data.title.toLowerCase()))
 return (this.resumeJob?btn('backToJob','Zurück zur Akte'):'')+(this.knowledge===null?'<p>Nur integrierte Artikel verfügbar. Bitte Sitzung prüfen.</p>':'')+field('search','Frage, Stichwort oder Statuscode suchen','search',this.query)+
 (this.o?.owner?'<details><summary>Artikel schreiben und offene Fragen · '+unanswered.length+'</summary>'+this.article()+each([...new Set(unanswered.map(x=>x.data.title))],q=>'<details><summary>'+E(q)+'</summary>'+this.article({},q)+'</details>')+'</details>':'<details><summary>Antwort fehlt? Frage einreichen</summary><p>Bitte keine personenbezogenen Daten eintragen.</p>'+form('question',field('title','Frage','text',this.query,true),'An Inhaber übermitteln')+each(unanswered,x=>'<p>'+E(x.data.title)+'</p>')+'</details>')+'<div id="results26"></div>'}
 search(q){this.query=q
 const clean=s=>s.toLowerCase().replaceAll('ß','ss').normalize('NFD').replace(/[\u0300-\u036f]/g,'').split(/[^a-z0-9]+/).filter(w=>w&&!['wie','muss','das','der','die','ich','und','was','eine','ein','wo','kann','mein','meine','ist'].includes(w))
 const aliases={iban:'bank',konto:'konto',login:'anmelden',kennwort:'passwort',zahlungseingang:'zahlung',firma:'unternehmen',gehalt:'bank',angebotspreis:'angebot',chef:'inhaber',urlaubstage:'urlaub',beschwerde:'reklamation',einarbeitung:'onboarding',schulung:'wissenstest'}
 const near=(a,b)=>{if(a.length<5||Math.abs(a.length-b.length)>1)return false;let i=0,j=0,n=0;while(i<a.length&&j<b.length){if(a[i]===b[j]){i++;j++}else{if(++n>1)return false;if(a.length>=b.length)i++;if(b.length>=a.length)j++}}return n+a.length-i+b.length-j<=1}
 let rows=this.knowledge||[],words=clean(q),items=rows.filter(x=>x.kind==='article').map(x=>[x.data.category,x.data.title,x.data.text,x]).concat(faq)
 this.hits=items.filter(([c,t,b])=>{let w=clean([t,c,b].join(' '));return words.every(x=>w.some(y=>y.includes(x)||aliases[x]&&y.includes(aliases[x])||near(x,y)))})
 this.showHits(0)}
 showHits(i){let rows=this.knowledge||[],hits=this.hits;this.querySelector('#results26').innerHTML=badge(hits.length+' Treffer')+each(hits.slice(i,i+20),([c,t,b,r],n)=>{let votes=rows.filter(x=>x.kind==='vote'&&x.data.title===t)
 return '<details><summary>'+badge(c)+E(t)+'</summary><p style="white-space:pre-wrap">'+E(b)+'</p>'+btn('helpful','Hilfreich',i+n)+btn('unclear','Unklar',i+n)+(this.o.owner?badge(votes.filter(v=>v.data.good).length+' hilfreich · '+votes.filter(v=>!v.data.good).length+' unklar')+(r?this.article(r):''):'')+'</details>'})+(i>0?btn('hits','Zurück',i-20):'')+(hits.length>i+20?btn('hits','Weitere Treffer',i+20):'')+(hits.length?'':'Versuche ein Stichwort oder reiche die Frage ein.')}
 async click26(e){let el=e.target.closest('[data-do]');if(!el)return;e.preventDefault();e.stopPropagation();let {do:a,val:v}=el.dataset
 try{
 if(a==='hits'){this.showHits(+v);return}
 if(a==='helpful'||a==='unclear'){let r=await work27('save',{kind:'vote',data:{title:this.hits[+v][1],good:a==='helpful'}});this.knowledge=[r,...(this.knowledge||[]).filter(x=>x.id!==r.id)];el.parentElement.insertAdjacentHTML('beforeend',badge('Bewertung gespeichert',1));return}
 if(a==='certificate'){
 const cert=document.createElement('section')
 const rows=(this.knowledge||[]).filter(r=>r.kind==='lesson'&&r.actor===this.o.actor&&Date.parse(r.changed)>Date.now()-365*864e5)
 if(rows.length!==8)return
 cert.innerHTML='<style>@media print{body>*:not(#gw-proof27){display:none!important}#gw-proof27{display:block!important;background:white;color:#19354a;padding:20px}#gw-proof27 p{padding:10px;border-bottom:1px solid #ccc}}</style><h2>Gewerkora Akademie</h2><h1>Interner Lernnachweis</h1><h3>'+E(this.me.name)+' · '+E(this.me.cfg.role)+'</h3>'+each(rows,r=>'<p>✓ '+E(r.data.title)+' · '+E(r.changed.slice(0,10))+'</p>')+'<p>Stand '+E(berlinDate())+' · Acht Praxisübungen bestanden. Operative Freigabe und Wissenstest sind separat dokumentiert.</p>'
 cert.id='gw-proof27';document.body.append(cert);try{window.print()}finally{cert.remove()}return}
 if(a==='preview'){this.querySelector('#view26').innerHTML=this.preview(steps.map(([n])=>el.form.elements['r'+n].value));return}
 if(a==='simPDF'){let i=this.case.invoice;save29(new Blob([gwDraftPdf([{title:'Simulation · '+i.number,body:'Testrechnung für die Vermittlung\nBruttobetrag '+(Number(i.gross_cents)/100).toFixed(2)+' EUR\nFälligkeit '+i.due_on+'\nKein Zahlungsanspruch. Nur für die interne Simulation.',numbers:this.case.numbers,revision:1}])],{type:'application/pdf'}),'Simulation.pdf');return}
 if(a==='pdf28'){let d=this.case[v];save29(new Blob([gwDraftPdf([{...d,numbers:this.case.numbers,revision:d.id}])],{type:'application/pdf'}),'Gewerkora-'+v+'.pdf');return}
 if(a==='doc'){let doc=this.case[v],x=this.case.steps.find(t=>t.key===v),res=await api('write',{job:this.job,body:{key:v,mode:'preview',hash:x.hash,data:{confirmed:true,document:doc.document,revision:doc.id}}});el.outerHTML='<h4>'+E(res.title)+'</h4><pre>'+E(res.body)+'</pre>';return}
 if(a==='download'){let f=await api('download',{id:v}),link=document.createElement('a');link.href=URL.createObjectURL(new Blob([Uint8Array.from(atob(f.data),c=>c.charCodeAt(0))],{type:'application/octet-stream'}));link.download='Nachweis.'+f.mime.split('/')[1];link.click();setTimeout(()=>URL.revokeObjectURL(link.href),30000);return}
 if(a==='part'){this.accountSection=+v;this.draw();return}
 if(a==='page'){this.page=v;this.job='';this.query='';this.resumeJob=''}
 if(a==='backToJob'){this.job=this.resumeJob;this.page='r26_jobs';this.resumeJob='';this.query='';return this.load()}
 if(a==='help'){this.resumeJob=this.job;this.page='r26_help';this.query='S'+v.padStart(2,'0')}
 if(a==='job')this.job=v
 await this.load()}catch(err){this.error(err)}}
 error(e){if(typeof gwFixes!=='undefined'&&gwFixes.has(e.message)){gwShowIssue(e);return}let p=this.querySelector('[role=status]');if(p){p.textContent=e.message;p.scrollIntoView({block:'center'})}}
 async submit26(e){e.preventDefault();e.stopPropagation();let f=e.target,{op,id}=f.dataset,v=Object.fromEntries(new FormData(f)),o=this.o,m=o.people.find(p=>p.uid===id),d=v,msg='Gespeichert'
 for(let el of f.querySelectorAll('input[type=checkbox]'))v[el.name]=el.checked
 let button=f.querySelector('button[type=submit]');button.disabled=true
 try{
 if(['article','lesson','vote','question'].includes(op)){if(op==='lesson')v.title=id
 await work27('save',{kind:op,data:v,id:op==='article'?id:'',rev:this.knowledge?.find(x=>x.id===id)?.rev||0});return this.load('Gespeichert.')}
 if(op==='auth'){if(v.password&&(v.password!==v.repeat||v.password.length<12))throw Error('Mindestens 12 Zeichen und identische Eingaben erforderlich.')
 let res=await fetch(base+'/auth/v1/user',{method:'PUT',headers:{apikey:cfg.publishableKey,Authorization:'Bearer '+token,'Content-Type':'application/json'},body:JSON.stringify(v.email?{email:v.email}:{password:v.password})});if(!res.ok)throw Error('Änderung abgelehnt. Bitte neu anmelden und Eingaben prüfen.');return this.load(v.email?'Bestätigung im E-Mail-Postfach prüfen.':'Passwort aktualisiert.')}
 if(op==='action28'){let [n,task]=id.split(':'),s=this.case,x=s.steps.find(x=>x.ord===+n)
 await rpc29('gw_staff28',{p_job:this.job,p_step:+n,p_data:{...v,task,amount:s.fee28,doc:s.invoice?.id,hash:x.hash}})
 return this.load(task?'Aufgabe erledigt.':'Simulation gespeichert. Kein externer Versand.')}
 if(op==='configure'){let rights=steps.map(([n])=>{let r=v['r'+n];delete v['r'+n];return r});let preset=v.preset;delete v.preset;delete v.template;if(!v.deputy){delete v.deputy;delete v.start;delete v.end}if(!v.limit)delete v.limit;else if(!/^\d+$/.test(v.limit))throw Error('Grenze in ganzen Cent angeben');d={uid:id,version:m.version||0,cfg:{...v,rights},preset}}
 if(op==='release')d={uid:id,version:m.version}
 if(op==='quiz')d={answers:v.one+v.two+v.three,role:this.me.cfg.role}
 if(op==='assign')d.remove=v.remove?'yes':'no'
 if(op==='personal')d={body:{...o.personal?.data,...v}}
 if(op==='bank'&&!checkIban27(v.iban))throw Error('IBAN-Länge und Prüfziffern prüfen.')
 if(op==='bank')d={body:{...v,iban:v.iban.toUpperCase().replace(/\s/g,'')}}
 if(op==='verify')d={...v,uid:id,body:o.banks.find(b=>b.uid===id).pending}
 if(op==='upload'){if(v.file.size>1048576)throw Error('Maximal 1 MB');let data=await new Promise((ok,no)=>{let r=new FileReader;r.onload=()=>ok(r.result.split(',')[1]);r.onerror=no;r.readAsDataURL(v.file)});d={kind:v.kind,expires:v.expires,mime:v.file.type,data}}
 if(op==='document')d={...v,id,uid:o.files.find(t=>t.id===id).person}
 if(op==='decide')d={...v,id}
 if(op==='work'){let [key,mode]=id.split(':'),s=this.case,x=s.steps.find(t=>t.key===key)
 if(mode==='offer')v.id=crypto.randomUUID()
 if(mode==='checkdoc'){v.document=s[key].document;v.revision=s[key].id}
 if(mode==='budget')v.revision=s.budget?.revision||0
 if(mode==='lv'){v.revision=s.lv?.revision||0;v.positions=v.lines.trim().split('\n').map(line=>{let [trade,title,description,quantity,unit]=line.split('|').map(z=>z.trim());if(!unit)throw Error('Je Position fünf Angaben erforderlich');return {trade,title,description,quantity,unit}});delete v.lines}
 if(v.pos0)v.positions=s.lv.positions.map((p,index)=>({index,checked:true,note:v['pos'+index]}))
 d={job:this.job,body:{key,mode,data:v,hash:x.hash}};op='write';if(x.right==='submit')msg='Zur Prüfung eingereicht'}
 await api(op,d);await this.load(msg)
 }catch(err){button.disabled=false;this.error(err)}}
}
const tips=[
['Titel, Gewerk, Beschreibung und Ort','Fehlt der Ort, frage nach PLZ und Ausführungsort. Prüfe vor dem Speichern auf eine zweite Anfrage.','Welche Arbeit soll an welcher Adresse ausgeführt werden?'],
['Automatische Anfragenummer in der Akte','Bei fehlender Nummer keine eigene Nummer erfinden. Übergib Titel und Erfassungszeit an den Inhaber.','Bitte nenne bei Rückfragen die Anfragenummer.'],
['Erreichbarer Ansprechpartner und Kontaktweg','Stimmt die Schreibweise nicht, lasse die Adresse buchstabieren und korrigiere die Quelle.','Unter welcher Nummer oder Adresse erreichen wir Sie am besten?'],
['Datum, Kontaktkanal, Vollmacht und Dublettenprüfung','Bei mehreren Ansprechpartnern zuerst die Entscheidungsbefugnis klären.','Wer kann die Leistung verbindlich bestätigen?'],
['Genaue Leistung, Grenzen, Zugang und offene Punkte','Trenne Zusatzwünsche vom ursprünglichen Umfang und kläre sie vor dem Vergleich.','Was soll ausdrücklich nicht enthalten sein?'],
['Preisart, Betrag in Cent und bestätigter Zeitraum','Kläre bei einer Spanne zuerst den Spielraum. Erfasse keine erfundene Festzusage.','Versteht sich die Obergrenze inklusive Umsatzsteuer?'],
['Gewerk, Titel, Beschreibung, Menge und Einheit je Position','Bei unklarem Aufmaß zuerst das Maß bestätigen lassen. Die neue Liste muss alle Positionen enthalten.','Gibt es ein Aufmaß oder aktuelle Pläne?'],
['Prüfvermerk zu jeder einzelnen Position','Vergleiche Einheiten und Mengen. Bei einer Änderung erneut jede betroffene Position prüfen.','Sind Nebenleistungen und Entsorgung erfasst?'],
['Bestätigte Fassung und besprochene Änderungen','Bei Änderungswünschen die Liste überarbeiten und erneut vorlegen.','Entspricht diese Fassung Ihrem gewünschten Umfang?'],
['Aktuelle Version und dokumentierte interne Prüfung','Nach neuer Version zuerst die fachliche Prüfung und Kundenbestätigung wiederholen.','Welche Version hat der Kunde bestätigt?'],
['Betriebsname und Zuordnung zum Gewerk','Suche vor der Neuanlage nach abweichenden Schreibweisen.','Bedienen Sie den Einsatzort für dieses Gewerk?'],
['Betrieb, Qualifikationsbeleg und Prüfungsergebnis','Bei abgelaufenem Nachweis aktuellen Beleg anfordern. Keine Eignung unterstellen.','Welchen Nachweis können Sie für diese Tätigkeit vorlegen?'],
['Geprüfte Qualifikation und konkret zugesagte Kapazität','Bei bloßer Interessensbekundung keine Verfügbarkeit bestätigen.','Welchen Zeitraum können Sie verbindlich abdecken?'],
['Datum, Kanal, Gesprächsergebnis und Rückmeldefrist','Ein erfolgloser Versuch ist keine Zusage. Vermerke die nächste Wiedervorlage.','Bis wann dürfen wir mit Ihrer Rückmeldung rechnen?'],
['Antwort des richtigen Betriebs und offene Bedingungen','Fehlt eine Rückmeldung, vereinbare einen Folgekontakt oder prüfe Alternativen.','Welche Angaben fehlen Ihnen für ein Angebot?'],
['Referenz, Betrag in Cent, Preisart, Quelle und Gültigkeit','Bei abgelaufenem Angebot aktualisierte Konditionen anfordern.','Bis wann gelten Preis und Ausführungstermin?'],
['Einheitliche Preisbasis, Nebenleistungen und Fristen','Netto und brutto vor dem Vergleich vereinheitlichen. Abweichungen einzeln dokumentieren.','Welche Leistungen sind im Preis ausgeschlossen?'],
['Konkretes Angebot und belegte Auswahl des Kunden','Bei unklarem Votum keine Auftragsnummer erzeugen.','Bestätigen Sie die Auswahl dieses Angebots mit dieser Referenz?'],
['Kundenentscheidung und automatisch erzeugte Auftragsnummer','Bei vorhandener Nummer dieselbe Akte weiterführen. Pilotfälle gesondert prüfen lassen.','Welche Anfragenummer gehört zu diesem Auftrag?'],
['Auftragsbestätigung, Vertragspartner, Pflichten und Fassung','Öffne den Entwurf und gleiche alle Angaben ab. Bei Änderungen erneut prüfen.','Sind die Vertragsparteien und ihre Aufgaben eindeutig?'],
['Schuldner, Bruttocent, Leistungsumfang, Erfolg und Fälligkeit','Fehlt eine Vergütungsvereinbarung, keine Gebühr schätzen.','Wann tritt der vereinbarte Vergütungsanspruch ein?'],
['Ausführender Betrieb, Start, Ende und Bestätigung','Bei Terminkollision alle Beteiligten abstimmen und Änderung festhalten.','Wer öffnet am ersten Einsatztag den Zugang?'],
['Fortschritt in Prozent, aktueller Stand und nächste Maßnahme','Bei Verzögerung Ursache, Verantwortlichen und Ersatztermin dokumentieren.','Welcher Teil ist fertig und was fehlt noch?'],
['Offene Beschwerden, Maßnahmen und Ergebnis','Offenes Ticket zuerst lösen. Ohne Supportfall die Prüfung konkret begründen.','Ist die gemeldete Abweichung vollständig behoben?'],
['Erfüllte Erfolgsbedingungen und belastbare Rückmeldung','Bei widersprüchlichen Angaben beide Seiten getrennt dokumentieren.','Welche vereinbarte Leistung wurde tatsächlich erbracht?'],
['Ist-Zeiten, Kundenbestätigung, Protokoll, Bilderverweis und Mängel','Terminabweichungen begründen. Danach Leistungsnachweis erstellen und Vorschau prüfen.','Gibt es noch Vorbehalte oder Restarbeiten?'],
['Aktive Testrechnung zum passenden Vergütungsplan','Bei Storno prüft der Inhaber die Verknüpfung und erstellt bei Bedarf eine neue Fassung.','Stimmen Schuldner und Leistungsbezug mit der Vereinbarung überein?'],
['Geprüftes Original-PDF der aktuellen Testrechnung','Unstimmigkeiten an den Inhaber geben. Keine Freigabe auf Basis eines alten Entwurfs.','Wurden Betrag, Empfänger und Fälligkeit abgeglichen?'],
['Bestätigter Testversand oder dokumentierter manueller Testweg','Bei fehlendem Versandbeleg Status prüfen und Doppelversand vermeiden.','Ist der Testversand protokolliert?'],
['Summe aller zugeordneten Zahlungseingänge und Restbetrag','Bei Teilzahlung bleibt der Schritt offen. Nur belegte Eingänge erfassen lassen.','Welche Differenz zur Rechnung bleibt offen?'],
['Abgleich von bezahltem Betrag, Vereinbarung und Provision','Bei Abweichung Berechnungsbasis und Gutschriften prüfen. Keine Auszahlung auslösen.','Wie erklärt sich die Differenz zur Vereinbarung?'],
['Alle Pflichtaufgaben und Tickets der Akte','Filter auf offene Aufgaben setzen und jede beim zuständigen Bearbeiter klären.','Welche Aufgabe verhindert den Abschluss?'],
['Feedback, Marge, Archivort, Nachbetreuung und geprüfter Bericht','Zuerst Auswertung speichern, dann Bericht erzeugen und aktuelle Vorschau prüfen.','Wo sind Bericht und Nachweise abgelegt?'],
['Vollständige Schritte 1 bis 33 und erledigte Aufgaben','Bei fehlender Voraussetzung den ersten offenen Schritt aufrufen und zuständige Rolle einbinden.','Sind alle internen Arbeiten beendet?'],
['Aktuelle Abschlussprüfung nach vollständiger Vorprüfung','Wird die Akte erneut offen angezeigt, prüfe geänderte Belege und bestätige erst nach erneuter Prüfung.','Ist die aktuelle Fassung vollständig und nachvollziehbar?']]
const faq=[]
steps.forEach(([n,p,t,k,l,g],i)=>{let [e,b,q]=tips[i],cat='S'+n.padStart(2,'0')+' · '+t
 let match=Object.entries(roles).filter(([r])=>['direct','submit'].includes(recommend(r)[i])).map(([r])=>r)
 for(let [question,answer] of [['Was ist das Ziel?',g],['Was muss vorliegen?',e+'.'],['Was tun bei Problemen?',b],['Welche Rückfrage hilft?',q],['Wer ist zuständig?',match.length?'Empfohlene Bearbeitung durch '+match.join(', ')+'. Maßgeblich sind Freigabe, individuelle Rechte und Zuweisung.':'Automatischer Nachweis oder Inhaberaktion. Prüfe die Quelle im Prozessleitfaden.'],['Wie geht es weiter?',steps[i+1]?'Prüfe den Status „'+l+'“. Anschließend folgt „'+steps[i+1][4]+'“. '+steps[i+1][5]:'Prüfe den Abschlussstatus und den Archivverweis. Veränderte Nachweise können die Prüfung erneut öffnen.']])faq.push([cat,l+' · '+question,answer])})
for(let role of keys(roles)){let rights=recommend(role),names=r=>steps.filter((s,i)=>r.includes(rights[i])).map(s=>s[4]).join(', ')||'Keine'
faq.push(['Rollen',role+' · Welche Schritte bearbeite ich direkt?',names(['direct'])+'. Die tatsächliche Auswahl zeigt deine Einarbeitung.'],['Rollen',role+' · Was geht zur Prüfung?',names(['submit'])+'. Eine andere berechtigte Person entscheidet über deine Einreichung.'])}
for(let line of `Testbetrieb|Wie schließe ich einen Testauftrag ab?|Die Rolle Auftragsmanagement braucht eine zugewiesene Akte und Freigabe. Für die Simulation von Schritt 27 bis 30 muss der Inhaber Testfinanzen sowie Bearbeiten für die vier Schritte freigeben. Alle Pflichtaufgaben in 32 erledigen, Abschlussbericht prüfen, interne Bearbeitung beenden und in Schritt 35 abschließen.
Testbetrieb|Warum kann ich den Leistungsumfang nicht bestätigen?|In Schritt 7 zuerst das Leistungsverzeichnis mit mindestens einer Position speichern. Danach Schritt 5 erneut prüfen. Für Schritt 12 zuerst in Schritt 13 die Qualifikationsnachweise erfassen.
Post|Wo finde ich E-Mails und Anhänge?|In Auftragsakten die Testakte und Post & Dokumente öffnen. Benötigt werden die Sonderfreigabe Post & Dokumente und Bearbeiten für die Schritte 1 und 3. PDF, JPEG und PNG bis 2 MiB können einzeln abgelegt werden.
Post|Wie beantworte ich eine Nachricht?|Beim Eingang Antwort entwerfen wählen. Adresse und Betreff prüfen, eine intern geprüfte Anlage auswählen und intern speichern. Das versendet keine E-Mail an den Kontakt.
Post|Warum bleibt die Wiedervorlage offen?|Der Poststatus und die Aufgabe sind getrennt. Das Ergebnis in Schritt 32 dokumentieren. Eine erledigte Nachricht allein bestätigt keine Leistung.
Post|Was bedeutet Testversand?|Die Statusauswahl simuliert den Versand. Nur der Inhaber kann nach Prüfung ausdrücklich eine echte Testmail an sein eigenes bestätigtes Testpostfach auslösen. Bei unklarem Status dort nachsehen und den Zustellstatus abrufen.
Einstieg|Wie starte ich als neuer Mitarbeiter?|Melde dich mit dem bestätigten Konto an. Öffne Einarbeitung, lies deine Rolle und ergänze unter Mein Konto die Stammdaten. Bestätige die Einführung und absolviere den Wissenstest.
Onboarding|Wie lege ich Mitarbeiterdaten an?|Als Inhaber unter Mitarbeiter das Konto zuordnen. Unter Benutzer & Rechte Position und Team auswählen, Sicht und Nachweise prüfen. Nach der Schulung den operativen Zugang freigeben.
Onboarding|Brauche ich als Angestellter einen Ausweis?|Prüfe in Einarbeitung, welcher Nachweis verlangt wird. Kläre vorab, ob eine Sichtprüfung ausreicht. Lade nur ausdrücklich benötigte Daten im Bereich Unterlagen hoch.
Onboarding|Wo hinterlege ich als Selbstständiger die Gewerbeanmeldung?|Unter Unternehmen Firmendaten ergänzen. Unter Unterlagen den angeforderten Nachweis als PDF oder Bild hochladen. Bei Rückgabe den Prüfhinweis lesen.
Portal|Wo ändere ich mein Passwort?|Mein Konto → Einstellungen. Mindestens zwölf Zeichen eingeben und identisch wiederholen. Bei abgelaufener Sitzung erneut anmelden.
Portal|Wie ändere ich die E-Mail-Adresse?|Unter Einstellungen neue E-Mail anfordern. Bestätigungsanweisungen im bisherigen und neuen Postfach beachten.
Portal|Warum ist meine IBAN noch nicht geändert?|Bankverbindung zeigt die bisher bestätigte Endung. Die neue Verbindung wird erst nach gesonderter Prüfung wirksam.
Tools|Wo finde ich meine Aufgaben?|Meine Aufgaben enthält einzelne Arbeitsaufträge. Auftragsakten zeigt die separat zugewiesenen Vorgänge. Fristen im Kalender und in der Aktenübersicht prüfen.
Tools|Wie beantrage ich Urlaub?|Personal & Urlaub öffnen, Zeitraum prüfen und Antrag erfassen. Mit der Leitung klären, wer währenddessen die Akten betreut.
Team|Wie funktioniert Vertretung?|Der Inhaber legt im Rollenprofil Person und Zeitraum fest. Die Vertretung behält ihre eigenen Schrittberechtigungen. Nach dem Enddatum endet der zusätzliche Zugriff.
Team|Wie übergebe ich eine einzelne Phase?|Team & Freigaben öffnen, Akte, Phase, Person und Frist auswählen. Eine Phasenzuweisung geht vor der Gesamtzuweisung.
Statuscode|Was bedeutet gelb oder Jetzt?|Der nächste offene Schritt ist markiert. Details aufklappen, Voraussetzungen lesen und fehlende Nachweise ergänzen.
Statuscode|Was bedeutet grün oder erledigt?|Der aktuelle Nachweis genügt. Eine spätere Änderung wichtiger Angaben kann den Schritt wieder öffnen.
Statuscode|Was bedeutet rot oder gesperrt?|Pilotregel, abgelaufene Frist oder fehlende Freigabe prüfen. Bei unklarer Ursache die Leitung mit der Aktennummer kontaktieren.
Einwandbehandlung|Der Kunde sagt, das Angebot sei zu teuer. Was antworte ich?|Frage nach dem Vergleichsangebot und dem gewünschten Budget. Vergleiche Leistungsumfang und Nebenleistungen. Versprich keinen ungeprüften Nachlass.
Einwandbehandlung|Der Kunde möchte noch überlegen. Was tun?|Frage nach offenen Punkten, kläre die Gültigkeit des Angebots und vereinbare einen konkreten Rückruftermin.
Einwandbehandlung|Der Kunde lehnt die Provision ab. Was sage ich?|Kläre, auf welche Vereinbarung er sich bezieht. Erläutere Schuldner und Erfolgsbedingung anhand der Akte. Übergib Streitfälle an die Leitung.
Support|Was tun bei einer Reklamation?|Sachverhalt, Zeitpunkt und gewünschte Lösung dokumentieren. Supportfall an die zuständige Person übergeben und bis zur Klärung offen lassen.
Sicherheit|Ich sehe eine fremde Akte. Was mache ich?|Keine Daten kopieren. Ansicht schließen und den Inhaber mit Zeitpunkt und betroffener Ansicht informieren.
Support|Warum fehlt ein Auftrag im Portal?|Prüfe Freigabestatus, Nachweise, Team und Zuweisung. Bitte die Leitung um Prüfung der Einzelphase und einer möglichen Vertretung.
Tools|Wie erfasse ich Arbeitszeit?|Arbeitszeit öffnen, passende Aufgabe wählen, Beginn und Ende prüfen. Fehler mit Datum und korrektem Zeitraum an die Leitung melden.
Rollen|Warum kann ich nicht selbst freigeben?|Eingereichte Änderungen benötigen eine zweite Person mit Prüfzugriff. Bei Rückfragen die konkrete Akte und den Schritt nennen.`.split('\n'))faq.push(line.split('|'))
gwInviteProfiles={roles:Object.keys(roles),types,recommend}
customElements.define('gw-team',Team)
})();






