// Executed in the browser for previews, on the trusted worker for sealed copies.
// Only the fixed formatting below reaches pdfmake. Never pass user PDF instructions.
export function layout430({doc:d,num,gross,event:e,id,created,replaces}) {
 const str=x=>String(x??'').replace(/[\x00-\x08\x0b\x0c\x0e-\x1f]/g,'').trim()
 const money=x=>new Intl.NumberFormat('de-DE',{style:'currency',currency:'EUR'}).format(x/100)
 const date=x=>/^\d{4}-\d{2}-\d{2}$/.test(x)?x.split('-').reverse().join('.'):str(x)
 const payload=e?.payload
 const heading=e?({cancel:'Stornobeleg',credit:'Teilgutschrift',remind:'Zahlungserinnerung'}[e.op]||'Beleg'):'Rechnung'
 const code=str(payload?.number||num||'Entwurf')
 const teal='#07594f',muted='#435866'
 const para=(v,style={})=>({text:str(v),margin:[0,0,0,4],...style})
 const content=[]
 if(d.logo&&/^data:image\/(?:png|jpeg);base64,[A-Za-z0-9+/=]+$/.test(d.logo))content.push({image:d.logo,fit:[125,48],margin:[0,0,0,12]})
 content.push(para('GEWERKORA    /    TESTBELEG    ·    KEINE ECHTE FORDERUNG',{color:teal,bold:true,fontSize:9}),
  para(heading+'   '+code,{fontSize:18,bold:true,color:teal}),
  para([date(payload?.date||d.date),e?'Bezug '+str(num):replaces?'Ersatz für '+str(replaces):''].filter(Boolean).join('     ·     '),{color:muted}),
  {columns:[['Rechnungssteller',d.issuer,d.address,d.contact,d.taxId],['Empfänger',d.customer,d.person,d.destination,d.email,d.number190?'Stammnummer '+str(d.number190):'']].map(([label,...values])=>({stack:[para(label,{bold:true,color:teal}),...values.filter(Boolean).map(v=>para(v))]})),columnGap:20,margin:[0,14,0,12]},
  para(d.project,{bold:true}),para('Auftrag '+str(d.order||'–')+'    ·    Vertrag '+str(d.contract||'–')),
  para('Leistungszeitraum '+str(d.period||'–')))
 if(e){
  content.push(para(payload.reason,{margin:[0,16,0,8]}),
   para(e.op==='remind'?'Offener Betrag   '+money(payload.outstanding):'Korrektur brutto   '+money(-payload.amount),{fontSize:15,bold:true,color:teal}))
 }else{
  let net=0,vat=0
  const rows=(d.lines||[]).map(l=>{
   const round=(Number(l.qty)*Number(l.price)+1e-8)*100
   const n=Math.round(round),tax=Math.round(n*Number(l.tax)/100)
   net+=n;vat+=tax
   return [str(l.title),str(l.qty)+' '+str(l.unit),money(Math.round(100*Number(l.price))),str(l.tax)+' %',money(n+tax)].map((t,i)=>para(t,{alignment:i>1?'right':'left'}))
  })
  if(id&&(!rows.length||net+vat!==gross))throw Error('totals')
  content.push(para(d.intro))
  if(d.base||d.fixed||d.rate)content.push(para('Basis '+str(d.base||0)+' € · Grundgebühr '+str(d.fixed||0)+' € · '+str(d.rate||0)+' %'))
  content.push({layout:'lightHorizontalLines',margin:[0,10,0,10],table:{headerRows:1,widths:['*',72,76,45,83],body:[
   ['Leistung','Menge','Einzelpreis netto','USt.','Brutto'].map((t,i)=>para(t,{bold:true,color:teal,alignment:i>1?'right':'left'})),...rows]}},
   para('Netto '+money(net)+'     USt. '+money(vat),{alignment:'right'}),
   para('Gesamtbetrag   '+money(net+vat),{fontSize:15,bold:true,color:teal,alignment:'right'}),
   para('Fällig am '+date(d.due)),para(d.terms),para(d.reference))
 }
 content.push(para(d.notice190),para('IBAN '+str(d.iban||'–')+'     BIC '+str(d.bic||'–')),para(d.footer))
 if(id)content.push({unbreakable:true,columns:[{qr:'https://gewerkora.com/erp.html#beleg='+id,fit:73,eccLevel:'M',width:90},
  {stack:[para('Interner Belegstatus',{bold:true,color:teal}),para('Nur nach Anmeldung in Gewerkora.\nDer Code verweist auf diesen Beleg.')] }],margin:[0,20,0,6]})
 return {info:{title:heading+' '+code,author:'Gewerkora · Testbetrieb',creationDate:new Date(created||0)},pageSize:'A4',pageMargins:[44,45,44,58],
  defaultStyle:{font:'Roboto',fontSize:10,lineHeight:1.16,color:'#1d3340'},
  footer:(n,total)=>({text:'TESTBETRIEB     /     '+code+'                                     '+n+' von '+total,color:muted,fontSize:9,margin:[44,20,44,0]}),content}
}
