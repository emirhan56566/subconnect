// Manual simulator only. No queue, scheduler, retries, or arbitrary address.
const PROJECT="https://oyyvkppkqtermfzqbbeb.supabase.co";
const origins=new Set(["https://gewerkora-staging.onrender.com","https://gewerkora.com","https://www.gewerkora.com"]);
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const statuses=new Set(["sent","delivered","delivery_delayed","bounced","complained","failed","opened","clicked","scheduled","queued","canceled","suppressed"]);
const env=(k)=>Deno.env.get(k)||"";
function key(kind){try{const k=JSON.parse(env(kind==="public"?"SUPABASE_PUBLISHABLE_KEYS":"SUPABASE_SECRET_KEYS")).default;if(typeof k==="string"&&k.startsWith(kind==="public"?"sb_publishable_":"sb_secret_"))return k;}catch{}return env(kind==="public"?"SUPABASE_ANON_KEY":"SUPABASE_SERVICE_ROLE_KEY");}
function reply(status,body,origin){return new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store",...(origin?{"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"authorization, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS","Vary":"Origin"}:{})}});}
async function rpc(name,body,token){
 const service=token===null,k=key(service?"service":"public");if(!k)throw Error("CONFIG");
 const r=await fetch(PROJECT+"/rest/v1/rpc/"+name,{method:"POST",headers:{apikey:k,...(service?(k.startsWith("sb_secret_")?{}:{Authorization:"Bearer "+k}):{Authorization:token}),"Content-Type":"application/json"},body:JSON.stringify(body),signal:AbortSignal.timeout(10000),redirect:"error"});
 if(!r.ok)throw Error("RPC_"+r.status);return await r.json();
}
async function record(id,event,provider,http,delivery=null){if(await rpc("gw_invoice_mail_record",{p_attempt:id,p_event:event,p_provider:provider,p_http:http,p_delivery:delivery},null)!==true)throw Error("RECORD");}
Deno.serve(async(req)=>{
 const origin=req.headers.get("origin")||"";
 if(!origins.has(origin))return reply(403,{error:"ORIGIN"},"");
 if(req.method==="OPTIONS")return new Response(null,{status:204,headers:{"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Headers":"authorization, apikey, content-type","Access-Control-Allow-Methods":"POST, OPTIONS","Vary":"Origin"}});
 if(req.method!=="POST"||env("SUPABASE_URL").replace(/\/$/,"")!==PROJECT)return reply(403,{error:"FORBIDDEN"},origin);
 const token=req.headers.get("authorization")||"";
 if(token.length>12000||!/^Bearer [A-Za-z0-9_.-]+$/.test(token))return reply(401,{error:"AUTH_REQUIRED"},origin);
 const resend=env("RESEND_API_KEY");
 if(!resend||!key("service")||!key("public"))return reply(503,{error:"NOT_CONFIGURED"},origin);
 try{
 const raw=await req.text();if(raw.length>2048)return reply(413,{error:"SIZE"},origin);
 const d=JSON.parse(raw);
 if(d.action==="send"){
  if(!uuid.test(d.preview||"")||!/^[a-f0-9]{64}$/.test(d.hash||""))return reply(400,{error:"INVALID"},origin);
  // Caller JWT validated by Supabase REST, owner/MFA/lease/intent bound in DB.
  const a=await rpc("gw_invoice_mail_consume",{p_preview:d.preview,p_hash:d.hash},token);
  const x=a.payload,id=a.attempt_id;
  if(!uuid.test(id||""))return reply(502,{error:"OUTCOME_UNCERTAIN"},origin);
  let event="uncertain",provider=null,http=null;
  try{
   if(x?.test_only!==true||x.to!=="delivered@resend.dev"||x.from!=="Gewerkora | Rechnungswesen <noreply@mail.gewerkora.com>"||x.reply_to!=="rechnung@gewerkora.com"||!/^GW-TEST-[0-9]{4}-[0-9]{6}$/.test(x.document_number)||x.filename!==x.document_number+".pdf"||x.subject!=="[TEST] Gewerkora – "+x.document_number||typeof x.text!=="string"||x.text.length>4000||typeof a.pdf_base64!=="string"||a.pdf_base64.length>2666672)throw Error("PAYLOAD");
   const bytes=Uint8Array.from(atob(a.pdf_base64),c=>c.charCodeAt(0));
   const hash=Array.from(new Uint8Array(await crypto.subtle.digest("SHA-256",bytes)),b=>b.toString(16).padStart(2,"0")).join("");
   if(bytes.length>2000000||String.fromCharCode(...bytes.slice(0,5))!=="%PDF-"||hash!==x.pdf_sha256)throw Error("ATTACHMENT");
   const r=await fetch("https://api.resend.com/emails",{method:"POST",headers:{Authorization:"Bearer "+resend,"Content-Type":"application/json","Idempotency-Key":"gw-manual-test-invoice/"+id},body:JSON.stringify({from:x.from,to:[x.to],reply_to:x.reply_to,subject:x.subject,text:x.text,attachments:[{filename:x.filename,content:a.pdf_base64}]}),signal:AbortSignal.timeout(12000),redirect:"error"});
   http=r.status;
   if(r.ok){const result=await r.json();if(uuid.test(result.id||"")){provider=result.id;event="accepted";}}
   else if(r.status>=400&&r.status<500&&r.status!==408&&r.status!==409&&r.status!==429)event="rejected";
  }catch{/* ambiguous: never retry */}
  try{await record(id,event,provider,http);}catch{return reply(502,{error:"OUTCOME_UNCERTAIN",attempt_id:id},origin);}
  return reply(200,{test_only:true,attempt_id:id,send_status:event},origin);
 }
 if(d.action==="status"){
  if(!uuid.test(d.attempt||""))return reply(400,{error:"INVALID"},origin);
  const ref=await rpc("gw_invoice_mail_provider_ref",{p_attempt:d.attempt},token);
  if(!uuid.test(ref||""))return reply(403,{error:"NO_REFERENCE"},origin);
  let http=null,status=null;
  try{const r=await fetch("https://api.resend.com/emails/"+ref,{headers:{Authorization:"Bearer "+resend},signal:AbortSignal.timeout(10000),redirect:"error"});http=r.status;if(r.ok){const x=await r.json();if(x.id===ref&&statuses.has(x.last_event))status=x.last_event;}}catch{}
  await record(d.attempt,status?"status_checked":"status_unavailable",null,http,status);
  return reply(200,{test_only:true,delivery_status:status,status_available:status!==null},origin);
 }
 return reply(400,{error:"ACTION"},origin);
 }catch{return reply(403,{error:"ACTION_NOT_COMPLETED_CHECK_STATUS"},origin);}
});
