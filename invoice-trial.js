function gwTrialBox83(job){
 const r=gw91Current(job)
 if(r?.failed)return '<p role="alert">Teststand nicht verfügbar. Bitte Akte neu laden.</p>'
 if(r)return '<section style="padding:12px;margin:12px 0;border:1px solid #aac9ec;border-radius:12px;overflow-wrap:anywhere" data-trial83="'+esc(job)+'"><strong>Testrechnung · Simulation</strong><p>Nur im Testleitfaden. Kein echter Versand, keine Buchung und keine Änderung am Auftrag.</p><div data-trial-result aria-live="polite">'+gwTrialContent83(r)+'</div>'+gw91Commission(r)+'</section>'
 return '<section style="border:1px solid #aac9ec;background:#f4f9ff;border-radius:12px;padding:14px;margin:12px 0" data-trial83="'+esc(job)+'"><strong>Rechnung & Zahlung · Testlauf</strong><p>Mit fiktivem Empfänger und 19 % Teststeuer. Keine echte Forderung, keine E-Mail und keine Änderung am Auftragsstatus.</p><button type="button" data-trial-action="read">Testrechnung erstellen / öffnen</button><div data-trial-result aria-live="polite"></div></section>'
}
function gwTrialContent83(r){
 const btn=(action,title,alt=false)=>'<button type="button" class="'+(alt?'alt':'')+'" data-trial-action="'+action+'">'+esc(title)+'</button>'
 if(r.state==='empty')return '<label>Bruttobetrag in € · '+(r.plan?'aus Vergütungsplanung':'Beispielwert')+'<input data-amount inputmode="decimal" value="'+esc(((r.plan||71400)/100).toFixed(2).replace('.',','))+'"></label><label>Testfälligkeit<input data-due type="date" min="'+esc(r.today)+'" value="'+esc(r.due)+'"></label>'+btn('create','Testrechnung generieren')
 const next={draft:['Erstellt','approve','Rechnung freigeben (Test)'],approved:['Intern freigegeben','send','Versand simulieren'],sent:['Versand simuliert','pay','Zahlung simulieren'],paid:['Testzahlung verbucht']}[r.state]
 if(!next||!r.id||!r.pdf)throw Error('unknownSave')
 const net=Math.floor((r.gross*100+59)/119)
 return '<p><strong>'+esc(r.number)+' · '+esc(next[0])+'</strong></p><p>Netto '+esc(cockpitMoney(String(net)))+' · USt. '+esc(cockpitMoney(String(r.gross-net)))+' · Brutto '+esc(cockpitMoney(String(r.gross)))+'</p><p>Fällig am '+esc(gwCaseDate(r.due))+'</p><div class="row">'+btn('pdf','PDF prüfen',true)+btn('download','PDF herunterladen',true)+'</div><div data-trial-pdf></div>'+(r.state==='draft'?'<label><input type="checkbox" data-seen> Ich habe den Testbeleg geprüft.</label>':'')+'<div class="row">'+(next[1]?btn(next[1],next[2]):'')+btn('reset','Testlauf zurücksetzen',true)+'</div>'
}
const gwTrialStates83=new WeakMap()
gwFix('reviewTrial','Die Prüfung des Testbelegs fehlt.','Öffne „PDF prüfen“ oder lade das PDF herunter. Prüfe Betrag und Fälligkeit, setze den Haken und gib den Testbeleg frei.')
gwFix('trialChanged','Der Testlauf wurde zwischenzeitlich geändert.','Öffne den Testlauf erneut und prüfe den aktuellen Status.')
document.addEventListener('click',async event=>{
 const button=event.target.closest?.('[data-trial-action]')
 if(!button)return
 const box=button.closest('[data-trial83]'),job=box?.dataset.trial83
 if(!box||busy||box.dataset.running||!gwWorkspace()||!profile?.owner||!ownerUuid(job)||job!==opsCase)return
 const panel=box.querySelector('[data-trial-result]'),op=button.dataset.trialAction,previous=gwTrialStates83.get(box)||gw91Current(job)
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
  if(gw91Current(job)){
   const inCase=erpCaseTab==='process'
   await run(async()=>{
    if(opsCase!==job||token!==access)throw Error('trialChanged')
    gwProcessSelectedPhase=9;gwProcessSelectedJob=job
    orderDocFocus=inCase?'gw-work-step-invoice':'gw-invoice-generate'
    return ({create:'Testrechnung erstellt',approve:'Testrechnung freigegeben',send:'Versand simuliert',pay:'Testzahlung gespeichert',reset:'Neuer Testlauf bereit'})[op]
   })
   if(op==='create'&&opsCase===job&&gw91Current(job)?.id===r.id)document.querySelector((inCase?'#gw-work-step-invoice':'#gw-invoice-generate')+' [data-trial-action="pdf"]')?.click()
   return
  }
  panel.innerHTML=gwTrialContent83(r)
  gwTrialStates83.set(box,r)
  box.querySelector('[data-trial-action="read"]').textContent='Teststand aktualisieren'
  if(op!=='read')gwToast('success',({create:'Testrechnung erstellt',approve:'Testrechnung freigegeben',send:'Versand simuliert',pay:'Testzahlung gespeichert',reset:'Neuer Testlauf bereit'})[op])
  if(op==='create')setTimeout(()=>panel.querySelector('[data-trial-action="pdf"]')?.click(),0)
 }catch(e){gwShowIssue(e.message==='Version changed'?Error('trialChanged'):e)}
 finally{delete box.dataset.running;button.disabled=false}
})

