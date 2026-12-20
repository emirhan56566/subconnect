export function processR25(source,helpers){
 const patch=(from,to)=>{
 if(!source.includes(from))throw Error('Missing ERP integration point: '+from.slice(0,55));
 source=source.replace(from,()=>to)
 };
 patch("const gwProcessLabel=",helpers+"\nconst gwProcessLabel=x=>gwQLabel(x);\nconst gwPreviousProcessLabel=");
 patch("d[id].phase_count!==10)throw Error('error');return d;", "d[id].phase_count!==10)throw Error('error');for(const id of ids)for(const step of d[id].steps)step.current=step.key===d[id].next?.key;return d;");
 patch("actions.waiting='Wartet auf Rückmeldung';","actions.wait_customer='Wartet auf Kunden';actions.wait_partner='Wartet auf Fachbetrieb';");
 patch("async function gwProcessSave(id,d){","async function gwProcessSave(id,d){if(['wait_customer','wait_partner'].includes(d.operation)){if(!d.due||String(d.note||'').trim().length<3)throw Error('gwQualityWait');d.note=(d.operation==='wait_partner'?'Fachbetrieb':'Kunde')+' · '+d.note.trim().slice(0,1470);d.operation='waiting';}");
 patch("return gwWorkCard(current,x)+note+extra;","return gwQPanel(current,x)+gwWorkCard(current,x)+note+extra;");
 patch(`<span class="gw-phase-mark '+gwProcessClass(x)+'">'+(x.done?'✓':x.waiting?'…':'○')+'</span>`,`'+gwQIcon(x)+'`);
 patch(`<span class="gw-phase-mark '+gwProcessClass(x)+'">'+(x.done?'✓':'○')+'</span>`,`'+gwQIcon(x)+'`);
 patch(`<span class="gw-phase-mark '+(x.complete?'done':d.next?.phase_no===x.no?'active':'pending')+'">'+(x.complete?'✓':x.no)+'</span>`,`'+gwQIcon(gwQPhase(x,d),x.complete?'✓':x.no)+'`);
 patch("esc(x.complete?'Abgeschlossen':x.done?'In Bearbeitung':'Ausstehend')","esc(gwQLabel(gwQPhase(x,d)))");
 patch(`<div class="gw-process-panel-grid">`,`<details style="margin:8px 0"><summary>Statusfarben und Symbole</summary><div style="display:flex;flex-wrap:wrap;gap:12px;padding:12px 0">'+Object.values(gwQualityStates).map(([icon,label,color])=>'<span style="color:'+color+';font-weight:650">'+icon+' '+esc(label)+'</span>').join('')+'</div></details><div class="gw-process-panel-grid">`);
 patch("if(action==='gw_process_write'){","if(action==='gw_quality'){await gwQSave(f.dataset.id,d);return 'success'}if(action==='gw_process_write'){");
 patch("gwDispositionReason:","gwQualityMissing:'Bitte alle Nachweise ausfüllen.',gwQualityWait:'Bitte Grund und Wiedervorlage angeben.',gwQualityDates:'Beginn und Ende müssen in der richtigen Reihenfolge liegen und dürfen nicht in der Zukunft liegen.',gwQualityReason:'Terminabweichung mit mindestens 10 Zeichen erklären.',gwQualityDetail:'Bitte ein konkretes Ergebnis mit mindestens 15 Zeichen dokumentieren.',gwQualitySupport:'Bei Supportfällen die Lösung dokumentieren. Eine Ausnahme benötigt mindestens 10 Zeichen Begründung.',gwDispositionReason:");
 patch("if(x.key==='lv_review')data.positions=", "if(action==='review'&&['decision','success','monitor'].includes(x.key)&&String(data.result||'').trim().length<15)throw Error('gwQualityDetail');if(action==='review'&&x.key==='support'&&data.resolution==='Nicht erforderlich'&&(gwProcessCurrent.workbench.support.length||String(data.reason||'').trim().length<10))throw Error('gwQualitySupport');if(x.key==='lv_review')data.positions=");
 patch("if(!x.done&&x.mode!=='closure'){","if(!x.done&&!x.pilot_block&&x.mode!=='closure'){");
 patch(`esc(gwListStatus(x))+'</span></div><div class="gw-list-meta">`,`esc(gwListStatus(x))+'</span></div>'+(d?.quality?.handover?'<p><strong>Pilotübergabe · '+esc(d.quality.handover.data.action)+'</strong></p>':'')+'<div class="gw-list-meta">`);
 return source
}
