// Display only known messages. Never echo database details, form contents or credentials.
const gwFixes=new Map()
function gwFix(keys,title,help){
 for(const key of keys.split('|'))gwFixes.set(key,[title,help])
}
gwFix('Fresh TOTP verification required','Die Sicherheitsbestätigung ist älter als fünf Minuten oder fehlt.','Bestätige hier einen aktuellen sechsstelligen Code aus deiner Authenticator-App. Klicke danach im offenen Formular erneut auf „Intern speichern“.')
gwFix('MFA required|Action session locked|Owner session required|processSession|sessionExpired','Die Arbeitssitzung ist gesperrt oder abgelaufen.','Melde dich erneut mit dem Authenticator an. Öffne anschließend die Akte und prüfe vor dem Speichern den aktuellen Stand.')
gwFix('Convert inquiry to order before invoicing|Convert inquiry to order before linking invoice|noOrder','Die Auftragsnummer fehlt.','Öffne die Übersicht der Anfrage. Übernimm sie als Auftrag und prüfe, ob eine AU-Nummer vergeben wurde.')
gwFix('Test-only guard|Nur Testbetrieb|Real inquiry cannot receive a fictional invoice|Nur aktive Testakten','Für diese Akte ist die Testfunktion gesperrt.','Bei echten Anfragen unter Rechnung & Zahlung die Pilotübergabe ausfüllen. Für eine Simulation eine aktive, fiktive Testakte verwenden.')
gwFix('Buyer PDF fixture not yet supported','Für diesen Rechnungsempfänger fehlt eine Testvorlage.','Die Vorlage unterstützt nur Fachbetriebe als Gebührenschuldner. Prüfe die Vereinbarung unter Vergütung. Ändere den Schuldner nur, wenn die Vereinbarung das vorsieht.')
gwFix('Invalid test due date','Das Zahlungsziel liegt außerhalb des erlaubten Zeitraums.','Wähle eine Testfälligkeit zwischen heute und 365 Tagen ab heute.')
gwFix('Explicit current simulation required|Explicit current test plan required','Die Testrechnung hat keinen bestätigten aktuellen Plan oder es existiert bereits ein Beleg.','Prüfe unter Finanzen zuerst vorhandene Rechnungen. Falls keine vorliegt, lade die aktuelle Vergütung und bestätige den Testbeleg.')
gwFix('testConfirm','Die Bestätigung für den Testbeleg fehlt.','Setze unter Testfälligkeit den Haken für den fiktiven Beleg ohne Zahlungsanspruch.')
gwFix('Test invoice already created|Rechnung bereits verknüpft|Idempotency conflict|Invoice not eligible for link','Die Rechnung ist bereits verknüpft oder der Beleg passt nicht zum Auftrag.','Öffne Finanzen und prüfe die Belegnummer, den Bruttobetrag und den Stornostatus. Erstelle keine zweite Rechnung.')
gwFix('Plan changed|Version changed|processChanged|40001|23505','Der gespeicherte Stand hat sich geändert.','Sichere deine Eingaben, lade die Akte neu und vergleiche die aktuelle Version vor dem nächsten Speichern.')
gwFix('Schedule required|Acceptance invalid|Reason required','Die Abnahmedaten fehlen oder sind ungültig.','Prüfe unter Budget und Termine den Ausführungszeitraum. Trage die Ist-Termine ein und begründe Abweichungen mit mindestens zehn Zeichen.')
gwFix('Pilot review incomplete|Incomplete evidence|Invalid review|gwQualityMissing','Der Nachweis ist unvollständig.','Prüfe die Pflichtfelder im aufgeklappten Formular und die Nachweise der vorherigen Phase. Fülle Textfelder mit mindestens drei Zeichen aus.')
gwFix('Already closed','Die Akte ist bereits abgeschlossen.','Prüfe die Historie und kläre mit der Leitung, ob die Akte wieder geöffnet werden muss.')
gwFix('processPrerequisites|Vorherige Schritte abschließen|Stand oder Nachweis prüfen','Ein erforderlicher Schritt oder Nachweis fehlt.','Öffne im Prozessleitfaden den ersten offenen Schritt. Prüfe vor der Abrechnung Vergütung, Vermittlungserfolg und Abschlussnachweis.')
gwFix('Testfinanzen nicht freigegeben|Bearbeitungsrecht fehlt|42501|403','Die Berechtigung für diese Aktion fehlt.','Lass die Aktenzuweisung und die Finanzfreigabe durch die Teamleitung prüfen.')
gwFix('Betrag oder Limit prüfen','Der Betrag passt nicht zur Freigabe.','Vergleiche den vereinbarten Betrag mit der freigegebenen Summe und deinem Bearbeitungslimit.')
gwFix('network','Die Verbindung zum Server ist unterbrochen.','Prüfe die Internetverbindung. Kontrolliere nach dem erneuten Öffnen zuerst, ob der Beleg bereits gespeichert wurde.')
gwFix('429','Zu viele Anfragen in kurzer Zeit.','Warte eine Minute und prüfe dann den aktuellen Stand.')
gwFix('unknownSave','Der Server hat die Speicherung nicht eindeutig bestätigt.','Öffne die Akte erneut und prüfe die vorhandenen Belege, bevor du den Vorgang wiederholst.')
function gwFailure(err,status){
 const reason=[err?.message,err?.code,String(status)].find(k=>gwFixes.has(k))
 const e=Error(reason||(status===401?'sessionExpired':'error'))
 e.httpStatus=status
 return e
}
function gwShowIssue(e,known=''){
 const key=e?.message,issue=gwFixes.get(key)
 const title=issue?.[0]||known||('Die Aktion konnte nicht bestätigt werden'+(Number.isInteger(e?.httpStatus)?' (HTTP '+e.httpStatus+')':'')+'.')
 const help=issue?.[1]||'Prüfe den aktuellen Stand in der Akte und die markierten Pflichtfelder. Bleibt das Problem bestehen, nenne der Leitung die Aktion, die Uhrzeit und diese Meldung.'
 gwToast('error',title)
 const box=document.getElementById('gw-action-toast')
 box.setAttribute('role','alert')
 box.querySelector('small').textContent='Hilfe über das ⓘ öffnen'
 const info=document.createElement('button')
 info.type='button';info.textContent='ⓘ';info.setAttribute('aria-label','So behebst du den Fehler')
 info.setAttribute('aria-expanded','false');info.setAttribute('aria-controls','gw-error-help')
 info.style.cssText='color:#1854a2;font-size:23px;min-width:36px;min-height:40px;padding:0'
 const panel=document.createElement('div')
 panel.id='gw-error-help';panel.hidden=true;panel.style.cssText='margin-top:10px;font-size:13px;line-height:1.5'
 panel.innerHTML='<strong>So gehst du vor</strong>'+esc(help)
 box.querySelector('small').after(panel)
 box.lastElementChild.before(info)
 box.style.maxHeight='80vh';box.style.overflowY='auto'
 info.onclick=()=>{panel.hidden=!panel.hidden;info.setAttribute('aria-expanded',String(!panel.hidden))}
 if(key==='Fresh TOTP verification required'&&profile?.owner&&ownerSessionReady){
  const button=document.createElement('button')
  button.type='button';button.textContent='Code bestätigen'
  button.style.cssText='display:block;background:#1854a2;color:white;border-radius:8px;padding:10px;margin-top:8px;font-size:13px'
  button.onclick=()=>gwRecheck(button)
  box.querySelector('small').after(button)
 }
}
async function gwRecheck(button){
 if(busy||!gwWorkspace()||!profile?.owner)return
 const before=token,job=opsCase,dialog=document.createElement('dialog')
 dialog.style.cssText='border:0;border-radius:16px;max-width:min(390px,90vw);padding:22px;color:#18324b'
 dialog.innerHTML='<form><h3>Aktion bestätigen</h3><p>Deine Eingaben bleiben in der Akte. Nach der Bestätigung kannst du erneut speichern.</p><label>Authenticator<select required></select></label><label>Aktueller Code<input type="text" inputmode="numeric" autocomplete="one-time-code" pattern="[0-9]{6}" maxlength="6" required></label><p role="status">Authenticator wird geladen …</p><button disabled>Bestätigen</button> <button type="button" class="alt">Abbrechen</button></form>'
 const form=dialog.querySelector('form'),[select,input,ok,cancel]=form.elements,status=form.querySelector('p[role]')
 let pending=false
 document.body.append(dialog);dialog.showModal()
 dialog.oncancel=e=>{if(pending)e.preventDefault()}
 dialog.onclose=()=>{input.value='';dialog.remove();button.focus()}
 cancel.onclick=()=>dialog.close()
 form.onsubmit=async ev=>{
  ev.preventDefault();ev.stopPropagation()
  if(pending||busy||ok.disabled||!dialog.open)return
  if(token!==before||job!==opsCase||!gwWorkspace()||ownerIdleExpired()){dialog.close();gwShowIssue(Error('sessionExpired'));return}
  pending=busy=ok.disabled=cancel.disabled=true
  const code=input.value;input.value=''
  try{
   await ownerLoginMfaVerify({factor:select.value,code},true)
   dialog.close();gwToast('success','Bestätigt. Bitte jetzt erneut speichern.')
   document.querySelector('#gw-work-step-invoice form[data-form="gw_quality"] button')?.focus()
  }catch{
   status.textContent='Die Bestätigung war nicht erfolgreich. Prüfe die Uhrzeit und verwende den nächsten Code. Falls nötig, melde dich erneut an.'
   input.focus()
  }finally{pending=busy=ok.disabled=cancel.disabled=false}
 }
 try{
  const factors=await ownerVerifiedFactors()
  if(!dialog.open)return
  factors.forEach((f,i)=>select.add(new Option(f.friendly_name||'Authenticator '+(i+1),f.id)))
  if(!factors.length)throw Error()
  ok.disabled=false;status.textContent='';input.focus()
 }catch{status.textContent='Authenticator nicht verfügbar. Bitte erneut anmelden.'}
}
