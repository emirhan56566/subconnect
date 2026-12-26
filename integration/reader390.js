// Text + one raster preview, never embed or persist the user's original PDF.
async function readFile390(file,progress){
 const base=new URL('/reader390/',location.href).href
 if(!file?.size||file.size>12*1024*1024)throw Error('Datei fehlt oder größer als 12 MB.')
 const data=new Uint8Array(await file.arrayBuffer())
 let worker,pdf,task,preview='',parts=[],quality=[],truncated=false
 const canvas=(w,h)=>{const c=document.createElement('canvas');c.width=Math.ceil(w);c.height=Math.ceil(h);return c}
 async function capture(c,text){
  if(!preview){
   for(const max of [1450,1000,700]){
    const s=Math.min(1,max/Math.max(c.width,c.height)),thumb=canvas(c.width*s,c.height*s)
    const b=thumb.getContext('2d');b.fillStyle='white';b.fillRect(0,0,thumb.width,thumb.height);b.drawImage(c,0,0,thumb.width,thumb.height)
    const img=thumb.toDataURL('image/jpeg',.77).split(',')[1]
    if(img&&img.length<920000){preview=img;break}
   }
  }
  if(text.trim().length<28){
   progress('Deutschsprachige Texterkennung läuft …')
   if(!worker){
    const engine=(await import(base+'tesseract.esm.min.js')).default
    worker=await engine.createWorker('deu',1,{workerPath:base+'worker.min.js',corePath:base,langPath:base.slice(0,-1),
      workerBlobURL:false,cacheMethod:'none',gzip:false})
   }
   const result=await worker.recognize(c)
   quality.push(Math.round(result.data.confidence))
   if(result.data.text.trim().length>text.trim().length)text=result.data.text
  }
  parts.push(text.trim())
  c.width=1;c.height=1
 }
 try{
  if(data[0]===37&&String.fromCharCode(...data.slice(0,5))==='%PDF-'){
   const probe=new TextDecoder('latin1').decode(data)
   if(/\/(JavaScript|JS|Launch|EmbeddedFile|RichMedia|OpenAction|XFA)\b/i.test(probe))throw Error('PDF mit aktiven Inhalten oder Anhängen gesperrt. Bitte eine flache Kopie wählen.')
   const lib=await import(base+'pdf.min.mjs')
   lib.GlobalWorkerOptions.workerSrc=base+'pdf.worker.min.mjs'
   task=lib.getDocument({data,isEvalSupported:false,useWasm:false,disableFontFace:true,useSystemFonts:true,stopAtErrors:true,maxImageSize:24000000})
   pdf=await task.promise
   if(pdf.numPages>12)throw Error('Höchstens zwölf Seiten je Testdatei. Bitte aufteilen.')
   if(await pdf.getJSActions()||await pdf.getAttachments())throw Error('Dieses PDF enthält aktive Inhalte oder Anlagen.')
   for(let i=1;i<=pdf.numPages;i++){
    progress('PDF · Seite '+i+' von '+pdf.numPages)
    const page=await pdf.getPage(i),v=page.getViewport({scale:1}),viewport=page.getViewport({scale:1900/Math.max(v.width,v.height)})
    const text=(await page.getTextContent()).items.map(t=>(t.str||'')+(t.hasEOL?'\n':' ')).join('')
    const c=canvas(viewport.width,viewport.height)
    await page.render({canvasContext:c.getContext('2d'),viewport}).promise
    await capture(c,text);page.cleanup()
   }
  }else if((data[0]===255&&data[1]===216&&data[2]===255)||(data[0]===137&&data[1]===80&&data[2]===78&&data[3]===71)){
   const img=await createImageBitmap(file)
   if(img.width*img.height>28000000){img.close();throw Error('Bild größer als 28 Megapixel. Bitte verkleinern.')}
   const s=Math.min(1,2400/Math.max(img.width,img.height)),c=canvas(img.width*s,img.height*s)
   const b=c.getContext('2d');b.fillStyle='white';b.fillRect(0,0,c.width,c.height);b.drawImage(img,0,0,c.width,c.height);img.close()
   await capture(c,'')
  }else throw Error('Nur PDF, JPEG oder PNG zulässig.')
  const content=parts.join('\n\n').replace(/\u0000/g,'')
  truncated=content.length>48000
  return {body:content.slice(0,48000),image:preview,size:file.size,pages:parts.length,quality,truncated}
 }finally{if(worker)await worker.terminate();if(task)await task.destroy()}
}
function category390(text){
 for(const [category,rx] of Object.entries({Rechnung:/rechnung|umsatzsteuer|zahlungsziel/i,Angebot:/angebot|kostenvoranschlag/i,Nachweis:/nachweis|bescheinigung|zertifikat|abnahme/i,Vertrag:/vertrag|vereinbarung/i}))if(rx.test(text))return category
 return 'Sonstiges'
}
function changes390(before,after){
 const left=before.split('\n'),right=after.split('\n')
 const lines=[],t=Math.max(left.length,right.length)
 for(let n=0;n<t;n++)if(left[n]!==right[n]){
  if(left[n]!==undefined)lines.push('− '+left[n])
  if(right[n]!==undefined)lines.push('+ '+right[n])
 }
 return lines.join('\n')||'Keine Textänderung.'
}
