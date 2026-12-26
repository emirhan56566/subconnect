const company190=[
 ['🏢 Unternehmen',{issuer:'Vollständiger rechtlicher Name',brand:'Geschäftsbezeichnung',form:['Rechtsform','Einzelunternehmen','e. K.','GbR','eGbR','UG (haftungsbeschränkt)','GmbH','GmbH & Co. KG','KG','OHG','AG','Sonstige'],owner:'Inhaber',director:'Geschäftsführung',founded:'Gründungsdatum',industry:'Branche',purpose:'Unternehmensgegenstand',color:'Unternehmensfarbe'}],
 ['📍 Anschrift und Kontakt',{address:'Vollständige Geschäftsanschrift inkl. Land',postal:'Postanschrift',billing:'Abweichende Rechnungsanschrift',contact:'Öffentlicher Kontakt',email:'Buchhaltungs-E-Mail',support:'Support-E-Mail',phone:'Telefon',mobile:'Mobil',web:'Webseite'}],
 ['📑 Register und Gewerbe',{tradeNo:'Gewerbenummer / Aktenzeichen',office:'Gewerbeamt',court:'Registergericht',register:'Handels- / Gesellschaftsregister',registerText:'Öffentliche Registerangaben für Dokumente',ihk:'IHK-Nummer',hwk:'HWK-Nummer',operation:'Betriebsnummer',bg:'Berufsgenossenschaft',insurance:'Betriebshaftpflicht'}],
 ['🧾 Steuern',{taxOffice:'Finanzamt',taxNumber:'Betriebliche Steuernummer',vat:'USt-IdNr.',wid:'Wirtschafts-ID',regime:['Umsatzsteuerregelung',['regular','Regelbesteuerung'],['small','Kleinunternehmer § 19'],['other','Sonderfall mit Prüfung']],valid:'Gültig ab',method:['Besteuerung','Soll','Ist'],tax:['Standardsteuersatz (%)','19','7','0'],notice:'Steuerhinweis für Sonderfälle',prices:['Preisbasis im Katalog','Netto','Brutto'],profit:['Gewinnermittlung','EÜR','Bilanz'],year:'Geschäftsjahr'}],
 ['🏦 Bank und Zahlungsziel',{holder:'Kontoinhaber',bank:'Kreditinstitut',iban:'IBAN',bic:'BIC',iban2:'Zweite IBAN',bic2:'Zweite BIC',account:['Rechnungskonto','1','2'],refund:['Erstattungskonto','1','2'],days:'Zahlungsziel in Tagen',terms:'Zahlungsbedingungen'}],
 ['🔢 Nummernkreise',{buyer:'Kundenpräfix',supplier:'Fachbetriebspräfix'}],
 ['📄 Dokumente und Leistungen',{intro:'Einleitung',footer:'Fußzeile',service:'Standardleistung',catalog:'Leistungen und Preise · interne Notizen',commission:'Vergütungsregeln · interne Notizen'}]
]
const person190=[['Stammdaten',{name:'Name / Firma',person:'Ansprechpartner',email:'E-Mail',phone:'Telefon',vat:'USt-IdNr.'}],['Adressen',{address:'Anschrift inkl. PLZ und Ort',billing:'Abweichende Rechnungsanschrift',site:'Leistungsort',note:'Interne Notiz'}]]
const types190={company:'Mein Unternehmen',buyer:'Kunden',supplier:'Fachbetriebe'}
const small190='Steuerbefreiung für Kleinunternehmer gemäß § 19 UStG.'
async function api190(op,j=null,p={}){
 if(!profile?.owner||!gwWorkspace())throw Error('processSession')
 await ownerSessionCheck()
 const session=token
 const result=await http('/rest/v1/rpc/gw_master190',{op,j,p})
 if(!profile?.owner||!gwWorkspace()||session!==token||!result)throw Error('processSession')
 return result
}
function field190(k,label,v='',locked=false){
 const options=Array.isArray(label),title=options?label[0]:label
 const html=options?'<select name="'+k+'"><option value="">Bitte wählen</option>'+label.slice(1).map(o=>{
 const [key,name]=Array.isArray(o)?o:[o,o]
 return '<option value="'+esc(key)+'" '+(key===v?'selected':'')+'>'+esc(name)+'</option>'
 }).join('')+'</select>':/address|billing|note|terms|intro|footer|catalog|registerText|commission/.test(k)?'<textarea maxlength="1800" name="'+k+'">'+esc(v||'')+'</textarea>':'<input name="'+k+'" '+(locked?'readonly':'')+' type="'+(['valid','founded'].includes(k)?'date':k==='days'?'number" min="0" max="365':/email|support/.test(k)?'email':'text')+'" maxlength="250" value="'+esc(v||'')+'">'
 return '<label>'+esc(title)+html+'</label>'
}
function launch190(kind,j=null,group=0){
 const el=document.createElement('dialog')
 el.id='master190'
 el.innerHTML='<header><b>Stammdaten · R390</b><button type="button" class="alt">Schließen</button></header><aside>Testbetrieb · Nur fiktive Daten verwenden. Angaben für Dokumente sind für deren Empfänger sichtbar.</aside><main>Wird geladen …</main><output role="status"></output>'
 document.body.append(el)
 const root=el.querySelector('main'),msg=el.querySelector('output')
 let dirty=false, busy=false, state,logo='',fileBusy=false
 const safe=()=>!busy&&(!dirty||confirm('Ungespeicherte Eingaben verwerfen?'))
 el.querySelector('button').onclick=()=>{if(safe())el.close()}
 el.oncancel=e=>{if(!safe())e.preventDefault()}
 el.onclose=()=>el.remove()
 el.showModal()
 const fail=()=>msg.textContent='Aktion nicht bestätigt. Bitte Inhabersitzung, Pflichtfelder und Versionsstand prüfen und die Ansicht neu öffnen.'
 async function load(code){
  try{state=await api190('list',j);if(el.isConnected)draw(code||state.context[kind]?.code)}catch{fail()}
 }
 function draw(code){
  const co=kind==='company',rows=state.rows.filter(x=>x.kind===kind),row=co?rows[0]:rows.find(x=>x.code===code)
  const d={buyer:'KD',supplier:'FB',days:'14',account:'1',...(row?.data||(!co&&j&&!state.context[kind]?.code?state.context[kind]:{}))}
  const sections=co?company190:person190
  logo=d.logo||''
  root.innerHTML='<h2>'+esc(types190[kind])+' · '+esc(row?.code||(co?'Einrichtung':'Neu'))+'</h2>'+
   (co?'<p data-meter></p><progress max="100"></progress>':'<label>Bestand durchsuchen<input type="search" data-search placeholder="Nummer, Name, E-Mail, Telefon"></label><select data-rows></select><div class="buttons190"><button data-new>Neu anlegen</button>'+(j&&row&&state.context[kind]?.code!==row.code?'<button data-link>Bestehenden Eintrag zuordnen</button>':'')+'</div>')+
   '<form>'+sections.map(([title,fields],i)=>'<details '+(!co||i===group?'open':'')+'><summary>'+title+'</summary><div class="fields190">'+Object.entries(fields).map(([k,l])=>field190(k,l,d[k],co&&['buyer','supplier'].includes(k)&&state.rows.some(x=>x.kind===k))).join('')+'</div>'+
   (co&&i===5?'<p>2–6 Großbuchstaben. Nach der ersten Vergabe gesperrt. Rechnungen erhalten automatisch GW-TEST-Jahr-Nummer bei Freigabe. Die bestehenden Anfrage- und Auftragsnummern bleiben erhalten.</p>':'')+
   (co&&i===6?'<label>Logo · PNG oder JPEG bis 150 KB<input type="file" accept="image/png,image/jpeg"></label><button type="button" data-clear>Logo entfernen</button><span data-logo190></span>':'')+'</details>').join('')+
   '<button type="submit">'+(co?'Unternehmensdaten speichern':row?'Stammdaten speichern':j?'Speichern und zuordnen':'Speichern')+'</button></form>'+
   (row?'<details><summary>Historie · Version '+row.rev+'</summary><div data-history></div></details>':'')+
   (row?.jobs||[]).map(x=>'<p>'+esc(x.numbers?.order_number||x.numbers?.inquiry_number||'Vorgang')+' · '+esc(x.title)+'</p>').join('')
  const form=root.querySelector('form'),f=form.elements
  form.oninput=()=>{dirty=true;if(co)meter()}
  function meter(){
   const req=['issuer','form','address','contact','regime','valid','tax',f.account.value==='2'?'iban2':'iban','days']
   if(f.form.value==='Einzelunternehmen')req.push('owner')
   if(['GmbH','UG (haftungsbeschränkt)','AG','GmbH & Co. KG'].includes(f.form.value))req.push('register','court','director')
   if(f.regime.value==='small')f.tax.value='0'
   f.tax.disabled=f.regime.value==='small'
   const missing=req.filter(k=>!f.namedItem(k).value.trim()).map(k=>f.namedItem(k).closest('label').firstChild.textContent)
   if(!f.vat.value.trim()&&!f.taxNumber.value.trim())missing.push('Steuernummer oder USt-IdNr.')
   const pct=Math.round(100*(1-missing.length/(req.length+1)))
   root.querySelector('progress').value=pct
   root.querySelector('[data-meter]').textContent='Einrichtung '+pct+' % · '+(missing.length?'Offen: '+missing.join(', '):'Grundangaben vorhanden')
   root.querySelector('[data-logo190]').textContent=logo?' Logo hinterlegt':' Kein Logo'
  }
  if(co){
   meter()
   if(!row){
    const example=document.createElement('button')
    example.type='button';example.dataset.demo390='';example.textContent='Fiktive Musterfirma einfügen'
    root.querySelector('progress').after(example)
    example.onclick=()=>{
     if(dirty&&!confirm('Fiktive Angaben in leere Felder einfügen?'))return
     for(const [key,value] of Object.entries({issuer:'Musterbetrieb Test · Einzelunternehmen',form:'Einzelunternehmen',owner:'Max Muster',address:'Testweg 1, 00000 Musterstadt, Deutschland',
      contact:'test@example.invalid',email:'test@example.invalid',taxNumber:'TEST-KEINE-STEUERNUMMER',valid:'2026-01-01',regime:'regular',tax:'19',iban:'DE00-TEST-KEIN-KONTO',holder:'Max Muster',service:'Vermittlungsprovision'})){
      const field=f.namedItem(key)
      if(field&&!field.value&&!field.readOnly)field.value=value
     }
     dirty=true;meter();msg.textContent='Musterwerte zur Prüfung eingesetzt. Erst „Unternehmensdaten speichern“ übernimmt sie für die Testumgebung.'
    }
   }
   root.querySelector('[data-clear]').onclick=()=>{dirty=true;logo='';meter()}
   form.querySelector('[type=file]').onchange=async e=>{
    const file=e.target.files[0];if(!file)return
    if(file.size>150000||!['image/png','image/jpeg'].includes(file.type)){msg.textContent='PNG oder JPEG bis 150 KB wählen.';return}
    const reader=new FileReader();fileBusy=true
    reader.onloadend=()=>{fileBusy=false;if(form.isConnected&&reader.result){logo=reader.result;meter()}}
    reader.readAsDataURL(file)
   }
  }else{
   const select=root.querySelector('[data-rows]'),search=root.querySelector('[data-search]')
   search.oninput=()=>{select.innerHTML='<option value="">Eintrag auswählen</option>'+rows.filter(x=>[x.code,x.data.name,x.data.phone,x.data.email].join(' ').toLowerCase().includes(search.value.toLowerCase())).map(x=>'<option value="'+esc(x.code)+'">'+esc(x.code+' · '+x.data.name)+'</option>').join('')}
   search.oninput();select.value=row?.code||''
   select.onchange=()=>{if(safe()){dirty=false;draw(select.value)}else select.value=row?.code||''}
   root.querySelector('[data-new]').onclick=()=>{if(safe()){dirty=false;draw()}}
   const link=root.querySelector('[data-link]')
   if(link)link.onclick=()=>{if(safe()&&confirm(row.code+' mit diesem Vorgang verknüpfen?'))save('link')}
  }
  if(row){
   const h=root.querySelector('[data-history]')
   h.parentElement.ontoggle=async()=>{if(h.parentElement.open)try{h.textContent=(await api190('history',null,{code:row.code})).versions.map(x=>'V'+x.rev+' · '+new Date(x.at).toLocaleString('de-DE')).join(' / ')}catch{fail()}}
  }
  form.onsubmit=e=>{e.preventDefault();save('save')}
  async function save(op){
   if(busy||fileBusy)return
   const data=Object.fromEntries(new FormData(form))
   if(co){data.tax=f.tax.value;data.logo=logo}
   if(!co&&!data.name.trim()){msg.textContent='Name oder Firma fehlt.';return}
   const previous=state.context[kind]?.code
   const job=op==='link'||!row||previous===row.code?j:null
   if(job&&op==='save'&&previous&&!row&&!confirm('Bestehende Zuordnung durch neuen Eintrag ersetzen?'))return
   const p={kind,code:row?.code,rev:row?.rev||0,previous,data}
   busy=true;msg.textContent='Speichern …'
   try{
    let res=await api190(op,job,p)
    if(res.duplicates){
     msg.textContent='Ähnliche Einträge: '+res.duplicates.join(', ')+'. Im Bestand auswählen und zuordnen.'
     if(!confirm(msg.textContent+' Trotzdem separat anlegen?'))return
     res=await api190(op,job,{...p,separate:'yes'})
    }
    if(!res.saved)throw Error()
    dirty=false;msg.textContent='Gespeichert · '+(co?'Mein Unternehmen':res.code)
    const invoice=document.querySelector('#finance100 [data-refresh]')
    if(invoice&&confirm('Gespeicherte Stammdaten in den offenen Entwurf laden? Individuelle Positionen bleiben erhalten.')){
     el.close();await invoice.reload390();return
    }
    await load(res.code)
   }catch{fail()}finally{busy=false}
  }
 }
 load()
}
function buttons190(j){
 return '<div class="buttons190"><button type="button" data-m190="buyer" data-job="'+esc(j)+'">👤 Als Kunden speichern / zuordnen</button><button type="button" class="alt" data-m190="supplier" data-job="'+esc(j)+'">🛠 Fachbetrieb zuordnen</button>'+(owner350()?shortcut390('files','Dokumentensuche',j)+shortcut390('finance','Rechnungsprüfung',j):'')+'</div>'
}
document.addEventListener('click',e=>{
 const b=e.target.closest('[data-m190]')
 if(b&&profile?.owner&&gwWorkspace()){e.stopPropagation();launch190(b.dataset.m190,b.dataset.job||null,Number(b.dataset.group||0))}
},true)
function recipient190(m,side){
 const p=m[side]||{}
 return {recipient190:side,number190:p.code||'',customer:p.name||'',person:p.person||'',destination:p.billing||p.address||'',email:p.email||''}
}
function defaults190(r,m){
 const c=m.company,account=c.account==='2'?'2':'',small=c.regime==='small'
 const pay=recipient190(m,['buyer','supplier'].includes(r.payer)?r.payer:'custom')
 const order=m.numbers?.order_number||m.numbers?.inquiry_number||r.defaults?.order||''
 const vat=small?'0':c.tax||''
 const due=new Date(r.today+'T12:00Z');due.setUTCDate(due.getUTCDate()+Number(c.days||14))
 return {...r.defaults,...pay,order,reference:[order,pay.number190].filter(Boolean).join(' / '),project:m.project||r.defaults?.project,
 issuer:c.issuer||'',address:c.address||'',contact:c.contact||c.email||'',taxId:c.vat||c.taxNumber||'',
 iban:c['iban'+account]||'',bic:c['bic'+account]||'',intro:c.intro,terms:c.terms,logo:c.logo,
 footer:[c.footer,c.registerText].filter(Boolean).join('\n'),notice190:small?small190:c.notice||'',due:due.toISOString().slice(0,10),
 lines:[{title:c.service||'Vermittlungsprovision',qty:'1',unit:'Pauschale',price:vat?((r.plan||0)/(100+Number(vat))).toFixed(2):'',tax:vat}]}
}
function issues190(d,r){
 const missing=[],c=r.master190?.company||{}
 for(const [k,l] of Object.entries({issuer:'Unternehmen',address:'Geschäftsanschrift',taxId:'Steuernummer oder USt-IdNr.',customer:'Empfänger',destination:'Rechnungsanschrift',email:'E-Mail',iban:'IBAN',date:'Datum',period:'Leistungszeitraum',due:'Zahlungsziel',project:'Projekt'}))if(!d[k]?.trim())missing.push(l)
 if(!c.regime||!c.valid||(c.regime!=='small'&&!['0','7','19'].includes(String(c.tax)))||c.valid>d.date)missing.push('Gültige Besteuerung unter Stammdaten')
 if(d.due&&d.date&&d.due<d.date)missing.push('Zahlungsziel vor Rechnungsdatum')
 if(d.date>r.today)missing.push('Rechnungsdatum liegt in der Zukunft')
 if(d.email&&!/^[^ @]+@[^ @]+[.][^ @]+$/.test(d.email))missing.push('E-Mail-Format')
 if(d.lines.some(x=>!['0','7','19'].includes(x.tax)||!x.title||!(+x.qty>0)||!x.price))missing.push('Positionen und Steuersatz')
 if(c.regime==='small'&&(d.lines.some(x=>x.tax!=='0')||d.notice190!==small190))missing.push('§ 19 ohne Umsatzsteuer und mit Steuerhinweis')
 if(d.lines.some(x=>x.tax==='0')&&!d.notice190)missing.push('Steuerhinweis')
 if(f100Calc(d).gross!==r.plan)missing.push('Abgleich mit Bruttovorgabe')
 return missing
}
function bind190(el,r,d){
 const field=k=>el.querySelector('[data-head] [data-field="'+k+'"]')
 const box=document.createElement('div')
 box.className='check190'
 box.innerHTML='<label>Rechnungsempfänger<select><option value="buyer">Auftraggeber</option><option value="supplier">Fachbetrieb</option><option value="custom">Abweichender Empfänger</option></select></label><div class="buttons190"><button type="button" class="alt" data-m190="company">Unternehmen</button><button type="button" class="alt" data-party>Empfängerstammdaten</button><button type="button" class="alt" data-refresh>Stammdaten neu übernehmen</button></div><p>Änderungen in der Rechnung gelten nur für diesen Entwurf.</p><output></output>'
 el.querySelector('[data-head]').before(box)
 const select=box.querySelector('select')
 select.value=d.recipient190||'custom'
 field('number190').readOnly=true
 field('order').readOnly=true
 const account=document.createElement('select')
 account.setAttribute('aria-label','Rechnungskonto wählen')
 const bank=()=>{const c=r.master190.company;account.innerHTML='<option value="">Bankverbindung wählen</option>'+['','2'].filter(k=>c['iban'+k]).map(k=>'<option value="'+(k||'1')+'">Konto '+(k||'1')+' · '+esc(c['iban'+k].slice(-4))+'</option>').join('')}
 bank()
 account.onchange=()=>{if(account.value){const c=r.master190.company,k=account.value==='2'?'2':'';assign({iban:c['iban'+k],bic:c['bic'+k]})}}
 field('iban').closest('label').before(account)
 field('recipient190').closest('label').hidden=true
 function assign(values){
  for(const [k,v] of Object.entries(values)){const node=field(k);if(node)node.value=v??''}
  el.dispatchEvent(new Event('input'))
 }
 select.onchange=()=>{
  if(!confirm('Empfängerangaben im Entwurf ersetzen?')){select.value=field('recipient190').value;return}
  const p=recipient190(r.master190,select.value)
  assign({...p,reference:[field('order').value,p.number190].filter(Boolean).join(' / ')})
 }
 box.querySelector('[data-party]').onclick=()=>launch190(select.value==='supplier'?'supplier':'buyer',r.job)
 const refresh=box.querySelector('[data-refresh]')
 refresh.onclick=()=>{if(confirm('Absender und Empfänger neu laden? Positionen bleiben erhalten.'))return refresh.reload390()}
 refresh.reload390=async()=>{
  try{
   const m=await api190('context',r.job)
   if(!el.isConnected)return
   const before=f100Doc(el),prev=r.defaults
   r.master190=m;bank();r.defaults=defaults190({...r,payer:select.value},m)
   const head={...r.defaults}
   delete head.lines
   if(select.value==='custom')for(const k of ['customer','person','destination','email','reference'])delete head[k]
   for(const k of ['period','project','date','due','reference'])if(before[k]&&before[k]!==prev[k])delete head[k]
   for(const k of ['logo','intro','terms','footer'])if(head[k]===undefined)delete head[k]
   if(r.defaults.logo||el.logo100===prev.logo)el.logo100=r.defaults.logo||''
   const first=el.querySelector('.f100-line')
   if(before.lines.length===1&&first){
    for(const k of ['tax','price'])if(!before.lines[0][k])first.querySelector('[data-field='+k+']').value=r.defaults.lines[0][k]
   }
   assign(head)
  }catch{box.querySelector('output').textContent='Stammdaten konnten nicht geladen werden.'}
 }
 const update=()=>{
  for(const node of el.querySelectorAll('.f100-line [data-field=tax]'))node.disabled=r.master190.company.regime==='small'&&node.value==='0'
  const doc=f100Doc(el),missing=issues190(doc,r)
  box.querySelector('output').textContent=(r.payer&&r.payer!==select.value?'Achtung · Abweichung vom vereinbarten Zahler. ':'')+(missing.length?'Bitte prüfen · '+missing.join(', '):'✓ Grundangaben vollständig')
 }
 el.addEventListener('input',update);update()
}
