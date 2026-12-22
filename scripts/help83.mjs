export function help83(source,helper){
 function patch(a,b){
  if(!source.includes(a))throw Error('Fehlender Anschluss '+a)
  source=source.replace(a,()=>b)
 }
 patch("async function http(",helper+"\nasync function http(")
 patch("throw Error('error')}return r.json()}","throw gwFailure(err,r.status)}return r.json()}")
 patch("body:JSON.stringify(body),cache:'no-store'});if(!r.ok)", "body:JSON.stringify(body),cache:'no-store'}).catch(()=>{throw Error('network')});if(!r.ok)")
 patch("gwToast('error',({processPrerequisites:", "gwShowIssue(e,({processPrerequisites:")
 patch("clearTimeout(gwToastTimer);el.className", "clearTimeout(gwToastTimer);el.setAttribute('role','status');el.className")
 patch("async function ownerLoginMfaVerify(d){","async function ownerLoginMfaVerify(d,stay=false){")
 patch("ownerSessionStarted=ownerLastActivity=ownerLastPulse=Date.now();view='operations';opsTab='erp_home';opsCase='';","ownerSessionStarted=ownerLastActivity=ownerLastPulse=Date.now();if(!stay){view='operations';opsTab='erp_home';opsCase='';}")
 patch("if(!n.order_number)throw Error('error');opsCase=job","if(!n.order_number)throw Error('noOrder');opsCase=job")
 patch("if(d.operation==='make_test_invoice'){if(d.explicit_test!=='on')throw Error('error');","if(d.operation==='make_test_invoice'){if(d.explicit_test!=='on')throw Error('testConfirm');if(!d.due_on||d.due_on<berlinDate()||Date.parse(d.due_on)>Date.parse(berlinDate())+365*86400000)throw Error('Invalid test due date');")
 patch("r.external_action!==false)throw Error('error');if(d.operation==='make_test_invoice'", "r.external_action!==false)throw Error('unknownSave');if(d.operation==='make_test_invoice'")
 patch("const proc=gwProcessCurrent;if(proc)proc.workbench", "const proc=gwProcessCurrent;if(proc){for(const x of [...proc.steps,...(proc.phases||[]).flatMap(p=>p.steps||[]),proc.next]){if(x?.key!=='invoice')continue;x.title=proc.pilot?'Pilotübergabe zur Prüfung':proc.invoice?.cancelled?'Rechnung storniert':proc.invoice?'Rechnung vorhanden · Stand prüfen':'Testrechnung erstellen';if(proc.pilot)x.guide='Bei echten Anfragen bleibt die Rechnungsstellung gesperrt. Dokumentiere die Übergabe zur Prüfung.';}}if(proc)proc.workbench")
 patch("function gwWorkCard(d,x){","function gwWorkCard(d,x){if(d.pilot&&x.key==='invoice')return '';")
 patch("if(cfg.cloud&&profile?.owner&&!ownerSessionReady&&action!=='owner_mfa_verify')throw Error('error');","if(cfg.cloud&&profile?.owner&&!ownerSessionReady&&action!=='owner_mfa_verify')throw Error('sessionExpired');")
 patch("if(ownerIdleExpired()){await ownerIdleLogout();return;}const inErp", "if(ownerIdleExpired()){await ownerIdleLogout();gwShowIssue(Error('sessionExpired'));return;}const inErp")
 patch("}else msg(e.message==='disabled'?", "}else if(inErp){gwShowIssue(e)}else msg(e.message==='disabled'?")
 patch("return gwQPanel(current,x)+gwWorkCard(current,x)", "return (x.key==='invoice'?gwTrialBox83(current.job_id):'')+gwQPanel(current,x)+gwWorkCard(current,x)")
 patch("card('Auftragsbezogene Testrechnung',intro+", "gwTrialBox83(j.id)+card('Auftragsbezogene Testrechnung',intro+")
 patch("Fiktive Rechnungen sind bei echten Kundenanfragen gesperrt. Echte Rechnungsstellung benötigt die separate Finanzfreigabe.","Nutze oben den getrennten Testlauf. Die echte Rechnungsstellung benötigt eine separate Finanzfreigabe.")
 patch("Pilotübergabe zur Prüfung':proc.invoice", "Rechnung testen / Pilotübergabe':proc.invoice")
 return source
}
