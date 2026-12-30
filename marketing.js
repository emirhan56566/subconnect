// Gewerkora Marketing · owner workspace
const gwAdSource=new URLSearchParams(location.search).get('gw_ad');
function gwMarketingConsent(){
 return gwAdSource && ownerUuid(gwAdSource)?'<label><input id="gw-source-ok" type="checkbox"> Freiwillig die Anzeigenkennung mit meiner Anfrage speichern, damit Gewerkora den Werbeerfolg auswerten kann.</label>':'';
}
function parseCosts27(raw,state){
 const lines=raw.trim().split(/\r?\n/).filter(x=>x.trim())
 if(!lines.length||lines.length>250)throw Error('Bitte 1 bis 250 Kostenzeilen einfügen.')
 const seen=new Set(state.costs.map(c=>[c.ad,c.date,String(c.bill||'').trim().toLowerCase()].join('|')))
 return lines.map((line,i)=>{
 const parts=line.split(';').map(x=>x.trim()),[date,code,value,bill]=parts
 const ads=state.ads.filter(a=>a.id===code||a.external&&a.external===code)
 const error=t=>{throw Error('Zeile '+(i+1)+' · '+t)}
 if(parts.length!==4||!bill||bill.length>100)error('Datum, Anzeigen-ID, Betrag und eindeutige Belegposition erforderlich.')
 if(ads.length!==1)error('Unbekannte oder mehrdeutige Anzeigen-ID.')
 if(!/^\d{4}-\d{2}-\d{2}$/.test(date)||!Number.isFinite(Date.parse(date))||new Date(date).toISOString().slice(0,10)!==date)error('Datum prüfen.')
 if(!/^\d{1,8}([.,]\d{1,2})?$/.test(value)||!(Number(value.replace(',','.'))>0))error('Positiven Eurobetrag angeben.')
 const ad=ads[0].id,key=[ad,date,bill.toLowerCase()].join('|')
 if(seen.has(key))error('Diese Belegposition ist für Anzeige und Tag bereits erfasst.')
 seen.add(key)
 return {ad,name:'Kosten · '+bill,date,bill,amount:Number(value.replace(',','.'))}
 })
}
function gwMarketingSeed(){
 const channels=['Google Ads','Kleinanzeigen','Quoka','markt.de','Locanto','Facebook','Instagram','TikTok','YouTube','LinkedIn','XING','Microsoft Advertising','nebenan.de','Google Unternehmensprofil','Gelbe Seiten','Das Örtliche','11880','Google SEO','Bing SEO','Gewerkora','Auftragsbörse','Blog','Newsletter','Empfehlungen','Flyer','Partner','Fahrzeugwerbung','Zeitungsanzeigen'].map((name,i)=>({name,id:'c'+i,type:[1,2,3,4].includes(i)?'Marktplatz':i===0||i===11?'Suchanzeigen':i<11?'Social Media':i<17?'Lokal':i<19?'SEO':i<24?'Eigener Kanal':'Offline & Partner',status:i<2?'Geplant':'Zu prüfen',budget:[250,150][i]||0}));
 const plans=[{name:'Kundengewinnung · Monat 1',id:'start',target:'Private Bauherren, Unternehmen und Hausverwaltungen',note:'30 Tage testen. Kleinanzeigen zunächst kostenlos. Bezahlte Sichtbarkeit erst nach qualifizierten Anfragen prüfen.'}];
 return {config:[{id:'settings',name:'30-Tage-Plan',budget:500,reserve:50,pool:50}],channels,plans,ads:['Fachbetriebe für Ihr Projekt finden','Handwerkervermittlung und Projektservice','Nachunternehmer finden'].map((name,i)=>({name,id:crypto.randomUUID(),channel:i===1?'c1':'c0',plan:'start',status:'Entwurf',note:i===1?'Wir unterstützen Sie bei der Suche nach passenden Fachbetrieben und beim Vergleich der Angebote. Schreiben Sie uns, was Sie wo und wann planen.':'Beschreiben Sie Ihr Bauvorhaben. Gewerkora unterstützt Sie bei der Suche nach geeigneten Fachbetrieben.'})),assets:[],costs:[],leads:[],history:[],tasks:['Zielgruppen und Regionen festlegen','Werbekonten und Plattformregeln prüfen','Unternehmensprofile einrichten','Texte und Bilder vorbereiten','Landingpages prüfen','Herkunftserfassung testen','Anzeigen intern freigeben','Veröffentlichung dokumentieren','Anfragen täglich prüfen','Kosten wöchentlich vergleichen','Monatsbericht und Folgeplanung'].map((name,i)=>({name,id:'t'+i,area:[1,2,2,4,4,3,3,3,6,7,8][i],status:'Offen',plan:'start'}))};
}
customElements.define('gw-marketing',class extends HTMLElement{
 async connectedCallback(){
 this.innerHTML='Marketing wird geladen …';
 try{
 let result=await ownerActionRpc('gw_marketing_board');
 if(!this.isConnected)return;
 if(!result.rev)result=await ownerActionRpc('gw_marketing_board',{p_rev:0,p_state:gwMarketingSeed()});
 if(!this.isConnected)return;
 this.use(result);this.page=0;this.draw();
 }catch{this.innerHTML='<p role="alert">Marketing konnte nicht geladen werden. Sitzung bestätigen und erneut öffnen.</p>'}
 }
 use(r){
 this.rev=r.rev;this.s=r.state;this.cases=r.cases;
 for(const c of r.cases)if(c.ad&&!this.s.leads.some(l=>l.job===c.id)&&this.s.ads.some(a=>a.id===c.ad))this.s.leads.push({id:c.id,job:c.id,name:c.inquiry||c.ord,ad:c.ad,date:c.created.slice(0,10),status:'Neu',source:'Anzeigenlink'});
 }
 draw(edit='',id='',filter=''){
 const s=this.s,config=s.config[0],today=berlinDate(),E=esc,eur=n=>Number(n).toLocaleString('de-DE',{style:'currency',currency:'EUR'}),sum=(a,k)=>a.reduce((n,x)=>n+Math.round(100*(+x[k]||0)),0)/100;
 const get=(k,v)=>s[k].find(x=>x.id===v)||{}, name=(k,v)=>get(k,v).name||'–', cs=v=>this.cases.find(x=>x.id===v)||{};
 const tabs=['Cockpit','Strategie & Ziele','Werbekanäle','Kampagnen & Anzeigen','Werbestudio','Kalender','Kundenanfragen','Budget & Controlling','Assistent & Berichte','Prozessleitfaden'];
 const choices=k=>s[k].map(x=>[x.id,x.name]),opts=a=>a.split('|').map(v=>[v,v]),plan=['plan','Kampagne',choices('plans'),1],ad=['ad','Anzeige',choices('ads'),1],date=['date','Datum','date',1],url=['url','Link (https)','url'],amount=['amount','Betrag €','number',1],status=a=>['status','Status',opts(a),1],region=['region','Region'],target=['target','Zielgruppe'],start=['start','Start','date'],end=['end','Ende','date'],budget=['budget','Budget €','number'];
 const fields={
 config:[budget,['reserve','Reserve €','number'],['pool','Weitere Marktplätze · gemeinsames Budget €','number'],start],
 plans:[target,region,start,end,['goal','Ziel Anfragen','count']],
 channels:[['type','Kategorie','text',1],status('Zu prüfen|Geplant|Aktiv|Pausiert|Archiviert'),budget,url,['contact','Ansprechpartner'],['rules','Plattformregeln']],
 ads:[plan,['channel','Kanal',choices('channels'),1],status('Entwurf|In Vorbereitung|Zur Freigabe|Freigegeben|Geplant|Online|Pausiert|Abgelaufen|Archiviert'),start,end,target,region,['trade','Gewerk'],['variant','A/B-Variante'],url,['external','Externe Anzeigen-ID'],['asset','Werbematerial',choices('assets')],['views','Aufrufe','count'],['clicks','Klicks','count']],
 assets:[['type','Format',opts('Text|Bild|Video|Landingpage|Vorlage'),1],url],
 tasks:[plan,date.slice(0,3),['area','Arbeitsbereich',tabs.map((t,i)=>[String(i),t])],status('Offen|In Arbeit|Erledigt')],
 leads:[ad,date,['job','ERP-Akte',this.cases.map(c=>[c.id,[c.inquiry,c.ord,c.region].filter(Boolean).join(' · ')])],status('Neu|Qualifiziert|Gewonnen|Verloren'),['revenue','Vermittlungserlös €','number'],['variable','Arbeitsaufwand und variable Kosten €','number']],
 costs:[ad,date,amount,['bill','Rechnungsnummer'],url]};
 const titles={config:'Budgetplan',plans:'Kampagne',channels:'Werbekanal',ads:'Anzeige',assets:'Werbematerial',tasks:'Maßnahme',leads:'Anfrage',costs:'Ausgabe'};
 this.actions=[];
 const button=(label,fn,cl='')=>'<button type="button" class="'+cl+'" data-m="'+(this.actions.push(fn)-1)+'">'+E(label)+'</button>',go=i=>{this.page=i;this.draw()},open=(k,x)=>this.draw(k,x?.id),row=(k,x)=>button(x.name,()=>open(k,x),'link');
 const live=x=>x.status==='Online'&&(!x.end||x.end>=today)&&(!x.start||x.start<=today);
 const metrics=ads=>{
 const ids=new Set(ads.map(a=>a.id)),linked=x=>ids.has(x.ad),leads=s.leads.filter(linked),won=leads.filter(l=>l.status==='Gewonnen'||(cs(l.job).ord&&l.status!=='Verloren')),spent=sum(s.costs.filter(linked),'amount'),rev=sum(won,'revenue');
 return {spent,rev,db:rev-spent-sum(leads,'variable'),n:leads.length,q:leads.filter(l=>l.status==='Qualifiziert'||won.includes(l)).length,w:won.length,online:ads.filter(live).length,views:sum(ads,'views'),clicks:sum(ads,'clicks')};
 };
 const m=metrics(s.ads),rest=config.budget-m.spent,allocated=sum(s.channels,'budget')+config.pool+config.reserve,tasks=s.tasks.filter(t=>t.status!=='Erledigt').sort((a,b)=>(a.date||'9999').localeCompare(b.date||'9999'));
 const stats=x=>[eur(x.spent),x.n,x.q,x.w,eur(x.rev),eur(x.db)],heads=['Kosten','Anfragen','Qualifiziert','Aufträge','Erlös','DB'];
 const table=(h,rows)=>rows.length?'<div class="scroll"><table><thead><tr>'+h.map(v=>'<th>'+E(v)+'</th>').join('')+'</tr></thead><tbody>'+rows.map(r=>'<tr>'+r.map(v=>'<td>'+v+'</td>').join('')+'</tr>').join('')+'</tbody></table></div>':'<p>Noch keine Einträge.</p>';
 const list=(k,rows=s[k])=>table([titles[k],'Zuordnung','Stand','Termin'],rows.map(x=>[row(k,x),E(x.ad?name('ads',x.ad):x.channel?name('channels',x.channel):x.plan?name('plans',x.plan):x.type),E(k==='costs'?eur(x.amount):k==='ads'&&x.status==='Online'&&!live(x)?(x.end&&x.end<today?'Abgelaufen':'Geplant'):k==='leads'&&cs(x.job).ord&&x.status!=='Verloren'?'Auftrag vorhanden':x.status||'–'),E(x.date||x.end||x.start||'–')]));
 const alerts=[];
 if(allocated!==config.budget)alerts.push('Budgetverteilung prüfen · '+eur(allocated)+' verplant');
 for(const c of s.channels){
 const v=metrics(s.ads.filter(a=>a.channel===c.id));
 if(c.budget&&v.spent>=c.budget*.8)alerts.push(c.name+' · '+eur(v.spent)+' von '+eur(c.budget)+' verbraucht');
 }
 if(rest<=config.budget*.2)alerts.push('Verfügbar · '+eur(rest));
 for(const a of s.ads){
 const x=metrics([a]);
 if(a.status==='Online'&&a.end&&Date.parse(a.end)-Date.parse(today)<=3*86400000)alerts.push(a.name+' · Laufzeit endet am '+a.end);
 if(x.spent&&!x.n)alerts.push(a.name+' · Kosten ohne erfasste Anfragen. Zuordnung prüfen.');
 if(live(a)&&!a.url&&!a.external)alerts.push(a.name+' · Veröffentlichungsnachweis ergänzen');
 }
 for(const t of tasks)if(t.date&&t.date<today)alerts.push('Überfällig · '+t.name);
 const add=k=>button('+ '+titles[k],()=>open(k),'primary');
 let out='<div class="top"><h2>Marketing</h2>'+(typeof link600==='function'?link600('sales'):'')+(typeof link480==='function'?link480('market','Werbeerfolg & Kostenimport'):'')+add('ads')+'</div><div class="tabs">'+tabs.map((t,i)=>button(t,()=>go(i),this.page===i?'sel':'')).join('')+'</div>';
 const notices=alerts.map(t=>'<p class="warn">'+E(t)+'</p>').join('');
 const channelTable=()=>table(['Kanal','Status','Online','Plan',...heads],s.channels.map(c=>{const x=metrics(s.ads.filter(a=>a.channel===c.id));return [row('channels',c),x.online?'<b>Aktiv</b>':E(c.status),x.online,eur(c.budget),...stats(x)]}).filter((r,i)=>this.page!==0||r[2]||s.channels[i].status==='Aktiv'||s.channels[i].budget||s.ads.some(a=>a.channel===s.channels[i].id)));
 const ratio=(n,d)=>d?eur(n/d):'–';
 const actions=(rows)=>rows.map(t=>'<div class="line">'+row('tasks',t)+' '+E(t.date||'')+button('Öffnen →',()=>go(+t.area||0))+'</div>').join('')||'Alle Maßnahmen abgeschlossen.';
 if(edit){
 const x=get(edit,id),f=[['name','Bezeichnung','text',1],...fields[edit],['note',edit==='ads'?'Anzeigentext':'Notizen / Inhalt','textarea']];
 out+='<h3>'+titles[edit]+'</h3><form class="editor">'+f.map(([key,label,type,required])=>{
 const v=x[key]??(key==='date'?today:'');
 const attr=' name="'+key+'" '+(required?'required ':'');
 return '<label>'+E(label)+(Array.isArray(type)?'<select'+attr+'><option value="">Auswählen</option>'+type.map(([k,t])=>'<option value="'+E(k)+'" '+(String(v)===k?'selected':'')+'>'+E(t)+'</option>').join('')+'</select>':type==='textarea'?'<textarea rows="5" maxlength="8000"'+attr+'>'+E(v)+'</textarea>':'<input maxlength="500" type="'+(type==='count'?'number':type)+'" '+attr+(['number','count'].includes(type)?'min="0" max="100000000" step="'+(type==='count'?'1':'0.01')+'" ':'')+'value="'+E(v)+'">')+'</label>';
 }).join('')+'<div><button class="primary" type="submit">Intern speichern</button> '+button('Zurück',()=>this.draw())+'</div><p role="alert"></p></form>';
 if(/^https:\/\//i.test(x.url||''))out+='<a rel="noopener noreferrer" target="_blank" href="'+E(x.url)+'">Hinterlegten Link öffnen ↗</a>';
 if(edit==='ads'&&id){
 const link=new URL('/',location.origin);link.searchParams.set('gw_ad',id);
 out+='<h4>Anzeigenlink für Pilotanfragen</h4><input readonly value="'+E(link.href)+'">'+gwMarketingQR(link.href)+'<p>Zuordnung bei freiwilliger Angabe und internem Status Online. Keine automatische Schaltung.</p>'+button('Als Variante kopieren',()=>{this.draw('ads');const form=this.querySelector('form');for(const k of ['name','plan','channel','region','target','trade','note','asset'])form.elements.namedItem(k).value=x[k]||'';form.elements.namedItem('status').value='Entwurf';})+list('leads',s.leads.filter(l=>l.ad===id))+list('costs',s.costs.filter(c=>c.ad===id));
 }
 if(edit==='leads'&&x.job&&cs(x.job).id)out+=button('ERP-Akte öffnen',()=>run(async()=>{opsCase=x.job;opsTab=cs(x.job).ord?'orders':'cases';erpCaseTab='overview';view='operations';caseResearchRadius=100;return ''}));
 if(['channels','plans'].includes(edit)&&id){
 const ads=s.ads.filter(a=>a[edit==='plans'?'plan':'channel']===id);
 out+=table(heads,[stats(metrics(ads))])+list('ads',ads)+list('leads',s.leads.filter(l=>ads.some(a=>a.id===l.ad)));
 }
 if(id)out+=s.history.filter(h=>h.id===id).reverse().map(h=>'<details><summary>'+E(h.time+' · '+h.name)+'</summary><pre>'+E(JSON.stringify(h.previous,null,2))+'</pre></details>').join('');
 this.save=async form=>{
 const d=Object.fromEntries(new FormData(form)),next=structuredClone(s);
 for(const [k,,t] of f)if(['number','count'].includes(t))d[k]=Number(d[k]||0);
 if(!d.name.trim())throw Error('Bezeichnung fehlt.');
 if(d.url&&!/^https:\/\//i.test(d.url))throw Error('Bitte HTTPS-Link eintragen.');
 if(d.end&&d.start&&d.end<d.start)throw Error('Ende liegt vor dem Start.');
 if(edit==='leads'&&d.job&&s.leads.some(l=>l.job===d.job&&l.id!==id))throw Error('ERP-Akte ist bereits zugeordnet.');
 if(edit==='ads'&&d.status==='Online'&&(!d.start||(!d.url&&!d.external)))throw Error('Bitte Start und Anzeigenlink oder externe ID angeben.');
 if(edit==='config'&&(!d.budget||d.reserve+d.pool>d.budget))throw Error('Budget und Reserve prüfen.');
 const item={...x,...d,id:id||crypto.randomUUID()};
 if(id)next[edit][next[edit].findIndex(y=>y.id===id)]=item;else next[edit].push(item);
 next.history.push({time:new Date().toLocaleString('de-DE'),id:item.id,name:item.name,previous:x});
 try{await ownerSessionCheck();const r=await ownerActionRpc('gw_marketing_board',{p_rev:this.rev,p_state:next});if(this.isConnected){this.use(r);this.draw()}}
 catch{throw Error('Speicherung nicht bestätigt. Sitzung und aktuellen Stand prüfen, dann erneut öffnen.')}
 };
 }else switch(this.page){
 case 0:
 out+='<div class="tiles">'+[['Budget',eur(config.budget),7],['Ausgaben',eur(m.spent),7],['Verfügbar',eur(rest),7],['Online',m.online,3],['Anfragen',m.n,6],['Aufträge',m.w,6],['Erlös',eur(m.rev),7],['Deckungsbeitrag',eur(m.db),8]].map(([k,v,i])=>button(k+'\n'+v,()=>go(i),'tile')).join('')+'</div><progress max="'+Number(config.budget)+'" value="'+m.spent+'"></progress>'+notices+'<h3>Werbekanäle</h3>'+channelTable()+button('Alle Kanäle →',()=>go(2))+'<h3>Online</h3>'+list('ads',s.ads.filter(live))+'<h3>Nächste Maßnahmen · '+(s.tasks.length-tasks.length)+' / '+s.tasks.length+' erledigt</h3>'+actions(tasks.slice(0,3));break;
 case 1:out+=add('plans')+list('plans')+button('Budgetplan bearbeiten',()=>open('config',config));break;
 case 2:out+=add('channels')+channelTable();break;
 case 3:out+=add('plans')+list('plans')+list('ads');break;
 case 4:out+=add('assets')+list('assets')+'<h3>Textentwürfe</h3>'+list('ads',s.ads.filter(a=>a.status==='Entwurf'));break;
 case 5:out+=add('tasks')+notices+table(['Datum','Termin','Eintrag'],[...s.tasks,...s.ads,...s.plans].flatMap(x=>['date','start','end'].filter(k=>x[k]).map(k=>[E(x[k]),{date:'Aufgabe',start:'Start',end:'Ende'}[k],row(s.ads.includes(x)?'ads':s.tasks.includes(x)?'tasks':'plans',x)])).sort((a,b)=>a[0].localeCompare(b[0])))+list('tasks');break;
 case 6:out+=add('leads')+list('leads')+'<p>ERP-Auftragsnummern zählen als Abschlüsse, sofern der Eintrag nicht als verloren markiert ist. Erlöse und Kosten manuell erfassen.</p>';break;
 case 7:{
 let preview=null
 out+='<details><summary>Werbekosten aus Tabelle importieren</summary><p>Eine Zeile pro Belegposition ohne Kopfzeile. Format YYYY-MM-TT;Anzeigen-ID;Euro;Belegposition. Interne oder externe Anzeigen-ID verwenden.</p>'+table(['Anzeige','Interne ID','Externe ID'],s.ads.map(x=>[E(x.name),E(x.id),E(x.external||'–')]))+'<textarea data-costlines rows="5" aria-label="Kostenzeilen" placeholder="2026-12-20;ABC;24,90;RG-1001-1"></textarea>'+button('Vorschau prüfen',()=>{
 const box=this.querySelector('[data-costpreview]'),raw=this.querySelector('[data-costlines]').value
 preview=null
 try{let items=parseCosts27(raw,s),total=sum(items,'amount');preview={raw,items}
 box.innerHTML=table(['Tag','Anzeige','Kosten','Beleg'],items.map(i=>[E(i.date),E(name('ads',i.ad)),eur(i.amount),E(i.bill)]))+'<strong>Summe '+eur(total)+' · Restbudget danach '+eur(rest-total)+'</strong>'+(total>rest?'<p class="warn">Der Plan wird überschritten.</p>':'')
 }catch(e){box.textContent=e.message}
 })+'<div role="status" data-costpreview></div>'+button('Geprüfte Kosten übernehmen',async()=>{
 const box=this.querySelector('[data-costpreview]');if(!preview||preview.raw!==this.querySelector('[data-costlines]').value){box.textContent='Bitte aktuelle Eingabe erneut prüfen.';preview=null;return}
 this.pending=true
 try{let next=structuredClone(s);for(let item of preview.items)next.costs.push({...item,id:crypto.randomUUID()})
 await ownerSessionCheck();const r=await ownerActionRpc('gw_marketing_board',{p_rev:this.rev,p_state:next});this.use(r);this.draw()
 }catch{box.textContent='Speicherung ungeklärt. Vor erneutem Import den aktuellen Stand laden.';preview=null}finally{this.pending=false}
 })+'</details>';out+=button('Budgetplan bearbeiten',()=>open('config',config))+add('costs')+notices+table(['Plan','Kanalbudgets','Weitere Marktplätze','Reserve','Verfügbar'],[[config.name&&E(config.name),eur(sum(s.channels,'budget')),eur(config.pool),eur(config.reserve),eur(rest)]])+channelTable()+list('costs');break;
 }case 8:{
 const variants=new Map
 for(let ad of s.ads.filter(a=>a.variant?.trim())){let key=[ad.plan,ad.channel,ad.variant.trim()].join('|');if(!variants.has(key))variants.set(key,[]);variants.get(key).push(ad)}
 const pct=(n,d)=>d?(n*100/d).toLocaleString('de-DE',{maximumFractionDigits:1})+' %':'–'
 out+='<h3>Variantenvergleich</h3><p>Je Kampagne und Kanal. Vergleich nur bei ähnlicher Laufzeit und Zielgruppe. Fehlende Klicks und Erlöse bitte nachtragen.</p>'+table(['Kampagne / Kanal','Variante','Klickrate','Anfragen je Klick','Aufträge','Kosten je Auftrag','Erlös je Werbe-Euro'],[...variants.values()].map(ads=>{let v=metrics(ads),a=ads[0];return [E(name('plans',a.plan)+' / '+name('channels',a.channel)),E(a.variant),pct(v.clicks,v.views),pct(v.n,v.clicks),v.w,ratio(v.spent,v.w),v.spent?(v.rev/v.spent).toFixed(2):'–']}))+(variants.size?'':'<p>Trage bei zwei Anzeigen derselben Kampagne und desselben Kanals die Varianten A und B ein.</p>')
 out+=button('Bericht drucken / PDF',()=>window.print())+button('Textvorschlag erstellen',()=>{this.draw('assets');const f=this.querySelector('form').elements;f.namedItem('name').value='Projektanfrage · '+(s.plans[0].region||'Gewerkora');f.namedItem('type').value='Text';f.namedItem('note').value='Planen Sie ein Bauvorhaben'+(s.plans[0].region?' in '+s.plans[0].region:'')+'? Gewerkora unterstützt Sie bei der Suche nach passenden Fachbetrieben. Teilen Sie uns Gewerk, Ort und Wunschtermin mit.'});
 out+='<h3>Auswertung und regelbasierte Hinweise</h3>'+notices+table(['Je Anfrage','Je qualifizierter Anfrage','Je Auftrag','Abschlussquote','Aufrufe','Klicks'],[[ratio(m.spent,m.n),ratio(m.spent,m.q),ratio(m.spent,m.w),m.n?(100*m.w/m.n).toFixed(1)+' %':'–',m.views,m.clicks]]);
 for(const [k,key] of [['plans','plan'],['ads','id']])out+=table([titles[k],...heads],s[k].map(a=>[row(k,a),...stats(metrics(s.ads.filter(x=>x[key]===a.id)))]));
 const months=[...new Set([...s.costs,...s.leads].map(l=>l.date.slice(0,7)))].sort().reverse();
 out+=table(['Monat der Erfassung','Ausgaben','Anfragen','Aufträge','Erlöse'],months.map(v=>{
 const ls=s.leads.filter(l=>l.date.startsWith(v)),ws=ls.filter(l=>l.status==='Gewonnen'||(cs(l.job).ord&&l.status!=='Verloren'));
 return [E(v),eur(sum(s.costs.filter(c=>c.date.startsWith(v)),'amount')),ls.length,ws.length,eur(sum(ws,'revenue'))]}));
 for(const key of ['region','sector']){
 const buckets=new Map();
 for(const l of s.leads){const label=key==='date'?l.date.slice(0,7):cs(l.job)[key]||get('ads',l.ad)[key==='sector'?'trade':key]||'Offen';buckets.set(label,(buckets.get(label)||0)+1)}
 out+=table([{date:'Monat',region:'Region',sector:'Gewerk'}[key],'Anfragen'],Array.from(buckets,([v,n])=>[E(v),n]));
 }
 out+='<p>DB = erfasste Erlöse gewonnener Aufträge abzüglich Werbeausgaben und variabler Kosten. Fehlende Beträge zählen als 0. Leistungsdaten werden manuell gepflegt.</p>';break}
 case 9:out+=add('tasks')+actions(tasks)+list('tasks',s.tasks.filter(t=>t.status==='Erledigt'));break;
 }
 this.innerHTML='<style>gw-marketing{display:block;background:white;padding:clamp(10px,2vw,24px);border:1px solid #dce4df;border-radius:16px;min-width:0;overflow-wrap:anywhere}gw-marketing .top,gw-marketing .line,gw-marketing .tabs{display:flex;align-items:center;justify-content:space-between;flex-wrap:wrap;gap:6px;margin:10px 0}gw-marketing .tabs{justify-content:flex-start}gw-marketing button{font:600 14px system-ui;border:0;border-radius:9px;padding:10px;background:#edf3f2;color:#23464b;width:auto;cursor:pointer}gw-marketing button:is(.sel,.primary,:hover){background:#12665b;color:white}gw-marketing .tiles,gw-marketing .editor{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,190px),1fr));gap:10px;margin:18px 0}gw-marketing .tile{white-space:pre-line;text-align:left;line-height:1.9;border-top:4px solid #168779;background:#f3f7f6;font-size:18px}gw-marketing .tile::first-line{font-size:13px;font-weight:500}gw-marketing .tile:nth-child(3n){border-color:#e9a43c}gw-marketing .tile:nth-child(3n+1){border-color:#7663d5}gw-marketing .scroll{overflow:auto;margin:12px 0}gw-marketing table{width:100%;border-collapse:collapse;text-align:left;font-size:14px}gw-marketing :is(th,td){padding:9px 7px;border-bottom:1px solid #e6edec;white-space:nowrap}gw-marketing .link{color:#11665a;background:transparent;text-align:left;padding:5px 0;white-space:normal;min-width:95px}gw-marketing .warn,gw-marketing [role=alert]:not(:empty){padding:10px;background:#fff2d6;color:#894811}gw-marketing :is(input,textarea,select,progress){width:100%;min-width:0;accent-color:#147868}gw-marketing label{min-width:0}gw-marketing .editor :is(div,p,label:has(textarea)){grid-column:1/-1}gw-marketing pre{white-space:pre-wrap}</style>'+out+'<small>Interne Planung · Keine externe Schaltung oder Abbuchung · Stand '+this.rev+'</small>';
 this.onclick=e=>{const b=e.target.closest('[data-m]');if(b&&!this.pending)this.actions[b.dataset.m]()};
 this.onsubmit=async e=>{e.preventDefault();e.stopPropagation();if(this.pending)return;this.pending=true;const f=e.target;try{await this.save(f)}catch(err){f.querySelector('[role=alert]').textContent=err.message}finally{this.pending=false}};
 }
});
// QR version 5-L, single Reed-Solomon block, mask 0, byte mode.
function gwMarketingQR(text){
 const bytes=Array.from(new TextEncoder().encode(text));if(bytes.length>106)return '';
 const bits=[],push=(v,n)=>{for(let i=n-1;i>=0;i--)bits.push(v>>i&1)};
 push(4,4);push(bytes.length,8);bytes.forEach(v=>push(v,8));push(0,4);
 for(let i=0;bits.length<864;i++)push(i%2?17:236,8);
 const mul=(a,b)=>{let r=0;while(b){if(b&1)r^=a;b>>=1;a=(a<<1)^((a&128)?285:0)}return r};
 let g=[1],alpha=1;
 for(let i=0;i<26;i++){g=[...g,0].map((x,j)=>x^mul(g[j-1]||0,alpha));alpha=mul(alpha,2)}
 const rem=Array(26).fill(0);
 for(let i=0;i<864;i+=8){let v=bits.slice(i,i+8).reduce((a,b)=>2*a+b,0)^rem.shift();rem.push(0);for(let j=0;j<26;j++)rem[j]^=mul(g[j+1],v)}
 rem.forEach(v=>push(v,8));
 const m=Array.from({length:37},()=>Array(37).fill(null));
 for(let i=0;i<37;i++)m[6][i]=m[i][6]=1-i%2;
 for(const [x,y,r] of [[3,3,4],[33,3,4],[3,33,4],[30,30,2]])for(let a=-r;a<=r;a++)for(let b=-r;b<=r;b++){
 const d=Math.max(Math.abs(a),Math.abs(b));if(m[y+b]?.[x+a]!==undefined)m[y+b][x+a]=+(r===2?d!==1:d!==2&&d!==4)
 }
 for(let i=0;i<15;i++){const bit=0x77c4>>i&1;
 if(i<8){m[i<6?i:i+1][8]=bit;m[8][36-i]=bit}
 else{m[8][i===8?7:14-i]=bit;m[i+22][8]=bit}}
 m[29][8]=1;
 let k=0,up=true;
 for(let x=36;x>0;x-=2){if(x===6)x--;for(let j=0;j<37;j++)for(let col of [x,x-1]){
 const y=up?36-j:j;if(m[y][col]===null)m[y][col]=(bits[k++]||0)^((y+col+1)%2)
 }up=!up}
 const path=m.map((r,y)=>r.map((v,x)=>v?'M'+x+' '+y+'h1v1h-1z':'').join('')).join('');
 const svg='<svg xmlns="http://www.w3.org/2000/svg" width="270" height="270" viewBox="-4 -4 45 45"><rect x="-4" y="-4" width="45" height="45" fill="white"/><path d="'+path+'"/></svg>';
 return '<a download="Gewerkora-QR.svg" href="data:image/svg+xml;charset=utf-8,'+encodeURIComponent(svg)+'">'+svg+' QR-Code speichern</a>';
}

