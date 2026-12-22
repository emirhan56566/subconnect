// Owner-only, read-only status check against the existing Resend account.
const project="https://oyyvkppkqtermfzqbbeb.supabase.co",domain="mail.gewerkora.com";
const origins=new Set(["https://gewerkora-staging.onrender.com","https://gewerkora.com","https://www.gewerkora.com"]);
const env=k=>Deno.env.get(k)||"";
function publicKey(){try{const k=JSON.parse(env("SUPABASE_PUBLISHABLE_KEYS")).default;if(typeof k==="string"&&k.startsWith("sb_publishable_"))return k;}catch{}return env("GW_V2_PUBLISHABLE_KEY")||env("SUPABASE_ANON_KEY");}
function reply(status,data,origin){return new Response(JSON.stringify(data),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store",...(origin?{"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"authorization, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS","Vary":"Origin"}:{})}});}
async function domainCheck(key){
 const result={domain,checked_at:new Date().toISOString(),read_only:true,sent:false};
 if(!key)return {...result,status:"missing_key"};
 try{
  const r=await fetch("https://api.resend.com/domains",{method:"GET",headers:{Authorization:"Bearer "+key},redirect:"error",cache:"no-store",signal:AbortSignal.timeout(10000)});
  if(r.status===401||r.status===403)return {...result,status:"provider_permission_required",provider_http:r.status};
  if(!r.ok)return {...result,status:"provider_error",provider_http:r.status};
  const d=await r.json();if(!Array.isArray(d.data))return {...result,status:"provider_error"};
  const match=d.data.find(x=>x?.name===domain);
  if(!match)return {...result,status:d.has_more===true?"not_in_first_page":"not_found"};
  const valid=["verified","pending","not_started","failed","temporary_failure","partially_verified"];
  const capability=x=>["enabled","disabled"].includes(x)?x:"unknown";
  return {...result,status:valid.includes(match.status)?match.status:"unknown",sending:capability(match.capabilities?.sending),receiving:capability(match.capabilities?.receiving)};
 }catch{return {...result,status:"provider_error"};}
}
async function receiptCheck(job,token,pub,key){
 const result={job_id:job,checked_at:new Date().toISOString(),read_only:true,sent:false};
 if(!key)return {...result,status:"missing_key"};
 try{
  const lookup=await fetch(project+"/rest/v1/rpc/gw_erp_receipt_mail_read",{method:"POST",headers:{apikey:pub,Authorization:token,"Content-Type":"application/json"},body:JSON.stringify({p_job:job}),redirect:"error",signal:AbortSignal.timeout(8000)});
  if(!lookup.ok)return {...result,status:"archive_unavailable"};
  const data=await lookup.json(),row=data?.rows?.find(x=>x?.job_id===job&&x?.state==="accepted");
  if(!row||typeof row.provider_id!=="string"||! /^[A-Za-z0-9_-]{1,128}$/.test(row.provider_id))return {...result,status:"not_found"};
  const r=await fetch("https://api.resend.com/emails/"+encodeURIComponent(row.provider_id),{method:"GET",headers:{Authorization:"Bearer "+key},redirect:"error",cache:"no-store",signal:AbortSignal.timeout(10000)});
  if(r.status===401||r.status===403)return {...result,status:"provider_permission_required",provider_http:r.status};
  if(!r.ok)return {...result,status:"provider_error",provider_http:r.status};
  const d=await r.json(),allowed=["sent","delivered","delivery_delayed","bounced","complained","failed","opened","clicked","scheduled","queued","canceled","suppressed","received"];
  return {...result,status:allowed.includes(d?.last_event)?d.last_event:"unknown"};
 }catch{return {...result,status:"provider_error"};}
}
Deno.serve(async req=>{
 const origin=req.headers.get("origin")||"";
 if(!origins.has(origin))return reply(403,{error:"ORIGIN"},"");
 if(req.method==="OPTIONS")return new Response(null,{status:204,headers:{"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"authorization, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS","Vary":"Origin"}});
 if(req.method!=="POST"||env("SUPABASE_URL").replace(/\/$/,"")!==project)return reply(403,{error:"FORBIDDEN"},origin);
 const token=req.headers.get("authorization")||"",pub=publicKey();
 if(!pub||token.length>12000||!/^Bearer [A-Za-z0-9_.-]+$/.test(token))return reply(403,{error:"AUTH_REQUIRED"},origin);
 try{
  const raw=await req.text();if(raw.length>256)return reply(413,{error:"SIZE"},origin);
  const d=JSON.parse(raw);const domainAction=d?.action==="mail_domain"&&Object.keys(d).length===1;
  const receiptAction=d?.action==="receipt_status"&&Object.keys(d).length===2&&typeof d.job_id==="string"&&/^[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}$/i.test(d.job_id);
  if(!domainAction&&!receiptAction)return reply(400,{error:"ACTION"},origin);
  const session=await fetch(project+"/rest/v1/rpc/gw_owner_session_touch",{method:"POST",headers:{apikey:pub,Authorization:token,"Content-Type":"application/json"},body:"{}",redirect:"error",signal:AbortSignal.timeout(8000)});
  if(!session.ok||(await session.json())?.unlocked!==true)return reply(403,{error:"OWNER_SESSION_REQUIRED"},origin);
  return reply(200,domainAction?await domainCheck(env("RESEND_API_KEY")):await receiptCheck(d.job_id,token,pub,env("RESEND_READ_API_KEY")||env("RESEND_API_KEY")),origin);
 }catch{return reply(403,{error:"CHECK_NOT_COMPLETED"},origin);}
});
