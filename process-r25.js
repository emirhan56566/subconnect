// Status is derived from evidence, never a shortcut around a required step.
const gwQualityStates={
 done:['✓','Abgeschlossen','#187449'],active:['▶','In Bearbeitung','#175bb6'],
 customer:['K','Wartet auf Kunden','#926000'],partner:['F','Wartet auf Fachbetrieb','#ba4809'],
 blocked:['!','Blockiert','#b52839'],review:['↻','Erneut prüfen','#7142ac'],
 idle:['○','Noch nicht begonnen','#586779'],exempt:['–','Nicht erforderlich','#202933']
};
function gwQState(x){
 if(x.done)return x.exempt?'exempt':'done';
 if(x.pilot_block)return 'blocked';
 if(x.stale)return 'review';
 if(x.waiting)return x.note?.startsWith('Fachbetrieb · ')?'partner':'customer';
 if(x.due_on&&x.due_on<berlinDate())return 'blocked';
 if(x.task)return 'active';
 if(x.eligible)return 'active';
 return x.current||x.mode==='manual'&&x.recorded_at?'blocked':'idle';
}
function gwQLabel(x){
 return gwQualityStates[gwQState(x)][1]+(!x.done&&x.due_on&&x.due_on<berlinDate()?' · überfällig':'');
}
function gwQIcon(x,label=''){
 const [symbol,,color]=gwQualityStates[gwQState(x)];
 return '<span class="gw-phase-mark" style="background:'+color+';color:white;border:1px solid '+color+';flex-shrink:0" title="'+esc(gwQLabel(x))+'">'+esc(label||symbol)+'</span>';
}
function gwQPhase(p,d){
 return p.steps.find(x=>x.stale&&!x.done)||p.steps.find(x=>x.waiting&&!x.done)||p.steps.find(x=>x.key===d.next?.key)||p.steps.find(x=>!x.done)||{done:true};
}
const gwQSections={
 acceptance:['Abnahme & Leistungszeitraum',['start','Tatsächlicher Beginn','date'],['end','Tatsächliches Ende','date'],['customer','Kundenbestätigung · Datum und Referenz'],['protocol','Abnahmeprotokoll und ggf. Nachbesserungen'],['photos','Fotos · Ablageort oder Grund für Verzicht'],['defects','Mängel',['Keine','Offen','Behoben']],['deviation','Terminabweichung begründen oder „Keine“']],
 final:['Abschlussauswertung',['feedback','Kundenbewertung oder Rückmeldung ausstehend'],['margin','Erlös, Kosten und Deckungsbeitrag'],['archive','Dokumente und Archivablage'],['followup','Folgeauftrag / Wiedervorlage oder kein Bedarf']],
 handover:['Pilotübergabe zur Prüfung',['responsible','Verantwortliche Person'],['basis','Auftragsgrundlage und offene Voraussetzungen'],['consent','Kundenfreigabe · Nachweis oder offener Punkt'],['action','Übergabestatus',['Prüfung angefordert','Zurückgestellt','Übergabe vorbereitet']]]
};
function gwQPanel(d,x){
 const kind=x.key==='proof'?'acceptance':x.key==='report'?'final':x.key==='invoice'&&d.pilot?'handover':'';
 let out='';
 if(x.key==='request')out+='<p>'+esc(d.ad_source?'Anzeigenkennung · '+d.ad_source:'Herkunft bei der Kundenprüfung erfassen')+'</p>'+(d.duplicate_contact?'<strong style="color:#994810">Mögliche Dublette · E-Mail oder Telefonnummer auch in einer anderen Akte gefunden. Vor der Weiterbearbeitung abgleichen.</strong>':'');
 if(x.key==='closed'&&!x.done&&d.next&&d.next.key!=='closed')out+='<button type="button" class="alt" data-gw-phase="'+Number(d.next.phase_no)+'">Zuerst klären · '+esc(d.next.title)+' →</button>';
 if(x.key==='proof'&&!d.schedule?.start_on)out+='<button type="button" data-erp-case-tab="budget">Ausführungstermine erfassen →</button>';
 if(x.stale&&!x.done)out+='<p role="status">Die bisherige Bestätigung gilt nicht mehr. '+esc(({compare:'Angebote, Budget, Leistungsumfang und Fachbetriebe vergleichen.',contract_review:'Vertragsunterlagen und Vergabe prüfen.',success:'Vergütungsgrundlage, Vermittlungsnachweis und Kundenentscheidung prüfen.'})[x.key]||'Geänderte Angaben prüfen und erneut bestätigen.')+'</p>';
 if(!kind)return out;
 const [title,...fields]=gwQSections[kind],q=d.quality?.[kind],v=q?.data||{};
 const message=kind==='handover'?'„Prüfung angefordert“ erstellt eine interne Aufgabe für morgen. Die Übergabe kann nach Phase 8 vorbereitet werden. Vertrag und Rechnung bleiben im Pilotbetrieb gesperrt.':kind==='acceptance'?(!d.schedule?.start_on?'Zuerst die Ausführungstermine abstimmen.':v.defects==='Offen'?'Offene Mängel beheben und Abnahme aktualisieren.':d.accepted?'Abnahme erfasst. Zusätzlich ist ein geprüfter Nachweis erforderlich.':'Ist-Termine und Kundenbestätigung erfassen. Jede Terminabweichung ab 10 Zeichen begründen.'):'Abschlussbericht prüfen und die Auswertung dokumentieren.';
 const blocked=d.closed||kind==='acceptance'&&!d.schedule?.start_on;
 return out+'<details class="gw-work-editor" '+(!q&&!blocked?'open':'')+'><summary>'+esc(title)+' · '+esc(v.action||v.defects||(q?'Erfasst':'Offen'))+'</summary><p>'+esc(message)+'</p>'+
 (kind==='acceptance'&&d.schedule?.start_on?'<p>Geplant '+esc(gwCaseDate(d.schedule.start_on))+' – '+esc(gwCaseDate(d.schedule.end_on))+'</p>':'')+
 '<form data-form="gw_quality" data-id="'+esc(d.job_id)+'">'+mgHidden('kind',kind)+mgHidden('revision',q?.revision||'0')+'<fieldset style="border:0;min-width:0;padding:0" '+(blocked?'disabled':'')+'>'+
 fields.map(([key,label,type])=>'<label>'+esc(label)+(Array.isArray(type)?'<select name="'+key+'" required><option value="">Bitte auswählen</option>'+type.map(o=>'<option '+(o===v[key]?'selected':'')+'>'+esc(o)+'</option>').join('')+'</select>':type==='date'?'<input type="date" name="'+key+'" value="'+esc(v[key])+'" max="'+berlinDate()+'" required>':'<textarea rows="2" name="'+key+'" required minlength="3" maxlength="1200">'+esc(v[key])+'</textarea>')+'</label>').join('')+
 (blocked?'':'<button>Intern speichern</button>')+'</fieldset></form></details>';
}
async function gwQSave(id,d){
 const current=gwProcessCurrent;
 if(!current||id!==opsCase||current.job_id!==id||!Object.hasOwn(gwQSections,d.kind))throw Error('error');
 const data=Object.fromEntries(gwQSections[d.kind].slice(1).map(([k])=>[k,String(d[k]||'').trim()]));
 if(Object.values(data).some(v=>v.length<3))throw Error('gwQualityMissing');
 if(data.action==='Übergabe vorbereitet'&&current.next?.phase_no<9)throw Error('processPrerequisites');
 if(d.kind==='acceptance'){
 if(data.end<data.start||data.end>berlinDate())throw Error('gwQualityDates');
 if((data.start!==current.schedule?.start_on||data.end!==current.schedule?.end_on)&&data.deviation.length<10)throw Error('gwQualityReason');
 }
 await ownerSessionCheck();
 const r=await ownerActionRpc('gw_erp_quality_save',{p_job:id,p_kind:d.kind,p_expected:d.revision,p_data:data});
 if(!r?.recorded||r.external_action!==false)throw Error('error');
 gwProcessSelectedJob=id;gwProcessSelectedPhase={acceptance:8,final:10,handover:9}[d.kind];erpCaseTab='process';
 orderDocFocus='gw-work-step-'+({acceptance:'proof',final:'report',handover:'invoice'}[d.kind]);
}
