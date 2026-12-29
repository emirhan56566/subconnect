// Project the same test ledger as the order file without changing the business job.
function prepare170(page){
 for(const x of page.items){
  const d=x.process
  if(d?.ledger170&&Array.isArray(d.steps)&&!d.steps.some(s=>s.key==='settle'))f100Project(d,d.ledger170)
 }
 return page
}
function pct170(d){
 const a=d.steps||[]
 if(!a.length)return 0
 if(!d.pilot){const m=steps560(d);if(m.complete)return m.pct;if(d.phase_count===10)return Math.min(99,Math.round(100*a.filter(x=>x.done).length/Math.max(35,a.length)))}
 if((d.closed||d.finished170)&&gwProcessPhases(d).every(p=>p.complete)&&a.every(s=>s.done))return 100
 return Math.min(99,Math.round(100*a.filter(s=>s.done).length/a.length))
}
function label170(x){
 if(x.disposition!=='active')return ''
 if(x.status==='cancelled')return 'Storniert'
 if(x.closed)return x.process?.finished170?'✓ Testauftrag abgeschlossen':'✓ Auftrag abgeschlossen'
 return ({waiting:'Wartend',blocked:'Blockiert',payment:'Zahlung offen',reopened:'Wiedereröffnet'})[x.process?.label170]||''
}
function progress170(d){
 const pct=pct170(d),ok=pct===100,r=d.ledger100||d.ledger170
 const name=ok?(d.finished170?'✓ Testauftrag abgeschlossen':'✓ Auftrag abgeschlossen'):d.next?.title||'Abschluss prüfen'
 return '<button type="button" class="progress170 '+(ok?'complete170':'')+'" data-progress170="'+esc(d.job_id)+'"><strong>'+pct+' % · '+esc(name)+'</strong><progress max="100" value="'+pct+'"></progress><span>'+(summary560(d)||d.steps.filter(x=>x.done).length+' von '+d.steps.length+' Schritten')+(r?.bill?' · Testrechnung · '+esc(f100Status(r.bill)):'')+'</span><span>'+(ok?'Abschlussprotokoll':'Offene Schritte')+' ansehen →</span></button>'
}
function protocol170(id){
 const detail=opsCase===id,x=gwQuickRow(id),d=detail?gwProcessCurrent:x?.process
 if(!profile?.owner||!gwWorkspace()||d?.job_id!==id)return
 const l=d.ledger100||d.ledger170,b=l?.bill,ok=pct170(d)===100
 const trail=d.trail170||l?.history?.filter(e=>['finish','reopen170'].includes(e.op))||[]
 const phases=gwProcessPhases(d),num=x?.numbers?.order_number||l?.defaults?.order||id
 const lines=['Vorgang '+num,(l?'Testbetrieb · ':'')+pct170(d)+' % · '+(ok?'Auftrag abgeschlossen':'Bearbeitung offen'),
 'Leistung · '+(phases[7].complete?'abgeschlossen':'offen'),
 'Auftragswert · '+f100Money(Number(d.schedule?.agreed_amount_cents??d.selected_amount_cents??NaN)),
 'Provision brutto · '+f100Money(Number(d.fee_gross_cents??NaN)),
 b?'Testrechnung '+(b.num||'Entwurf')+' · '+f100Status(b)+' · Zahlung '+f100Money(b.paid):'Rechnung · '+(d.invoice?.number||'–'),
 d.reason170||(l?.blocked?'Offenen Supportfall klären.':'')].filter(Boolean)
 const events=trail.map(e=>{
  const snap=e.snapshot||e.payload?.snapshot170
  return [new Date(e.at).toLocaleString('de-DE',{timeZone:'Europe/Berlin'}),e.op==='finish'?'Abschluss bestätigt':'Wiedereröffnet',e.num||b?.num,e.reason||e.payload?.reason,snap?'Bezahlt '+f100Money(snap.paid):'',e.actor?'Konto '+e.actor:''].filter(Boolean).join(' · ')
 })
 const el=document.createElement('dialog')
 el.id='protocol170'
 const reopen=ok&&l?.finished&&b&&(!x?.disposition||x.disposition==='active')
 el.innerHTML='<header><strong>'+(ok?'Abschlussprotokoll':'Auftragsfortschritt')+'</strong><button type="button" data-exit>Schließen</button></header><p>'+lines.map(v=>esc(v)).join('<br>')+'</p>'+
 phases.map(p=>'<details '+(!p.complete&&d.next?.phase_no===p.no?'open':'')+'><summary>'+ (p.complete?'✓ ':'')+p.no+' · '+esc(p.title)+' ('+p.done+'/'+p.total+')</summary>'+p.steps.map(s=>s.done?'<div>✓ '+esc(s.title)+'</div>':'<button type="button" data-step="'+d.steps.indexOf(s)+'">'+esc(s.title)+' →</button>').join('')+'</details>').join('')+
 (events.length?'<h3>Verlauf · Berlin</h3>'+events.map(v=>'<p>'+esc(v)+'</p>').join(''):'')+
 (ok?'<button type="button" data-pdf>Protokoll als PDF</button>':'')+
 (reopen?'<details><summary>Testauftrag wiedereröffnen</summary><p>Die letzten zwei Abschlussschritte werden wieder geöffnet. Rechnung und Zahlung bleiben erhalten.</p><form><label>Grund<select name="reason">'+['Reklamation','Rechnungskorrektur','Zahlungsrückbuchung','Fehlende Unterlagen','Nachtrag','Fehlerhafter Abschluss','Sonstiges'].map(v=>'<option>'+v+'</option>').join('')+'</select></label><label>Notiz<input name="note" maxlength="450"></label><button>Wiedereröffnung bestätigen</button></form></details>':'')+'<p role="alert"></p>'
 document.body.append(el)
 el.onclose=()=>el.remove()
 el.showModal()
 const error=msg=>{el.querySelector('[role=alert]').textContent=msg}
 el.onclick=e=>{
  if(e.target.hasAttribute('data-exit'))el.close()
  if(e.target.hasAttribute('data-pdf')){
   const body=[...lines,...phases.map(p=>p.no+' · '+p.title+' · '+p.done+'/'+p.total),...trail560(d),...events].join('\n')
   try{save29(new Blob([gwDraftPdf([{close170:true,title:'Abschlussprotokoll',body,revision:b?.rev||1,numbers:x?.numbers}])],{type:'application/pdf'}),'Abschlussprotokoll-'+num+'.pdf')}
   catch{error('PDF konnte nicht erstellt werden. Bitte über die Druckfunktion des Browsers speichern.')}
  }
  const step=d.steps[e.target.dataset.step]
  if(step){
   el.close()
   if(detail)return gwWorkBack(step)
   run(async()=>{await gwListOpen(id,'process');gwProcessSelectedJob=id;gwProcessSelectedPhase=step.phase_no;orderDocFocus='gw-work-step-'+step.key;return ''})
  }
 }
 el.onsubmit=async e=>{
  e.preventDefault()
  const form=e.target,note=form.elements.note.value.trim(),why=form.elements.reason.value
  if(!reopen||!profile?.owner||!gwWorkspace())return
  if(why==='Sonstiges'&&note.length<4)return error('Bitte den Grund in der Notiz erläutern.')
  const btn=form.querySelector('button')
  if(btn.disabled||!confirm('Testauftrag wirklich wiedereröffnen?'))return
  btn.disabled=true
  try{
   await f100RPC(id,'reopen170',b.id,b.rev,{confirm:'yes',reason:why+(note?' – '+note:'')})
   el.close()
   run(async()=>{if(!opsCase){opsFilter='reopened';opsPage=1}else{gwProcessSelectedPhase=10;erpCaseTab='process'}return 'Testauftrag wiedereröffnet.'})
  }catch{btn.disabled=false;error('Wiedereröffnung nicht bestätigt. Bitte neu laden und Abschluss, Zugriffsrechte und offene Supportfälle prüfen.')}
 }
}
document.addEventListener('click',e=>{
 const a=e.target.closest('[data-progress170]')
 if(a){e.preventDefault();e.stopPropagation();protocol170(a.dataset.progress170)}
},true)