// R91 projects the authenticated actor's simulation onto the open case only.
function gw91Current(job){
 return typeof gwProcessCurrent!=='undefined'&&gwProcessCurrent?.job_id===job?gwProcessCurrent.trial91:null
}
function gw91Status(r){
 return ({empty:'Noch kein Beleg',draft:'Entwurf',approved:'Freigegeben',sent:'Versand simuliert',paid:'Testzahlung verbucht'})[r.state]
}
async function gw91Load(d){
 if(!d.pilot||d.invoice||d.closed||!profile?.owner)return
 try{
  const r=await ownerActionRpc('gw_invoice_progress91',{p_job:d.job_id,p_action:'read',p_id:null,p_confirm:false})
  if(!r?.test_only||r.external_action!==false||!gw91Status(r))throw Error('unknownSave')
  gw91Project(d,r)
 }catch(e){
  Object.defineProperty(d,'trial91',{value:{failed:true}})
  for(const x of d.steps.filter(x=>x.phase_no===9))x.guide='Teststand konnte nicht geladen werden. Sitzung und Verbindung prüfen, dann Akte neu laden.'
 }
}
function gw91Project(d,r){
 const rank=['empty','draft','approved','sent','paid'].indexOf(r.state)
 const steps={
  invoice:[rank>=1,'Testrechnung erstellen','Betrag und Fälligkeit prüfen und Testbeleg generieren.'],
  approval:[rank>=2,'Testrechnung freigeben','Oben PDF prüfen, Prüfung bestätigen und Testrechnung freigeben.'],
  sent:[rank>=3,'Versand simulieren','Am Testbeleg oben den Versand simulieren.'],
  paid:[rank>=4,'Zahlung simulieren','Am Testbeleg oben die Zahlung simulieren.'],
  commission:[r.checked91,'Provision bestätigen (Test)','Testbetrag mit der geplanten Provision vergleichen und am Beleg bestätigen.'],
  internal_stage:[r.staged91,'Bearbeitung im Test beenden','Aufgaben, Supportfälle und Abschlussdokumentation prüfen.'],
  closed:[r.completed91,'Testabschluss bestätigen','Der echte Auftragsstatus bleibt unverändert.']
 }
 Object.defineProperty(d,'trial91',{value:r})
 d.steps=d.steps.map(x=>{
  if(x.phase_no<9)return x
  const y={...x,phase_title:x.phase_title+' · Test'}
  const a=steps[x.key]
  if(!a)return y
  return {...y,done:!!a[0],title:a[1],guide:a[2],pilot_block:false,mode:'auto',eligible:false,current:false,stale:false,waiting:false,recorded_at:null}
 })
 d.next=d.steps.find(x=>!x.done)||null
 if(d.next?.phase_no>=9&&steps[d.next.key]){
  d.next.current=true
  d.next.eligible=({commission:r.canCheck91,internal_stage:r.ready91,closed:r.staged91})[d.next.key]??true
 }
 d.step_done=d.steps.filter(x=>x.done).length
 d.phase_done=gwProcessPhases(d).filter(p=>p.complete).length
}
function gw91Commission(r){
 if(r.state!=='paid')return ''
 if(r.checked91)return '<button type="button" data-gw-phase="10">Zum Testabschluss →</button>'
 const amounts='<p>Testzahlung '+esc(cockpitMoney(String(r.gross)))+' · geplante Provision '+esc(cockpitMoney(String(r.plan)))+'</p>'
 if(!r.canCheck91)return amounts+'<p role="alert">'+(!r.plan?'Zuerst die Vergütung planen.':r.gross!==r.plan?'Beträge weichen ab. Planung prüfen und bei falschem Testbetrag den Testlauf mit dem Planbetrag neu starten.':'Erst die offenen Schritte der Phasen 1–8 und die Auftragsannahme prüfen.')+'</p>'
 return amounts+'<button type="button" data-progress91="commission">Provision bestätigen und zu Phase 10 →</button>'
}
function gw91Form(d,x){
 const r=d.trial91
 if(r.failed)return '<p role="alert">Teststand nicht verfügbar. Bitte Akte neu laden.</p>'
 if(x.key==='invoice')return gwTrialBox83(d.job_id)
 if(x.done)return x.key==='closed'?'<strong>Testlauf abgeschlossen. Der echte Auftrag bleibt unverändert.</strong>':''
 if(x.phase_no===9)return ''
 if(!r.checked91)return '<button type="button" data-gw-phase="9">Testrechnung prüfen →</button>'
 if(x.key==='internal_stage'){
  if(r.support91)return '<button type="button" data-erp-case-tab="support">Offene Supportfälle prüfen</button>'
  return r.ready91?'<button type="button" data-progress91="stage">Bearbeitung im Test beenden</button>':''
 }
 return r.staged91?'<button type="button" data-progress91="finish">Testabschluss bestätigen</button>':''
}
document.addEventListener('click',event=>{
 const b=event.target.closest?.('[data-progress91]')
 if(!b||busy||!gwWorkspace()||!profile?.owner)return
 const action=b.dataset.progress91,job=opsCase,r=gw91Current(job)
 if(!r?.id||!ownerUuid(job))return
 run(async()=>{
  if(job!==opsCase||gw91Current(job)!==r||!gwWorkspace())throw Error('trialChanged')
  const result=await ownerActionRpc('gw_invoice_progress91',{p_job:job,p_action:action,p_id:r.id,p_confirm:true})
  if(result?.saved91!==action||!result.test_only||result.external_action!==false||opsCase!==job)throw Error('trialChanged')
  gwProcessSelectedJob=job;gwProcessSelectedPhase=10;erpCaseTab='process';orderDocFocus='gw-process-phase-detail'
  return {commission:'Testprovision bestätigt · Phase 10 geöffnet',stage:'Testbearbeitung beendet',finish:'Testlauf abgeschlossen'}[action]
 })
})
