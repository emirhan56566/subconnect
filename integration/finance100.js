// Test accounts only. Money is persisted in cents, document versions in the ledger.
gwFix('R190 check','Rechnungsdaten oder Besteuerung prüfen.','Stammdaten neu übernehmen und Steuerhinweis, Empfänger und Positionen prüfen.')
const f100Labels={reopen170:'Auftrag wiedereröffnet',draft:'Entwurf',review:'Zur Prüfung',rejected:'Korrektur nötig',approved:'Freigegeben',sent:'Versendet',cancelled:'Storniert',discarded:'Verworfen',new:'Rechnung erstellen',replace:'Ersatzrechnung erstellen',save:'Entwurf speichern',submit:'Zur Freigabe einreichen',withdraw:'Zurückziehen',approve:'Rechnung freigeben',reject:'Zur Korrektur zurückgeben',send:'Versand vormerken',dispatch280:'Versand simulieren',deliver280:'Zustellung bestätigen',fail280:'Fehlschlag simulieren',pay:'Zahlung simulieren',refund:'Rückzahlung simulieren',credit:'Teilkorrigieren',cancel:'Rechnung stornieren',remind:'Erinnerung / Mahnung erstellen',extend:'Zahlungsziel verlängern',dispute:'Streitstatus ändern',discard:'Entwurf verwerfen',commission:'Provision bestätigen',settle:'Finanzvorgang abschließen',stage:'Bearbeitung im Test beenden',finish:'Testabschluss bestätigen',import:'Übernahme aus R91',open:'Rechnung öffnen',list:'Rechnungen & Freigaben',close:'Schließen',pdf:'PDF herunterladen'}
for(const [k,msg,help] of [
 ['plan','Vergütung oder Leistungsabschluss stimmt nicht mit der Rechnung überein.','Vergleiche Bruttobetrag und Vergütungsplanung. Prüfe alle Schritte bis einschließlich Phase 8 und bestätige die PDF-Prüfung.'],
 ['input','Die Belegdaten sind unvollständig oder zu umfangreich.','Prüfe Positionen, Menge, Preis und Datum. Nutze maximal 60 Positionen und ein kleines Logo.'],
 ['reason','Die Begründung fehlt.','Gib mindestens drei Zeichen im Feld Begründung ein.'],
 ['fields','Pflichtfelder fehlen oder sind ungültig.','Prüfe Empfänger, Adressen, E-Mail, IBAN, Leistungszeitraum und Zahlungsziel.'],
 ['peer','Die zweite Freigabe erfordert eine berechtigte Person.','Prüfe die Zuweisung und das direkte Freigaberecht in Phase 9 oder ziehe den Entwurf zur Korrektur zurück.'],
 ['amount','Der Betrag passt nicht zum aktuellen Saldo.','Prüfe den offenen Betrag. Rückzahlungen dürfen den Zahlungseingang nicht überschreiten.']
])gwFix('R100 '+k,msg,help)
const f100Money=c=>Number.isSafeInteger(c)?cockpitMoney(String(c)):'–'
const f100Due=t=>t.gross-t.credit-t.paid
const f100Late=t=>t.state==='sent'&&t.delivery280!=='sent'&&f100Due(t)>0&&t.due<berlinDate()
const f100Status=t=>!t?'Noch kein Beleg':t.state==='cancelled'?(t.paid?'Storniert · Rückzahlung offen':'Storniert'):t.state==='approved'&&t.delivery280==='queued'?'Versand vorgemerkt':t.state==='approved'&&t.delivery280==='failed'?'Versand fehlgeschlagen':t.state==='sent'&&t.delivery280==='sent'?'Zustellung offen':t.state!=='sent'?f100Labels[t.state]:t.dispute?'Strittig':f100Due(t)<0?'Überzahlung':!f100Due(t)?'Bezahlt':f100Late(t)?'Überfällig':t.paid?'Teilzahlung':'Zahlung offen'
const f100Btn=(a,label='',data='',secondary=false)=>'<button type="button" class="'+(secondary?'alt':'')+'" data-f100="'+a+'" data-ref="'+esc(data)+'">'+esc(label||f100Labels[a]||a)+'</button>'
const f100Mark='<div class="f100-mark">TESTBETRIEB · Keine Forderung, kein echter Versand oder Geldfluss</div>'
async function f100RPC(j,op='read',b=null,v=null,p={}){
 const access=token
 if(!gwWorkspace()||(!profile?.owner&&!profile?.staff_role))throw Error('processSession')
 const r=await http('/rest/v1/rpc/gw_finance100',{j,op,b,v,p})
 if(!r?.test_only||access!==token||!gwWorkspace())throw Error('unknownSave')
 return r
}
function hold280(r){
 const rules=r.rules280
 if(r.blocked)return 'Offenen Supportfall vor einer Mahnung klären.'
 if(['pause','rates'].includes(rules?.hold))return 'Mahnungen pausiert. In der Finanzübersicht unter Offen die Vereinbarung prüfen.'
 if(rules?.next&&rules.next>r.today)return 'Nächste Mahnprüfung ab '+rules.next+'.'
 if(r.history?.some(e=>e.op==='remind'&&new Date(e.at).toLocaleDateString('sv-SE',{timeZone:'Europe/Berlin'})===r.today))return 'Für heute wurde bereits eine Mahnung erstellt.'
 return ''
}
function f100Actions(r){
 if(r.finished)return []
 const t=r.bill
 if(!t)return ['new']
 if(r.peer)return ['approve','reject']
 const due=f100Due(t)
 if(t.state==='cancelled')return [...(t.paid?['refund']:[]),...(r.hasReplacement||t.paid?[]:['replace'])]
 if(['draft','rejected'].includes(t.state))return ['save','submit','discard']
 if(t.state==='review')return t.doc.reviewer?['withdraw']:['approve','reject','withdraw']
 if(t.state==='approved')return t.delivery280==='queued'?['dispatch280','fail280','cancel']:['send','cancel','credit']
 if(t.delivery280==='sent')return ['deliver280','fail280','cancel']
 const a=[]
 if(due>0){
 if(!t.dispute)a.push('pay','extend')
 if(!t.dispute&&f100Late(t)&&t.level<4&&!hold280(r))a.push('remind')
 }
 if(!due&&!t.dispute&&r.eligible&&r.plan===t.gross-t.credit){
 if(!r.checked)a.push('commission')
 else if(!r.settled)a.push('settle')
 }
 if(t.paid&&!t.dispute)a.push('refund')
 return [...a,'dispute','credit','cancel']
}
function f100Card(r){
 if(r.error)return '<p role="alert">Rechnungen nicht geladen. Sitzung prüfen und Akte neu laden.</p>'
 const t=r.bill
 return '<div class="f100">'+f100Mark+'<strong>'+esc(t?.num||f100Status(t))+'</strong><div>'+esc(t?f100Status(t)+' · '+f100Money(t.gross-t.credit):'Geplante Provision '+f100Money(r.plan))+'</div><div class="f100-row">'+f100Btn(t?'open':'new',t?(t.state==='draft'||t.state==='rejected'?'Entwurf bearbeiten':'Rechnung öffnen'):'Rechnung erstellen')+(t?.state==='cancelled'&&!t.paid&&!r.hasReplacement?f100Btn('replace'):'')+f100Btn('list','','',true)+'</div></div>'
}
async function f100Load(d,j,n,c){
 if(d.invoice||d.closed||!profile?.owner)return
 let r
 try{r=await f100RPC(j.id)}catch{r={error:true,job:j.id}}
 Object.defineProperty(d,'ledger100',{value:r})
 const t=r.bill
 r.defaults={project:j.title,order:n.order_number||n.inquiry_number,channel:d.ad_source||'',customer:r.payer==='buyer'?c?.name:'',email:r.payer==='buyer'?c?.email:'',destination:r.payer==='buyer'?[c?.street,c?.zip,c?.city].filter(Boolean).join(' '):'',trade:j.trade,period:[d.schedule?.start_on,d.schedule?.end_on].filter(Boolean).join(' – ')}
 f100Project(d,r)
}
function f100Project(d,r){
 d.finished170=!!r.finished
 const t=r.bill
 const live=t&&!['cancelled','discarded'].includes(t.state)
 const sent=live&&t.state==='sent'&&t.delivery280!=='sent'
 const done=[live&&t.state!=='draft'&&t.state!=='rejected',live&&['approved','sent'].includes(t.state),sent,sent&&!f100Due(t)&&!t.dispute,r.checked,r.settled]
 const names=['Rechnung erstellen','Rechnung prüfen und freigeben','Rechnung versenden','Zahlungseingang überwachen','Provision abrechnen','Finanzvorgang abschließen']
 const guides=['Entwurf bearbeiten und zur Freigabe einreichen.','In Finanzen die Rechnung prüfen und freigeben.','E-Mail vormerken, Versand simulieren und Zustellung bestätigen.','Zahlungen, Rückzahlungen und offene Beträge prüfen.',r.plan!==t?.gross-t?.credit?'Vergütungsplanung und Rechnungsbetrag abgleichen.':'Provisionsbetrag abgleichen und bestätigen.','Abrechnung bestätigen und Phase 10 öffnen.']
 const steps=[]
 for(const x of d.steps){
 if(x.phase_no===9){
 for(const i of (x.key==='commission'?[4,5]:[['invoice','approval','sent','paid'].indexOf(x.key)])){
 if(i<0)continue
 steps.push({...x,phase_title:'Rechnung & Zahlung · Test',key:i===5?'settle':x.key,title:names[i],guide:r.error?'Teststand nicht verfügbar. Akte neu laden.':guides[i],mode:'auto',done:!!done[i],pilot_block:false,eligible:false,waiting:false,current:false,stale:false,recorded_at:null})
 }
 }else if(['internal_stage','closed'].includes(x.key)){
 const last=x.key==='closed'
 steps.push({...x,title:f100Labels[last?'finish':'stage'],guide:'Testabschluss ohne Änderung am echten Auftrag.',done:!!(last?r.finished:r.staged),mode:'auto',current:false,eligible:!!(last?r.staged:r.ready)})
 }else steps.push(x)
 }
 d.steps=steps;d.step_count=steps.length;d.step_done=steps.filter(x=>x.done).length
 d.phase_done=gwProcessPhases(d).filter(x=>x.complete).length
 d.next=steps.find(x=>!x.done)||null
 if(d.next?.phase_no===9)d.next.eligible=!r.error
}
function f100Step(d,x){
 const r=d.ledger100
 if(r.error)return f100Card(r)
 if(x.key==='invoice')return f100Card(r)
 if(x.done)return x.key==='closed'?'<strong>Test abgeschlossen · Echtauftrag unverändert</strong>':''
 if(x.phase_no===9){
 if(d.next?.key!==x.key)return ''
 return x.key==='approval'?f100Btn('list'):f100Btn('open',x.title)
 }
 if(!r.settled)return '<button type="button" data-gw-phase="9">Zur Rechnung →</button>'
 if(r.blocked)return '<button type="button" data-erp-case-tab="support">Offene Supportfälle prüfen</button>'
 return x.eligible?f100Btn(x.key==='closed'?'finish':'stage'):''
}
const f100Groups=[
 ['Rechnungssteller',{issuer:'Unternehmen',address:'Anschrift',contact:'Kontakt',taxId:'Steuernummer / USt-IdNr.'}],
 ['Empfänger',{recipient190:'Empfängerart',number190:'Stammnummer',customer:'Rechnungsempfänger',person:'Ansprechpartner',destination:'Rechnungsanschrift',email:'E-Mail'}],
 ['Auftrag und Termine',{order:'Auftragsnummer',project:'Projekt',contract:'Vertrag',date:'Rechnungsdatum',period:'Leistungszeitraum',due:'Zahlungsziel'}],
 ['Provision',{base:'Auftragswert €',fixed:'Grundgebühr €',rate:'Provision %'}],
 ['Zahlungsdaten und Texte',{iban:'IBAN',bic:'BIC',reference:'Verwendungszweck',intro:'Einleitung',terms:'Zahlungsbedingungen',notice190:'Steuerhinweis',footer:'Fußzeile'}],
 ['Interne Zuordnung',{trade:'Gewerk',channel:'Marketingkanal',employee:'Mitarbeiter',company:'Fachbetrieb'}]
]
function f100Field(k,l,v='',type='text'){
 if(k==='tax')return '<label>Steuersatz<select data-field="tax">'+['','0','7','19'].map(t=>'<option value="'+t+'" '+(String(v)===t?'selected':'')+'>'+(t?t+' %':'Wählen')+'</option>').join('')+'</select></label>'
 const att=' data-field="'+k+'" maxlength="1000"'
 return '<label>'+esc(l)+(type==='area'?'<textarea'+att+'>'+esc(v||'')+'</textarea>':'<input type="'+type+'"'+att+' value="'+esc(String(v??''))+'">')+'</label>'
}
function f100Line(x){
 return '<div class="f100-line">'+Object.entries({title:'Leistung',qty:'Menge',unit:'Einheit',price:'Netto / Einheit €',tax:'USt. % (0, 7, 19)'}).map(([k,l])=>f100Field(k,l,x[k])).join('')+f100Btn('remove','Entfernen','',true)+'</div>'
}
function f100Defaults(r){
 const due=new Date(r.today+'T12:00Z');due.setUTCDate(due.getUTCDate()+14)
 return {issuer:'Gewerkora',date:r.today,due:due.toISOString().slice(0,10),reference:r.defaults?.order,lines:[{title:'Vermittlungsprovision',qty:'1',unit:'Pauschale',price:'',tax:''}],...r.defaults}
}
function f100Fields(root){
 return Object.fromEntries([...root.querySelectorAll('[data-field]')].map(e=>[e.dataset.field,e.value.trim()]))
}
function f100Doc(dialog){
 const d=f100Fields(dialog.querySelector('[data-head]'))
 d.lines=[...dialog.querySelectorAll('.f100-line')].map(el=>{
 const x=f100Fields(el)
 for(const k of ['qty','price','tax'])x[k]=x[k].replace(',','.')
 return x
 })
 d.logo=dialog.logo100||''
 return d
}
function f100Calc(d){
 let net=0,vat=0
 const rows=(d.lines||[]).map(x=>{
 const n=Math.round((Number(x.qty)*Number(x.price)+1e-8)*100)
 const tax=Math.round(n*Number(x.tax)/100)
 net+=n;vat+=tax
 return [x.title,x.qty+' '+x.unit,f100Money(Math.round(Number(x.price)*100)),d.notice190===small190&&x.tax==='0'?'steuerfrei':x.tax+' %',f100Money(n+tax)].join('  ·  ')
 })
 return {net,vat,gross:net+vat,rows}
}
function f100Text(d,num,e){
 const c=f100Calc(d),p=e?.payload
 const lines=['GEWERKORA     /     TESTBELEG · Keine echte Forderung',e?(e.op==='remind'?(p.level===1?'Zahlungserinnerung':'Mahnung '+(p.level-1)):(e.op==='credit'?'Teilgutschrift ':'Stornobeleg ')+p.number):'Rechnung '+(num||'· Entwurf'),e?'Bezug '+num+' · '+p.date:'Rechnungsdatum '+gwCaseDate(d.date),'',d.issuer,d.address,d.contact,d.taxId,'','An '+(d.customer||'…'),d.number190?'Stammnummer '+d.number190:'',d.person,d.destination,d.email,d.notice190,'',d.project,'Auftrag '+(d.order||'–')+' · Vertrag '+(d.contract||'–'),'Leistungszeitraum '+(d.period||'–')]
 if(e)return [...lines,p.reason,e.op==='remind'?'Offener Betrag '+f100Money(p.outstanding):'Korrektur brutto '+f100Money(-p.amount),d.iban,d.bic].filter(Boolean)
 return [...lines,d.intro,d.base||d.fixed||d.rate?'Basis '+(d.base||0)+' € · Grundgebühr '+(d.fixed||0)+' € · '+(d.rate||0)+' %':'',d.notice190===small190?'Leistung · Menge · Einzelpreis · Steuer · Betrag':'Leistung · Menge · Einzelpreis netto · USt. · Brutto',...c.rows,d.notice190===small190?'':'Netto '+f100Money(c.net)+'   USt. '+f100Money(c.vat),(d.notice190===small190?'Gesamtbetrag ':'Gesamt brutto ')+f100Money(c.gross),'Fällig am '+gwCaseDate(d.due),d.terms,'IBAN '+(d.iban||'–')+'   BIC '+(d.bic||'–'),d.reference,d.footer].filter(Boolean)
}
function f100Preview(d,num,e){
 return (d.logo?'<img alt="Firmenlogo" src="'+esc(d.logo)+'">':'')+f100Text(d,num,e).map((v,i)=>'<div class="f100-p'+i+'">'+esc(v)+'</div>').join('')
}
// Render the same text and optional logo into paginated, self-contained A4 PDFs.
async function f100PDF(d,num,e,original){
 if(original&&!e)return new Blob([Uint8Array.from(atob(original),c=>c.charCodeAt(0))],{type:'application/pdf'})
 const canvas=document.createElement('canvas');canvas.width=1240;canvas.height=1754
 const ctx=canvas.getContext('2d'),pages=[]
 let y
 function start(){
 ctx.fillStyle='white';ctx.fillRect(0,0,1240,1754);ctx.fillStyle='#174e49'
 ctx.font='bold 22px sans-serif';ctx.fillText('TESTBETRIEB   /   '+(num||'ENTWURF')+'   /   '+(pages.length+1),80,1690)
 y=100
 }
 function finish(){pages.push(atob(canvas.toDataURL('image/jpeg',.91).split(',')[1]))}
 start()
 if(d.logo){
 const im=new Image();im.src=d.logo;await im.decode()
 const scale=Math.min(300/im.width,110/im.height)
 ctx.drawImage(im,80,y,im.width*scale,im.height*scale);y+=155
 }
 for(const [i,text] of f100Text(d,num,e).entries()){
 const font=i===1?'bold 42px sans-serif':i===0?'bold 25px sans-serif':'25px sans-serif'
 ctx.font=font
 for(const part of String(text).split('\n')){
 let line=''
 const put=()=>{if(y>1610){finish();start();ctx.font=font}ctx.fillText(line,80,y);y+=i===1?66:42;line=''}
 for(const ch of part){if(ctx.measureText(line+ch).width>1070)put();line+=ch}
 put()
 }
 }
 finish()
 const objects=['<< /Type /Catalog /Pages 2 0 R >>','<< /Type /Pages /Count '+pages.length+' /Kids ['+pages.map((_,i)=>(3+i*3)+' 0 R').join(' ')+'] >>']
 pages.forEach((jpg,i)=>{
 const n=3+i*3,stream='q 595 0 0 842 0 0 cm /I Do Q'
 objects.push('<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /XObject << /I '+(n+1)+' 0 R >> >> /Contents '+(n+2)+' 0 R >>','<< /Type /XObject /Subtype /Image /Width 1240 /Height 1754 /ColorSpace /DeviceRGB /BitsPerComponent 8 /Filter /DCTDecode /Length '+jpg.length+' >>\nstream\n'+jpg+'\nendstream','<< /Length '+stream.length+' >>\nstream\n'+stream+'\nendstream')
 })
 let body='%PDF-1.4\n',xref='xref\n0 '+(objects.length+1)+'\n0000000000 65535 f \n'
 objects.forEach((o,i)=>{xref+=String(body.length).padStart(10,'0')+' 00000 n \n';body+=(i+1)+' 0 obj\n'+o+'\nendobj\n'})
 body+=xref+'trailer\n<< /Size '+(objects.length+1)+' /Root 1 0 R >>\nstartxref\n'+body.length+'\n%%EOF'
 return new Blob([Uint8Array.from(body,c=>c.charCodeAt(0))],{type:'application/pdf'})
}
function f100Editor(d,r){
 return '<div data-head>'+f100Groups.map(([title,fields],i)=>'<details '+(i===1?'open':'')+'><summary>'+title+'</summary><div class="f100-grid">'+Object.entries(fields).map(([k,l])=>f100Field(k,l,d[k],['date','due'].includes(k)?'date':['terms','intro','footer','address','destination'].includes(k)?'area':'text')).join('')+'</div>'+(i===0?'<label>Logo (PNG oder JPEG, max. 150 KB)<input type="file" accept="image/png,image/jpeg" data-logo></label>'+f100Btn('delLogo','Logo entfernen','',true):i===3?f100Btn('tariff','Provisionsstaffel berechnen')+f100Btn('apply','Provision in erste Position übernehmen'):'')+'</details>').join('')+'<label>Prüfung und Freigabe<select data-field="reviewer"><option value="">Inhaber</option>'+(r.reviewers||[]).map(u=>'<option value="'+esc(u.uid)+'" '+(d.reviewer===u.uid?'selected':'')+'>'+esc(u.display_name)+' · Vier Augen</option>').join('')+'</select></label></div><h3>Rechnungspositionen</h3><div data-lines>'+d.lines.map(f100Line).join('')+'</div><div class="f100-row">'+f100Btn('add','+ Position','',true)+f100Btn('reload','Auftragsdaten übernehmen','',true)+'</div>'
}
function f100History(r){
 return '<details><summary>Verlauf und Belege ('+r.history.length+')</summary>'+r.history.map(e=>{
 const p=e.payload
 return '<article><b>V'+e.rev+' · '+esc(f100Labels[e.op]||e.op)+'</b><br>'+esc(gwProcessDate(e.at))+' · '+esc(e.actor)+'<p>'+esc([p.number,p.reason,p.amount?f100Money(p.amount):'',p.note,p.due,p.to,p.cc,p.bcc,p.subject,p.body,p.attachment,Array.isArray(p.files)?p.files.join(', '):''].filter(Boolean).join(' · '))+'</p>'+(['cancel','credit','remind'].includes(e.op)?f100Btn('receipt','Beleg als PDF',e.id):p.doc&&!issued400(r.bill)?f100Btn('version','Entwurf als PDF',e.id,true):'')+'</article>'
 }).join('')+'</details>'
}
function f100Controls(r){
 const t=r.bill,due=f100Due(t),acts=f100Actions(r)
 let out='<p>Plan '+f100Money(r.plan)+' · Beleg '+f100Money(t.gross)+' · Korrekturen '+f100Money(t.credit)+' · Bezahlt '+f100Money(t.paid)+'</p>'
 if(['sent','cancelled'].includes(t.state))out+='<strong>'+(due<0?'Rückzahlung offen ':'Forderung offen ')+f100Money(Math.abs(due))+'</strong> · Frist '+esc(gwCaseDate(t.due))+' · Mahnstufe '+t.level
 if(t.state==='cancelled'&&t.paid)out+='<p>Die Testzahlung bleibt erhalten. Erstattung separat unter Rückzahlung simulieren. Eine Ersatzrechnung übernimmt keine Zahlung.</p>'
 if(t.state==='approved'&&t.delivery280==='failed')out+='<p>Versand fehlgeschlagen. Empfänger und E-Mail prüfen und neu vormerken.</p>'
 if(t.dispute)out+='<p>Zahlung strittig. Nach Klärung den Streitstatus ändern.</p>'
 if(t.replaces)out+='<p>Ersatz für '+esc(t.replaces)+'</p>'
 if(r.payer==='supplier'&&acts.includes('save'))out+='<p>Die Vergütungsplanung nennt den Fachbetrieb als Rechnungsempfänger. Bitte dessen Daten prüfen und eintragen.</p>'
 if(!r.eligible)out+='<p>Vor der Freigabe Auftrag übernehmen, Vergütung planen und Phasen 1–8 abschließen.</p>'
 if(t.state==='sent'&&r.plan!==t.gross-t.credit)out+='<p role="alert">Planbetrag und korrigierter Betrag weichen ab. Vergütungsplanung prüfen.</p>'
 if(r.history[0]?.op==='reject')out+='<p>Grund der Rückgabe · '+esc(r.history[0].payload.reason)+'</p>'
 if(acts.includes('approve'))out+='<label><input type="checkbox" data-seen100> Ich habe Rechnungsdaten, Beträge und Vorschau geprüft.</label>'
 if(t.state==='review'&&t.doc.reviewer&&!r.peer)out+='<p>Wartet auf die ausgewählte Prüfperson.</p>'
 if(t.state==='sent'&&due>0&&hold280(r))out+='<p>'+esc(hold280(r))+'</p>'
 if(acts.includes('save')&&r.rules280?.threshold>0&&r.plan>=r.rules280.threshold)out+='<p>Vier-Augen-Freigabe erforderlich. Unter „Prüfung und Freigabe“ eine zweite berechtigte Person auswählen.</p>'
 if(acts.includes('send'))out+='<details open><summary>E-Mail · Simulation</summary>'+f100Field('to','Empfänger',t.doc.email)+f100Field('cc','CC')+f100Field('bcc','BCC')+f100Field('subject','Betreff','Rechnung '+t.num)+f100Field('body','Nachricht','Guten Tag,\nanbei erhalten Sie die Rechnung '+t.num+'.\nFreundliche Grüße\n'+t.doc.issuer,'area')+'<p>Anhang · '+esc(t.num)+'.pdf</p><label>Weitere Testanhänge (nur Dateinamen protokolliert)<input type="file" multiple data-files100></label>'+f100Btn('mail','E-Mail-Vorschau','',true)+'<p data-mail100></p></details>'
 if(acts.includes('pay')||acts.includes('refund')||acts.includes('credit'))out+=f100Field('amount','Betrag für Zahlung, Rückzahlung oder Teilkorrektur (€)',(Math.abs(due)/100).toFixed(2).replace('.',','))+f100Field('note','Zahlungsnachweis / Referenz')
 if(acts.includes('extend'))out+=f100Field('due','Neues Zahlungsziel',t.due,'date')
 if(acts.some(a=>['reject','cancel','remind','refund','extend','dispute','fail280'].includes(a)))out+=f100Field('reason','Begründung / Mahntext','','area')
 if(t.credit)out+='<div class="f100-row">'+r.history.filter(e=>['cancel','credit'].includes(e.op)).map(e=>f100Btn('receipt',e.payload.number+' · PDF',e.id,true)).join('')+'</div>'
 if(!r.peer&&r.job)out+=f100Btn('case','Zur Auftragsakte','',true)
 if(r.settled)out+='<p>Finanzvorgang abgeschlossen.</p>'
 return out+'<div class="f100-row">'+acts.map((a,i)=>f100Btn(a,a==='dispute'?(t.dispute?'Streitfall klären':'Als strittig markieren'):a==='remind'?(t.level?'Mahnung '+t.level+' erstellen':'Zahlungserinnerung erstellen'):'','',i>0&&a!=='submit')).join('')+'</div>'
}
function f100Close(){
 const el=document.querySelector('#finance100')
 if(el){el.close();el.remove()}
}
async function f100Show(r){
 if(profile?.owner&&['draft','rejected'].includes(r.bill.state)){
  r.master190=await api190('context',r.job)
  r.defaults=defaults190(r,r.master190)
 }
 f100Close()
 const t=r.bill,edit=['draft','rejected'].includes(t.state)
 const d=edit?{...f100Defaults(r),...t.doc}:t.doc
 if(edit&&r.master190){
  if(t.doc?.recipient190&&t.doc.recipient190!==r.defaults.recipient190)Object.assign(d,recipient190(r.master190,t.doc.recipient190),t.doc)
  if(!t.doc?.recipient190&&t.doc?.customer&&t.doc.customer!==r.defaults.customer)Object.assign(d,recipient190(r.master190,'custom'),t.doc)
  for(const k of ['customer','person','destination','email','number190'])if(!d[k]&&d.recipient190===r.defaults.recipient190&&(!t.doc?.customer||t.doc.customer===r.defaults.customer))d[k]=r.defaults[k]
 }
 if(edit&&t.replaces&&t.rev===1){const dates=f100Defaults(r);d.date=dates.date;d.due=dates.due}
 const el=document.createElement('dialog');el.id='finance100';el.className='f100'
 el.r100=r;el.logo100=d.logo
 el.innerHTML='<header class="f100-row"><strong>'+esc(t.num||'Rechnung erstellen')+' · '+esc(f100Status(t))+'</strong>'+f100Btn('close','','',true)+'</header>'+f100Mark+'<div class="f100-split"><section>'+(issued400(t)?'<div class="issued400"><strong>🔒 Rechnung festgeschrieben</strong><p>Die Ausgabe verwendet den Stand der Freigabe. Zahlungen und Korrekturbelege werden separat erfasst.</p></div>':edit?f100Editor(d,r):'')+'<div data-operations>'+f100Controls(r)+'</div>'+f100History(r)+'</section><section><div class="f100-row"><strong>Belegvorschau</strong>'+f100Btn('pdf',issued400(t)?'Original-PDF':'PDF herunterladen','',true)+'</div><div class="f100-sheet"></div></section></div><p role="alert" data-error100></p>'
 document.body.append(el)
 const sheet=el.querySelector('.f100-sheet')
 if(r.original&&!edit){
 const url=URL.createObjectURL(new Blob([Uint8Array.from(atob(r.original),c=>c.charCodeAt(0))],{type:'application/pdf'}))
 const frame=document.createElement('iframe');frame.title='Originalrechnung';frame.src=url;sheet.append(frame)
 el.addEventListener('close',()=>URL.revokeObjectURL(url),{once:true})
 }else sheet.innerHTML=f100Preview(d,t.num)
 el.addEventListener('input',()=>{if(edit){el.dirty=true;sheet.innerHTML=f100Preview(f100Doc(el),t.num)}})
 el.addEventListener('cancel',e=>{e.preventDefault();el.querySelector('[data-f100=close]').click()})
 if(edit){
 if(r.master190)bind190(el,r,d)
 const firstIssue=document.createElement('button')
 firstIssue.type='button';firstIssue.className='alt';firstIssue.textContent='Nächstes fehlendes Feld anzeigen'
 firstIssue.onclick=()=>{
  const doc=f100Doc(el),c=r.master190?.company||{}
  if(!c.regime||!c.valid||c.valid>doc.date){launch190('company',null,3);return}
  let key=['issuer','address','taxId','customer','destination','email','iban','date','period','due','project'].find(k=>!doc[k]?.trim())
  let input=key?el.querySelector('[data-head] [data-field="'+key+'"]'):[...el.querySelectorAll('.f100-line [data-field]')].find(x=>['title','qty','tax','price'].includes(x.dataset.field)&&!x.value.trim())
  if(!input&&doc.lines.some(l=>l.tax==='0')&&!doc.notice190)input=el.querySelector('[data-head] [data-field=notice190]')
  if(input){const fold=input.closest('details');if(fold)fold.open=true;input.focus();input.scrollIntoView({block:'center'})}
  else el.querySelector('[data-error100]').textContent=issues190(doc,r).join(' · ')||'Grundangaben vollständig. Vorschau und Vergütungsplan prüfen.'
 }
 el.querySelector('[data-head]').before(firstIssue)
 const hint=document.createElement('p');hint.setAttribute('role','status');sheet.before(hint)
 const show=()=>{const v=f100Calc(f100Doc(el)).gross
 hint.textContent=!r.plan?'Vergütung zuerst in der Akte festlegen.':v===r.plan?'Bruttobetrag stimmt mit dem Vergütungsplan überein.':'Abweichung zum Vergütungsplan: '+f100Money(v-r.plan)+' · Positionen, Steuer und vereinbarte Vergütung vor Einreichung prüfen.'}
 el.addEventListener('input',show);show()
 }
 el.showModal()
}
document.addEventListener('change',async ev=>{
 const el=ev.target.closest?.('#finance100')
 if(!el||!ev.target.matches('[data-logo]'))return
 const file=ev.target.files[0];if(!file)return
 if(file.size>150000||!['image/png','image/jpeg'].includes(file.type)){el.querySelector('[data-error100]').textContent='Bitte PNG oder JPEG bis 150 KB wählen.';return}
 const reader=new FileReader()
 reader.onload=()=>{el.logo100=reader.result;el.dispatchEvent(new Event('input'))}
 reader.readAsDataURL(file)
})
const f100Filters={'Alle Belege':()=>true,'Entwürfe':t=>t.state==='draft','Zur Prüfung':t=>t.state==='review','Korrekturen':t=>t.state==='rejected','Freigegeben':t=>t.state==='approved','Versendet':t=>t.state==='sent','Zahlungen · offen':t=>t.state==='sent'&&t.delivery280!=='sent'&&f100Due(t)>0,'Teilzahlungen':t=>t.paid&&f100Due(t)>0,'Rückzahlungen offen':t=>f100Due(t)<0,'Mahnwesen · überfällig':f100Late,'Mahnstufen':t=>t.level>0,'Streitfälle':t=>t.dispute,'Provisionen · bezahlt':t=>t.state==='sent'&&!f100Due(t),'Archiv · Stornobelege':t=>t.credit>0,'Archiv · verworfen':t=>t.state==='discarded'}
async function f100Inbox(){
 try{
 const {rows}=await f100RPC(null,'list')
 return rows.length?'<section class="f100"><h2>Meine Rechnungsprüfungen</h2>'+f100Mark+rows.map(t=>'<article class="f100-row">'+esc(t.doc.project)+' · '+esc(f100Money(t.gross))+f100Btn('record','Prüfung öffnen',t.job+'|'+t.id)+'</article>').join('')+'</section>':''
 }catch{return ''}
}
async function f100List(){
 try{
 const {rows}=await f100RPC(null,'list')
 return '<section class="f100" data-ledger="'+esc(JSON.stringify(rows))+'">'+f100Mark+(profile?.owner?'<button type="button" data-open280>Finanzübersicht · '+rows.filter(t=>t.state==='review').length+' zur Prüfung</button> ':'')+'<button type="button" data-open220="finance">Zahlungsabgleich &amp; E-Rechnungen</button><div class="f100-grid"><label>Bereich<select data-filter100>'+Object.keys(f100Filters).map(k=>'<option>'+k+'</option>').join('')+'</select></label><label>Suche<input type="search" data-find100 placeholder="Nummer, Auftrag, Empfänger"></label>'+['employee','company','trade','channel'].map((k,i)=>'<label>'+['Mitarbeiter','Fachbetrieb','Gewerk','Marketingkanal'][i]+'<select data-tag100="'+k+'"><option value="">Alle</option>'+[...new Set(rows.map(t=>t.doc[k]).filter(Boolean))].map(x=>'<option>'+esc(x)+'</option>').join('')+'</select></label>').join('')+'<label>Belegdatum ab<input type="date" data-from100></label><label>bis<input type="date" data-until100></label></div><div data-results100>'+f100Rows(rows)+'</div><details><summary>Finanzeinstellungen</summary>Nur Simulation · Nummernkreise GW-TEST und GW-ST-TEST. Standardmäßig prüft der Inhaber. Bei geeigneten Testakten stehen zugewiesene Mitarbeiter mit Finanzfreigabe zur Auswahl. Zahlungsziel und Bankdaten stehen im Rechnungseditor.</details></section>'
 }catch{return '<p role="alert">Finanzliste nicht verfügbar. Bitte Inhabersitzung prüfen und neu laden.</p>'}
}
function f100Rows(rows){
 const own=rows.filter(t=>!t.peer&&['approved','sent','cancelled'].includes(t.state)),sum=fn=>f100Money(own.reduce((n,t)=>n+fn(t),0))
 const fields={'Ausgestellt':sum(t=>t.gross),'Korrekturen':sum(t=>t.credit),'Zahlungen abzüglich Erstattungen':sum(t=>t.paid),'Offen':sum(t=>t.state==='sent'&&t.delivery280!=='sent'?Math.max(0,f100Due(t)):0),'Überfällig':sum(t=>f100Late(t)?f100Due(t):0),'Zu erstatten':sum(t=>Math.max(0,-f100Due(t)))}
 return '<h3>Eigene Testbelege · Bruttobeträge</h3><div class="f100-grid">'+Object.entries(fields).map(([k,v])=>'<article>'+k+'<br><strong>'+esc(v)+'</strong></article>').join('')+'</div><h3>'+rows.length+' Belege · '+rows.filter(t=>t.state==='review').length+' zur Prüfung</h3>'+rows.map(t=>'<article class="f100-row"><div><strong>'+esc(t.num||'Entwurf #'+t.id)+'</strong><br>'+esc([t.doc.customer,t.doc.order,t.doc.project].filter(Boolean).join(' · '))+'</div><div>'+esc(f100Status(t))+'<br>'+esc(f100Money(t.gross-t.credit))+'</div>'+f100Btn('record',t.state==='review'?'Prüfung öffnen':issued400(t)?'Vorgang öffnen':'Öffnen',t.job+'|'+t.id)+invoiceAction400(t)+'</article>').join('')
}
document.addEventListener('input',ev=>{
 const el=ev.target.closest?.('[data-ledger]');if(!el)return
 const q=s=>el.querySelector('[data-'+s+'100]').value
 const rows=JSON.parse(el.dataset.ledger).filter(t=>f100Filters[q('filter')](t)&&[t.num,t.doc.order,t.doc.customer,t.doc.project].join(' ').toLowerCase().includes(q('find').toLowerCase())&&(!q('from')||t.doc.date>=q('from'))&&(!q('until')||t.doc.date<=q('until'))&&[...el.querySelectorAll('[data-tag100]')].every(e=>!e.value||t.doc[e.dataset.tag100]===e.value))
 el.querySelector('[data-results100]').innerHTML=f100Rows(rows)
})
document.addEventListener('click',async ev=>{
 const b=ev.target.closest?.('[data-f100]')
 if(!b||!gwWorkspace()||busy)return
 const el=b.closest('#finance100'),a=b.dataset.f100,ref=b.dataset.ref
 if(a==='close'){if(!el.dirty||confirm('Ungespeicherte Eingaben verwerfen?'))f100Close();return}
 if(el?.saving||b.disabled)return
 const r=el?.r100||gwProcessCurrent?.ledger100,t=r?.bill
 const input=()=>el.dispatchEvent(new Event('input'))
 const fields=()=>f100Fields(el.querySelector('[data-operations]'))
 const body=el?fields():{}
 if(el)el.querySelector('[data-error100]').textContent=''
 try{
 if(a==='case'){
 if(el.dirty&&!confirm('Ungespeicherte Eingaben verwerfen?'))return
 f100Close()
 await run(async()=>{opsCase=r.job;opsTab='orders';erpCaseTab='process';gwProcessSelectedJob=r.job;gwProcessSelectedPhase=9;orderDocFocus='gw-process-phase-detail'})
 return
 }
 if(a==='list'){await run(async()=>{opsCase='';opsTab='approval_review';view='operations'});return}
 if(a==='add'){el.querySelector('[data-lines]').insertAdjacentHTML('beforeend',f100Line({unit:'Stück',qty:'1',price:'0',tax:r.defaults?.lines?.[0]?.tax||''}));input();return}
 if(a==='remove'){if(el.querySelectorAll('.f100-line').length<2)throw Error('R100 input');b.closest('.f100-line').remove();input();return}
 if(a==='delLogo'){el.logo100='';input();return}
 if(a==='reload'){
 if(r.master190){el.querySelector('[data-refresh]').click();return}
 if(!r.defaults)throw Error('R100 case')
 for(const [k,v] of Object.entries(r.defaults)){const f=el.querySelector('[data-field="'+k+'"]');if(f&&v)f.value=v}
 input();return
 }
 if(a==='tariff'){
 const amount=el.querySelector('[data-field=base]').value.trim()
 if(!/^\d{1,9}([,.]\d{1,2})?$/.test(amount))throw Error('R100 input')
 const cents=Math.round(Number(amount.replace(',','.'))*100)
 const tariff=await gwCommissionRead(r.job)
 if(!el.isConnected||amount!==el.querySelector('[data-field=base]').value.trim())return
 const net=gwCommissionQuote(tariff.anchors,cents)
 if(net==null){el.querySelector('[data-error100]').textContent='Auftragswert außerhalb der Staffel. Bitte Tarifgrenzen prüfen.';return}
 const first=el.querySelector('.f100-line')
 if(!confirm('Tarif '+tariff.id+' · '+f100Money(Number(net))+' netto inkl. Grundgebühr. Erste Position ersetzen? Die vereinbarte Provision bleibt unverändert.'))return
 for(const [k,v] of Object.entries({title:'Vermittlungsprovision · Tarif '+tariff.id,qty:'1',unit:'Pauschale',price:gwCommissionEu(net),tax:r.defaults?.lines?.[0]?.tax||''}))first.querySelector('[data-field='+k+']').value=v
 for(const k of ['fixed','rate'])el.querySelector('[data-field='+k+']').value=''
 input();return
 }
 if(a==='apply'){
 const d=f100Doc(el),n=x=>Number((x||'0').replace(',','.')),price=n(d.base)*n(d.rate)/100+n(d.fixed)
 if(!Number.isFinite(price)||price<=0)throw Error('R100 input')
 el.querySelector('[data-field=price]').value=price.toFixed(2);el.querySelector('[data-field=qty]').value='1';input();return
 }
 if(a==='mail'){el.querySelector('[data-mail100]').textContent=[body.to,body.cc,body.bcc,body.subject,body.body,t.num+'.pdf'].filter(Boolean).join('\n');return}
 if(a==='issued400'||a==='pdf'&&issued400(t)){
  b.disabled=true
  if(a==='issued400')return await invoicePdf400(...ref.split('|'))
  return await invoicePdf400(r.job,t.id)
 }
 if(a==='version'&&issued400(t))throw Error('R400 locked')
 if(['pdf','receipt','version'].includes(a)){
 const e=r.history.find(x=>x.id===Number(ref)),draft=el.querySelector('[data-head]')
 const doc=e?.payload.doc||(draft?f100Doc(el):t.doc)
 const pdf=await f100PDF(doc,a==='version'?null:t.num,a==='receipt'?e:null,a==='pdf'&&!draft?r.original:null)
 const link=document.createElement('a');link.href=URL.createObjectURL(pdf);link.download=(e?.payload.number||(e?'Beleg-'+e.id:t.num||'Entwurf'))+'.pdf';link.click();setTimeout(()=>URL.revokeObjectURL(link.href),60000);return
 }
 b.disabled=true;if(el)el.saving=true
 if(profile?.owner)await ownerSessionCheck()
 if(!b.isConnected||!gwWorkspace())return
 if(a==='record'){
 const [job,id]=ref.split('|')
 const data=await f100RPC(job,'read',Number(id))
 if(b.isConnected)await f100Show(data)
 return
 }
 if(!r||(!el&&opsCase!==r.job))throw Error('Version changed')
 if(a==='open'){await f100Show(r);return}
 const p={confirm:'yes'}
 if(a==='replace'&&t.paid)throw Error('R280 refund')
 if(a==='save'||a==='submit'){
 p.doc=f100Doc(el)
 if(a==='submit'){
 if(r.payer&&p.doc.recipient190!==r.payer&&!confirm('Der Empfänger weicht von der Vergütungsvereinbarung ab. Zuordnung geprüft?'))return
 const problems=issues190(p.doc,r)
 if(problems.length){el.querySelector('[data-error100]').textContent='Freigabe blockiert · '+problems.join(', ');el.querySelector('.check190')?.scrollIntoView();return}
 const required=['issuer','address','customer','destination','email','iban','date','due','period','project']
 const missing=required.find(k=>!p.doc[k])
 if(missing){
 const input=el.querySelector('[data-field="'+missing+'"]')
 input.closest('details').open=true;input.focus()
 el.querySelector('[data-error100]').textContent='Bitte ausfüllen · '+input.closest('label').textContent
 return
 }
 }
 }
 if(a==='approve')p.seen=el.querySelector('[data-seen100]').checked?'yes':'no'
 if(a==='send')Object.assign(p,body,{files:[...el.querySelector('[data-files100]').files].map(f=>f.name)})
 if(['credit','refund','pay'].includes(a)){
 const raw=body.amount.replace(',','.')
 if(!/^\d{1,7}(\.\d{1,2})?$/.test(raw))throw Error('R100 amount')
 p.amount=Math.round(Number(raw)*100);p.note=body.note
 if(a==='pay'&&p.amount>f100Due(t)){
 if(!confirm('Überzahlung von '+f100Money(p.amount-f100Due(t))+' als Guthaben erfassen? Bis zur Rückzahlung bleibt der Abschluss offen.'))return
 p.excess='yes'
 }
 }
 if(body.reason)p.reason=body.reason
 if(a==='extend')p.due=body.due
 if(['cancel','credit','refund','discard','pay','approve','send','remind','finish'].includes(a)&&!confirm('Testbetrieb · '+f100Labels[a]+' '+(t.num||'')+' '+(p.amount?f100Money(p.amount):a==='cancel'?f100Money(t.gross-t.credit):'')+'?'))return
 const saved=await f100RPC(r.job,a,t?.id||null,t?.rev||null,p)
 if(saved.saved!==a)throw Error('unknownSave')
 f100Close()
 await run(async()=>{
 if(['settle','stage','finish'].includes(a)){
 opsCase=r.job;opsTab='orders';erpCaseTab='process';gwProcessSelectedJob=r.job;gwProcessSelectedPhase=10;orderDocFocus='gw-process-phase-detail'
 }else if(a==='submit'){opsCase='';opsTab='approval_review'}
 else if(opsCase===r.job&&erpCaseTab==='process'){gwProcessSelectedJob=r.job;gwProcessSelectedPhase=9;orderDocFocus='gw-process-phase-detail'}
 return 'Gespeichert · '+f100Labels[a]
 })
 if(!r.peer&&(!opsCase||opsCase===r.job)&&!['discard','submit','settle','stage','finish'].includes(a)&&gwWorkspace()&&profile?.owner){
 const fresh=await f100RPC(r.job,'read',saved.id);fresh.defaults=r.defaults
 await f100Show(fresh)
 }
 }catch(err){
 if(el?.isConnected){const issue=gwFixes.get(err.message)||['Speicherung nicht bestätigt.','Akte neu laden und Belegstatus prüfen.'];el.querySelector('[data-error100]').textContent=issue.join(' ')}
 else gwShowIssue(err)
 }finally{b.disabled=false;if(el)el.saving=false}
})
gwFix('R100 case','Auftragsdaten nicht geladen.','Öffne den Entwurf direkt in der Auftragsakte unter Finanzen.')
