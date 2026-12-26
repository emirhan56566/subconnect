// R400 · create a download in memory. Never send the rendered file to an API.
gwFix('R400 locked','Die Rechnung ist festgeschrieben.','Original als PDF öffnen. Änderungen über Gutschrift oder Storno mit Ersatzrechnung vornehmen.')
gwFix('R400 legacy','Geschützter Altbeleg.','Unter „Rechnung & Zahlung“ das vorhandene Original öffnen. Neue Belege über „Rechnung erstellen“ anlegen.')
gwFix('R400 session','Sitzung abgelaufen.','Erneut als Inhaber anmelden und die Sitzung bestätigen.')
gwFix('R400 rule','Die Grundregel wurde geändert.','Aktualisieren, die neue Verteilung prüfen und erneut bestätigen.')
gwFix('R400 source','Ausgabe konnte nicht verifiziert werden.','Keine abweichende Fassung ausgeben. Die verknüpfte Quellversion und Vorlage prüfen.')
gwFix('R400 choice','Die Auswahl fehlt.','Mindestens eine Dokumentart auswählen.')
const issued400=t=>['approved','sent','cancelled'].includes(t?.state)
function download400(blob,filename){
 const a=document.createElement('a')
 a.href=URL.createObjectURL(blob);a.download=filename;a.hidden=true
 document.body.append(a)
 try{a.click()}finally{a.remove();setTimeout(()=>URL.revokeObjectURL(a.href),45000)}
}
function invoiceAction400(t){
 return issued400(t)?f100Btn('issued400','Original-PDF',t.job+'|'+t.id,true):''
}
async function invoicePdf400(j,id){
 const s=token,who=profile
 if(!gwWorkspace()||!who?.owner)throw Error('R400 session')
 await ownerSessionCheck()
 const r=await f100RPC(j,'read',Number(id)),t=r.bill
 if(!issued400(t)||t.job!==j||String(t.id)!==String(id)||!t.num||t.layout400!==1||t.legacy&&!r.original||
    !t.legacy&&(!t.doc?.lines?.length||f100Calc(t.doc).gross!==t.gross))throw Error('R400 source')
 const blob=await f100PDF(t.doc,t.num,null,r.original)
 if(!gwWorkspace()||s!==token||who!==profile)throw Error('R400 session')
 download400(blob,t.num+'.pdf')
}
async function output400(job,kinds,doc=null,stamp=null){
 const s=token,who=profile
 if(!gwWorkspace()||!who?.owner)throw Error('R400 session')
 if(!doc&&!kinds?.length)throw Error('R400 choice')
 await ownerSessionCheck()
 const r=await ownerActionRpc('gw_output400',{p_job:job,p_kinds:kinds,p_doc:doc,p_revision:stamp})
 if(!gwWorkspace()||s!==token||who!==profile)throw Error('R400 session')
 if(!r?.test_only||!Array.isArray(r.rows)||r.rows.length!==(doc?1:kinds.length)||
  r.rows.some(v=>v.job_id!==job||!v.body||!v.title))throw Error('R400 source')
 const name=(r.rows[0].numbers?.order_number||'Gewerkora')+'-'+(r.rows.length>1?'Paket':r.rows[0].title.replace(/[^\p{L}\p{N}_ -]/gu,'').slice(0,75))
 try{
  download400(new Blob([gwDraftPdf(r.rows)],{type:'application/pdf'}),name+'.pdf')
  return 'PDF erstellt. Keine neue Ablage in Gewerkora.'
 }catch(err){
  if(err.message!=='draftPdfChars')throw err
  const html='<html lang="de"><meta charset="utf-8"><meta http-equiv="Content-Security-Policy" content="default-src \'none\'; style-src \'unsafe-inline\'"><style>section{break-after:page}pre,.gw-letter{white-space:pre-wrap;overflow-wrap:anywhere}</style><body>'+r.rows.map(orderDocSheet).join('')+'</body></html>'
  download400(new Blob([html],{type:'text/html;charset=utf-8'}),name+'.html')
  return 'Sonderzeichen erkannt. Druckansicht heruntergeladen. Im Browser über „Drucken“ als PDF ausgeben.'
 }
}
document.addEventListener('click',async e=>{
 const b=e.target.closest('[data-output400]')
 if(!b||b.disabled)return
 const f=b.form,msg=f.querySelector('[data-output-result]')
 b.disabled=true;msg.textContent='Ausgabe wird vorbereitet …'
 try{
  const kinds=Object.keys(orderDocKinds).filter(k=>f.elements.namedItem('kind_'+k)?.checked)
  msg.textContent=await output400(f.dataset.id,kinds)
 }catch(err){msg.textContent=gwFixes.get(err.message)?.join(' ')||'Ausgabe fehlgeschlagen. Aktive Testakte und gespeicherte Auftragsdaten prüfen.'}
 finally{b.disabled=false}
})
