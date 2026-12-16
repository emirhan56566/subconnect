// Restricted test receipt only. No caller-supplied recipient, body or API key.
// The database claim is permanent. No automatic retry after uncertain provider outcome.
export async function sendTestReceipt(job, rpc, key, fetcher=fetch) {
  try {
    const a=await rpc("gw_receipt_mail_claim",{p_job:job});
    if(a?.claimed!==true||a.job_id!==job)return "not_claimed";
    let state="unknown",provider=null,http=null,error="transport_unknown";
    if(!key){state="failed";error="missing_key";}
    else try{
      const response=await fetcher("https://api.resend.com/emails",{
        method:"POST",headers:{Authorization:"Bearer "+key,"Content-Type":"application/json","Idempotency-Key":"gw-test-receipt/"+job},
        body:JSON.stringify({from:"Gewerkora <noreply@mail.gewerkora.com>",to:[a.recipient],subject:a.subject,text:a.text,html:a.html}),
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
