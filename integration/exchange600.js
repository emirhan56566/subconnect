// R581–600 · supported GAEB subset, local preview and private archive export.
function check600(ok,message){if(!ok)throw Object.assign(Error(message),{show600:true})}
function auto600(jobs,text){
 const tokens=new Set(text.toUpperCase().split(/[^\p{L}\d/-]+/u))
 const found=jobs.filter(j=>[j.numbers?.order_number,j.numbers?.inquiry_number].some(s=>s&&tokens.has(s.toUpperCase())))
 return found.length===1?found[0].id:''
}
function category600(s){
 return /nachtrag/i.test(s)?'Nachtrag':/leistungsverzeichnis/i.test(s)?'Leistungsverzeichnis':/vergabeprotokoll/i.test(s)?'Vergabeprotokoll':category390(s)
}
function validate600(lines){
 const seen=new Set(),ids=new Set()
 check600(lines.length&&lines.length<=100,'1 bis 100 Positionen erforderlich.')
 for(const [i,l] of lines.entries()){
  const why=logic480.validate([l])
  check600(!why.length,'Zeile '+(i+1)+' · '+why.join(', '))
  check600(/^[\w-]{1,14}(\.[\w-]{1,14}){0,7}$/.test(l.oz)&&!seen.has(l.oz),'Eindeutige Ordnungszahl prüfen · '+l.oz)
  check600(!l.id||/^[\w.:-]{1,80}$/.test(l.id)&&!ids.has(l.id),'Positions-ID fehlt oder doppelt.')
  check600((l.long||'').length<=8000,'Langtext zu lang.')
  seen.add(l.oz);ids.add(l.id)
 }
 return lines
}
function parse600(text,base=[]){
 const root=xml220(text),phase=val220(root,'DP')
 check600(root.localName==='GAEB'&&/^8[1-4]$/.test(phase)&&all220(root,'BoQ').length===1,'Ein LV in X81 bis X84 erforderlich.')
 const lines=all220(root,'Item').map((item,i)=>{
  const parts=[item.getAttribute('RNoPart')||String(i+1)]
  for(let n=item.parentElement;n;n=n.parentElement)if(n.localName==='BoQCtgy')parts.unshift(n.getAttribute('RNoPart')||'')
  const oz=parts.join('.'),id=item.getAttribute('ID')||'',prev=base.find(l=>l.oz===oz)
  const long=val220(item,'DetailTxt'),name=val220(item,'TextOutlTxt')||val220(item,'OutlineText')||prev?.name||long.slice(0,150)||val220(item,'Description')
  const qty=(val220(item,'Qty')||String(prev?.qty||'')).replace(',','.'),unit=logic480.unit(val220(item,'QU')||prev?.unit||''),price=val220(item,'UP').replace(',','.')
  if(phase==='84'){
   check600(Number(price)>0,'Einheitspreis fehlt · '+oz)
   if(base.length)check600(prev&&(!id||!prev.id||prev.id===id)&&Number(prev.qty)===Number(qty)&&prev.unit===unit&&name===prev.name,'X84 weicht vom LV ab · '+oz)
  }
  return {oz,id,name,qty,unit,price,long:long||prev?.long||''}
 })
 validate600(lines)
 if(phase==='84'&&base.length){
  check600(lines.length===base.length,'Unvollständiges Angebot.')
  return base.map(l=>({...l,price:lines.find(x=>x.oz===l.oz).price}))
 }
 return lines
}
function xml600(lines,title,phase){
 validate600(lines)
 const priced=phase==='84'||phase==='82'
 check600(/^8[1-4]$/.test(phase)&&(!priced||lines.every(l=>Number(l.price)>0)),'Alle Einheitspreise ergänzen.')
 const x=s=>String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;')
 function tree(list,depth){
  const groups=new Map(),items=[]
  for(const l of list){
   const parts=l.oz.split('.'),key=parts[depth]
   if(parts.length>depth+1){
    if(!groups.has(key))groups.set(key,[])
    groups.get(key).push(l)
   }else{
    const tag=(k,s)=>'<'+k+'><span>'+x(s)+'</span></'+k+'>'
    items.push('<Item ID="'+x(l.id||'I_'+l.oz)+'" RNoPart="'+x(key)+'"><Qty>'+x(l.qty)+'</Qty><QU>'+x(l.unit)+'</QU>'+
     (priced?'<UP>'+x(String(l.price).replace(',','.'))+'</UP>':'')+'<Description>'+
     (l.long?'<CompleteText><DetailTxt>'+tag('Text',l.long)+'</DetailTxt></CompleteText>':'')+
     '<OutlineText><OutlTxt>'+tag('TextOutlTxt',l.name)+'</OutlTxt></OutlineText></Description></Item>')
   }
  }
  return '<BoQBody>'+Array.from(groups,([key,rows])=>'<BoQCtgy RNoPart="'+x(key)+'">'+tree(rows,depth+1)+'</BoQCtgy>').join('')+
   (items.length?'<Itemlist>'+items.join('')+'</Itemlist>':'')+'</BoQBody>'
 }
 return '<?xml version="1.0" encoding="UTF-8"?><GAEB xmlns="http://www.gaeb.de/GAEB_DA_XML/DA'+phase+'/3.3"><GAEBInfo><Version>3.3</Version></GAEBInfo><PrjInfo><NamePrj>'+x(title)+'</NamePrj></PrjInfo><Award><DP>'+phase+'</DP><BoQ ID="LV1">'+tree(lines,0)+'</BoQ></Award></GAEB>'
}
function region600(t,line,lots){
 const key=s=>String(s||'').trim().replace(/\s+/g,' ').toLowerCase()
 const name=s=>key(s).replace(/^\d+(?:\.\d+)*\s+/,'')
 const prices=new Map()
 for(const other of lots){
  if(other.id===t.id||other.cancelled||!key(t.region)||!key(t.trade)||key(other.region)!==key(t.region)||key(other.trade)!==key(t.trade)||Date.parse(other.created)>=Date.parse(t.created))continue
  const idx=other.lines.findIndex(x=>name(line.name)===name(x.name)&&logic480.unit(line.unit)===logic480.unit(x.unit))
  if(idx<0)continue
  for(const b of other.bids)if(b.cleared&&logic480.valid(b,other,String(b.answered||'').slice(0,10))&&b.answered&&Date.parse(b.answered)<Date.parse(t.created)&&!prices.has(b.partner))prices.set(b.partner,b.prices[idx])
 }
 return {n:prices.size,median:prices.size>=3?logic480.median([...prices.values()]):null}
}
function total600(qty,cents){
 const [whole,f='']=String(qty).split('.')
 return Number((BigInt(whole+f.padEnd(3,'0'))*BigInt(cents)+500n)/1000n)
}
const event600={matrix:'Bewertung',negotiate:'Verhandlungsziel',offer:'Verhandlungsergebnis',shortlist:'Vorauswahl',recommend:'Empfehlung',withdraw:'Zurückgezogen',addendum:'Nachtrag',award:'Testvergabe',question:'Rückfrage',reminder:'Erinnerung'}
const money600=n=>n==null?'–':(n/100).toLocaleString('de-DE',{style:'currency',currency:'EUR'})
function protocol600(t){
 const list=[...t.trail,...t.notes,...t.rounds].sort((a,b)=>Date.parse(a.at)-Date.parse(b.at))
 return ['GEWERKORA · INTERN · KEIN ZUSCHLAG',t.title+' · '+t.trade+' · '+t.region,'Los '+t.id+' · Akte '+t.job,'Erstellt '+t.created+' · Frist '+t.deadline+(t.cancelled?' · abgebrochen':''),
  ...t.bids.map(b=>b.name+' · '+b.state+' · '+money600(b.total)+' · gültig bis '+(b.valid||'–')),
  ...t.lines.map((l,i)=>(i+1)+'. '+l.name+' · '+l.qty+' '+l.unit+'\n'+t.bids.map(b=>b.name+' · EP '+money600(b.prices?.[i])).join(' / ')),
  ...list.map(e=>[e.at+' · '+(event600[e.action]||e.action)+' · '+(t.bids.find(b=>b.partner===e.data.partner)?.name||''),
   e.data.note,e.data.target||e.data.amount?money600(e.data.target||e.data.amount):'',
   e.data.ranking?'Preis / Qualität / Termin / Service in % · '+e.data.weights.join(' / '):'',
   ...e.data.ranking?.map((b,i)=>(i+1)+'. '+b.name+' · '+money600(b.value)+' · '+b.marks.join(' / ')+' · '+b.points+' Punkte')||[]].filter(Boolean).join('\n'))].join('\n\n')
}
function has600(r){return r.meta.original||r.meta.image||['pdf','file','vault','inbox','artifact','trial'].includes(r.src)}
function mime600(bytes){
 const s=String.fromCharCode(...bytes.slice(0,5))
 return s==='%PDF-'?'application/pdf':bytes[0]===255&&bytes[1]===216?'image/jpeg':s.slice(1,4)==='PNG'?'image/png':'application/octet-stream'
}
async function pages600(bytes,consume,first=false){
 if(mime600(bytes)==='application/pdf'){
  const lib=await import('/reader390/pdf.min.mjs')
  lib.GlobalWorkerOptions.workerSrc='/reader390/pdf.worker.min.mjs'
  const task=lib.getDocument({data:bytes.slice(),isEvalSupported:false,useWasm:false,disableFontFace:true,useSystemFonts:true,maxImageSize:24000000})
  try{
   const pdf=await task.promise
   for(let i=1;i<=(first?1:pdf.numPages);i++){
    const page=await pdf.getPage(i),size=page.getViewport({scale:1}),viewport=page.getViewport({scale:1250/Math.max(size.width,size.height)})
    const c=document.createElement('canvas');c.width=Math.ceil(viewport.width);c.height=Math.ceil(viewport.height)
    await page.render({canvasContext:c.getContext('2d'),viewport}).promise
    consume(c.toDataURL('image/jpeg',.84));page.cleanup()
   }
  }finally{await task.destroy()}
 }else{
  check600(mime600(bytes)!=='application/octet-stream','Dieses Original ist nur im ZIP verfügbar.')
  const img=await createImageBitmap(new Blob([bytes])),s=Math.min(1,1400/Math.max(img.width,img.height)),c=document.createElement('canvas')
  c.width=img.width*s;c.height=img.height*s
  const ctx=c.getContext('2d');ctx.fillStyle='#fff';ctx.fillRect(0,0,c.width,c.height);ctx.drawImage(img,0,0,c.width,c.height);img.close()
  consume(c.toDataURL('image/jpeg',.86))
 }
}
async function print600(title,sections){
 await loadPdf600()
 const content=[{text:'GEWERKORA     /     INTERN     /     TESTBETRIEB',fontSize:10,color:'#087568'},{text:title,fontSize:21,bold:true,margin:[0,12,0,16]}]
 for(const [label,body,img] of sections){
  content.push({text:label,bold:true,fontSize:13,margin:[0,10,0,6],color:'#185159'})
  if(img)content.push({image:img,fit:[485,665]})
  if(body)content.push({text:body.replace(/(\S{66})/g,'$1\u200b')})
 }
 return new Promise((ok,no)=>{
  const timer=setTimeout(()=>no(Error('timeout')),90000)
  window.pdfMake.createPdf({content,pageMargins:46,defaultStyle:{fontSize:9,lineHeight:1.22},footer:(p,n)=>({text:'Testbetrieb · Keine rechtsverbindliche Vergabe     /     '+p+' von '+n,alignment:'center',fontSize:8})}).getBlob(b=>{clearTimeout(timer);ok(b)})
 })
}
async function packet600(packet,zip,load,safe,note){
 const {documents,lots,...data}=packet,files=Object.create(null),sections=[],seen=new Set()
 const lib=zip?await import('/reader390/zip600.mjs'):null
 let size=0,pages=0
 const json=v=>JSON.stringify(v,null,2)
 const add=(name,bytes)=>{
  size+=bytes.length
  check600(size<=96*1024*1024,'Akte über 96 MiB. Export abgebrochen.')
  files[name]=bytes
 }
 if(zip)add('Akte.json',lib.strToU8(json(packet)))
 else for(const [k,v] of Object.entries(data))sections.push([({job:'Auftragsdaten',process:'Prozessstand',contacts:'Kontakte',tasks:'Aufgaben',notes:'Notizen',offers:'Angebote',history:'Historie',lv:'LV-Historie',mail:'Post',bills:'Belege',candidates:'Fachbetriebe'})[k]||k,json(v)])
 for(const t of lots){
  if(zip)add('Vergabe/'+t.id+'.txt',lib.strToU8(protocol600(t)))
  else sections.push(['Vergabe · '+t.title,protocol600(t)+'\n'+json(t)])
 }
 for(const [i,r] of documents.entries()){
  safe();note('Aktenexport · '+(i+1)+' / '+documents.length)
  const stem=r.src+'-'+r.doc+'-',name=stem+r.rev,original=stem+(r.meta.original||r.rev)
  if(zip)add('Texte/'+name+'.txt',lib.strToU8(r.title+'\n'+r.body))
  else sections.push([r.category+' · '+r.title+' · Stand '+r.rev,(r.body||'')+'\n'+json({...r,body:undefined})])
  if(!has600(r)||seen.has(original))continue
  seen.add(original)
  const bytes=await load(r);safe()
  if(zip){
   const ext=r.src==='artifact'&&r.rev!=='pdf_preview'?'.xml':({'application/pdf':'.pdf','image/jpeg':'.jpg','image/png':'.png'})[mime600(bytes)]||'.bin'
   add('Originale/'+original+ext,bytes)
  }else if(r.src!=='artifact'||r.rev==='pdf_preview')await pages600(bytes,img=>{
   safe();check600(++pages<=120,'Mehr als 120 Bildseiten. Bitte ZIP wählen.')
   sections.push([r.title+' · Original '+original,null,img])
  })
 }
 safe()
 return zip?new Blob([lib.zipSync(files,{level:4})],{type:'application/zip'}):print600('Sammelakte · '+data.job.title,sections)
}
