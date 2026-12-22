function gwTrialBox83(job){
 return '<section style="border:1px solid #aac9ec;background:#f4f9ff;border-radius:12px;padding:14px;margin:12px 0" data-trial83="'+esc(job)+'"><strong>Rechnung & Zahlung · Testlauf</strong><p>Mit fiktivem Empfänger und 19 % Teststeuer. Keine echte Forderung, keine E-Mail und keine Änderung am Auftragsstatus.</p><button type="button" data-trial-action="read">Testrechnung erstellen / öffnen</button><div data-trial-result aria-live="polite"></div></section>'
}
function gwTrialContent83(r){
 const btn=(action,title,alt=false)=>'<button type="button" class="'+(alt?'alt':'')+'" data-trial-action="'+action+'">'+esc(title)+'</button>'
 if(r.state==='empty')return '<label>Bruttobetrag in € · '+(r.plan?'aus Vergütungsplanung':'Beispielwert')+'<input data-amount inputmode="decimal" value="'+esc(((r.plan||71400)/100).toFixed(2).replace('.',','))+'"></label><label>Testfälligkeit<input data-due type="date" min="'+esc(r.today)+'" value="'+esc(r.due)+'"></label>'+btn('create','Testrechnung generieren')
 const next={draft:['Erstellt','approve','Rechnung freigeben (Test)'],approved:['Intern freigegeben','send','Versand simulieren'],sent:['Versand simuliert','pay','Zahlung simulieren'],paid:['Testzahlung verbucht · abgeschlossen']}[r.state]
 if(!next||!r.id||!r.pdf)throw Error('unknownSave')
 const net=Math.floor((r.gross*100+59)/119)
 return '<p><strong>'+esc(r.number)+' · '+esc(next[0])+'</strong></p><p>Netto '+esc(cockpitMoney(net))+' · USt. '+esc(cockpitMoney(r.gross-net))+' · Brutto '+esc(cockpitMoney(r.gross))+'</p><p>Fällig am '+esc(gwCaseDate(r.due))+'</p><div class="row">'+btn('pdf','PDF prüfen',true)+btn('download','PDF herunterladen',true)+'</div><div data-trial-pdf></div>'+(r.state==='draft'?'<label><input type="checkbox" data-seen> Ich habe den Testbeleg geprüft.</label>':'')+'<div class="row">'+(next[1]?btn(next[1],next[2]):'')+btn('reset','Testlauf zurücksetzen',true)+'</div>'
}
const gwTrialStates83=new WeakMap()
gwFix('reviewTrial','Die Prüfung des Testbelegs fehlt.','Öffne „PDF prüfen“ oder lade das PDF herunter. Prüfe Betrag und Fälligkeit, setze den Haken und gib den Testbeleg frei.')
gwFix('trialChanged','Der Testlauf wurde zwischenzeitlich geändert.','Öffne den Testlauf erneut und prüfe den aktuellen Status.')
document.addEventListener('click',async event=>{
 const button=event.target.closest?.('[data-trial-action]')
 if(!button)return
 const box=button.closest('[data-trial83]'),job=box?.dataset.trial83
 if(!box||busy||box.dataset.running||!gwWorkspace()||!profile?.owner||!ownerUuid(job)||job!==opsCase)return
 const panel=box.querySelector('[data-trial-result]'),op=button.dataset.trialAction,previous=gwTrialStates83.get(box)
 if(op==='reset'&&!confirm('Bisherigen Testlauf beenden und einen neuen vorbereiten? Der echte Auftrag bleibt unverändert.'))return
 try{
  if(op==='pdf'||op==='download'){
   const raw=atob(previous.pdf)
   if(!raw.startsWith('%PDF-'))throw Error('unknownSave')
   const url=URL.createObjectURL(new Blob([Uint8Array.from(raw,x=>x.charCodeAt(0))],{type:'application/pdf'}))
   if(op==='pdf'){
    const frame=document.createElement('iframe')
    frame.title='Musterrechnung zur Prüfung';frame.src=url;frame.style.cssText='width:100%;height:55vh;border:0;margin:10px 0'
    panel.querySelector('[data-trial-pdf]').replaceChildren(frame)
   }else{
    const link=document.createElement('a');link.download=previous.number+'.pdf';link.href=url;link.click()
   }
   setTimeout(()=>URL.revokeObjectURL(url),120000);previous.opened=true;return
  }
  if(op==='approve'&&(!previous?.opened||!box.querySelector('[data-seen]')?.checked))throw Error('reviewTrial')
  let gross=null,due=null
  if(op==='create'){
   const value=box.querySelector('[data-amount]').value.trim().replace(',','.')
   if(!/^\d{1,7}(\.\d{1,2})?$/.test(value)||!(gross=Math.round(Number(value)*100)))throw Error('Betrag oder Limit prüfen')
   due=box.querySelector('[data-due]').value
   if(!due)throw Error('Invalid test due date')
  }
  box.dataset.running='1';button.disabled=true
  await ownerSessionCheck()
  if(!box.isConnected||job!==opsCase||!gwWorkspace())return
  const access=token
  const r=await ownerActionRpc('gw_invoice_trial83',{p_job:job,p_action:op,p_id:previous?.id??null,p_gross:gross,p_due:due,p_confirm:op!=='read'})
  if(!box.isConnected||job!==opsCase||access!==token||!gwWorkspace())return
  if(!r?.test_only||r.external_action!==false)throw Error('unknownSave')
  panel.innerHTML=gwTrialContent83(r)
  gwTrialStates83.set(box,r)
  box.querySelector('[data-trial-action="read"]').textContent='Teststand aktualisieren'
  if(op!=='read')gwToast('success',({create:'Testrechnung erstellt',approve:'Testrechnung freigegeben',send:'Versand simuliert',pay:'Testzahlung gespeichert',reset:'Neuer Testlauf bereit'})[op])
  if(op==='create')setTimeout(()=>panel.querySelector('[data-trial-action="pdf"]')?.click(),0)
 }catch(e){gwShowIssue(e.message==='Version changed'?Error('trialChanged'):e)}
 finally{delete box.dataset.running;button.disabled=false}
})
