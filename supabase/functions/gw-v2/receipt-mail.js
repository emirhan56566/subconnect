// Restricted test receipt only. No caller-supplied recipient, body or API key.
// The database claim is permanent. No automatic retry after uncertain provider outcome.
// Status code is supplied only by the already validated new public submission.
// Never place the bearer code in an archive, URL, log, subject or provider metadata.
export function receiptWithStatusCode(a, code) {
  if(typeof code!=="string"||! /^[a-f0-9]{64}$/.test(code))return {text:a.text,html:a.html};
  const url="https://gewerkora.com/#track";
  const text=a.text+"\n\nIhren Anfragestatus prüfen\nPersönlicher Statuscode:\n"+code+"\n\nÖffnen Sie "+url+" und geben Sie diesen Code ein. Der Statuscode ist 30 Tage gültig. Bitte bewahren Sie ihn vertraulich auf. Eine Anmeldung ist nicht erforderlich.";
  const section='<div style="max-width:620px;margin:12px auto 24px;padding:20px;box-sizing:border-box;background:#fff;border:1px solid #dce4df;border-radius:12px;color:#17363d;font-family:Arial,sans-serif;line-height:1.55"><h2 style="margin-top:0;font-size:20px;color:#12665b">Ihren Anfragestatus prüfen</h2><p>Mit Ihrem persönlichen Statuscode können Sie den aktuellen Bearbeitungsstand online abrufen.</p><p style="font-size:13px;font-weight:bold">Persönlicher Statuscode</p><p style="background:#eef5f1;padding:12px;font-family:monospace;font-size:14px;overflow-wrap:anywhere;word-break:break-all">'+code+'</p><p><a href="'+url+'" style="display:inline-block;background:#12665b;color:white;padding:12px 20px;border-radius:8px;text-decoration:none;font-weight:bold">Anfragestatus prüfen</a></p><p style="font-size:13px;color:#526762">30 Tage gültig. Bitte vertraulich aufbewahren. Keine Anmeldung erforderlich.</p></div>';
  const html=a.html.includes("</body>")?a.html.replace("</body>",section+"</body>"):a.html+section;
  return {text,html};
}
export async function sendTestReceipt(job, rpc, key, fetcher=fetch, statusCode=null) {
  try {
    const a=await rpc("gw_receipt_mail_claim",{p_job:job});
    if(a?.claimed!==true||a.job_id!==job)return "not_claimed";
    let state="unknown",provider=null,http=null,error="transport_unknown";
    if(!key){state="failed";error="missing_key";}
    else try{
      const response=await fetcher("https://api.resend.com/emails",{
        method:"POST",headers:{Authorization:"Bearer "+key,"Content-Type":"application/json","Idempotency-Key":"gw-test-receipt/"+job},
        body:JSON.stringify({from:"Gewerkora <noreply@mail.gewerkora.com>",to:[a.recipient],subject:a.subject,...receiptWithStatusCode(a,statusCode)}),
        redirect:"error",signal:AbortSignal.timeout(8000)
      });
      http=response.status;
      if(response.ok){
        const d=await response.json().catch(()=>null);
        if(typeof d?.id==="string"&&/^[A-Za-z0-9_-]{1,128}$/.test(d.id)){state="accepted";provider=d.id;error=null;}
        else{state="unknown";error="response_unknown";}
      }else if(response.status>=400&&response.status<500){state="failed";error="provider_rejected";}
      else {state="unknown";error="response_unknown";}
    }catch{state="unknown";error="transport_unknown";}
    const result=await rpc("gw_receipt_mail_finish",{p_job:job,p_state:state,p_provider_id:provider,p_http:http,p_error:error});
    return result?.recorded===true?state:"unknown";
  }catch{console.error("GW restricted receipt outcome uncertain");return "unknown";}
}
