// Staging-only Edge Function. Deploy only to reviewed staging project.
// No production deployment or real data without release approval.
import { normalizeBatch } from "./ted-adapter.js";
import { fetchBkms } from "./bkms-adapter.js";
import { fetchCanada } from "./canada-adapter.js";
import { sendTestReceipt } from "./receipt-mail.js";
const env=(k:string)=>Deno.env.get(k)||"";
const actions=new Set(["me","register","market","submit","owner_companies","legacy_sync","legacy_review","owner_intake","owner_jobs","approve_company","publish","reject","offer","my_jobs","notifications","read_notification","detail","select","approve_award","confirm","release","messages","send_message","owner_participants"]);
const uuid=/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
function reply(status:number,body:unknown,origin=""){return new Response(JSON.stringify(body),{status,headers:{"Content-Type":"application/json","Cache-Control":"no-store",...(origin?{"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Methods":"POST, OPTIONS","Access-Control-Allow-Headers":"authorization, apikey, content-type","Vary":"Origin"}:{})}})}
function serverKey(){try{const k=JSON.parse(env("SUPABASE_SECRET_KEYS")).default;if(typeof k==="string"&&k.startsWith("sb_secret_"))return k}catch{}return env("SUPABASE_SERVICE_ROLE_KEY")}
function publicKey(){try{const k=JSON.parse(env("SUPABASE_PUBLISHABLE_KEYS")).default;if(typeof k==="string"&&k.startsWith("sb_publishable_"))return k}catch{}return env("GW_V2_PUBLISHABLE_KEY")||env("SUPABASE_ANON_KEY")}
async function readJson(req:Request|Response,max=30000){const r=req.body?.getReader();if(!r)throw Error("BODY");const parts:Uint8Array[]=[];let n=0;while(true){const {done,value}=await r.read();if(done)break;n+=value.length;if(n>max){await r.cancel();throw Error("SIZE")}parts.push(value)}const bytes=new Uint8Array(n);let p=0;for(const x of parts){bytes.set(x,p);p+=x.length}return JSON.parse(new TextDecoder().decode(bytes))}
async function equalSecret(a:string,b:string){if(!b||a.length>512)return false;const hash=async(s:string)=>new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(s)));const [x,y]=await Promise.all([hash(a),hash(b)]);let z=0;for(let i=0;i<x.length;i++)z|=x[i]^y[i];return z===0}
async function rpc(name:string,body:unknown){const key=serverKey(),url=env("SUPABASE_URL");if(!key||!url)throw Error("CONFIG");const r=await fetch(url+"/rest/v1/rpc/"+name,{method:"POST",headers:{apikey:key,...(key.startsWith("sb_secret_")?{}:{Authorization:"Bearer "+key}),"Content-Type":"application/json"},body:JSON.stringify(body),signal:AbortSignal.timeout(15000)});if(!r.ok){console.error("GW V2 RPC",name,r.status);throw Error("RPC")}return await r.json()}
async function verifiedUser(req:Request){const key=publicKey(),token=req.headers.get("authorization")||"";if(!key||!/^Bearer [A-Za-z0-9_.-]+$/.test(token)||token.length>12000)return null;const r=await fetch(env("SUPABASE_URL")+"/auth/v1/user",{headers:{apikey:key,Authorization:token},signal:AbortSignal.timeout(10000)});if(!r.ok)return null;const user=await r.json();if(!uuid.test(user.id||"")||!user.email_confirmed_at||user.is_anonymous||typeof user.email!=="string")return null;return user}
async function importTed(startPage=1){
 const date=new Date().toISOString().slice(0,10).replaceAll("-","");
 let imported=0,skipped=0,pages=0;
 const maxPages=1;
 const pageSize=100;
 // Bounded pilot; no promise of exhaustive TED coverage. Stop on empty/short page.
 for(let page=startPage;page<startPage+maxPages;page++){
  const r=await fetch("https://api.ted.europa.eu/v3/notices/search",{method:"POST",headers:{"Content-Type":"application/json","Accept":"application/json"},body:JSON.stringify({query:"deadline-receipt-tender-date-lot >= "+date,fields:["publication-number","notice-title","buyer-country","classification-cpv","deadline-receipt-tender-date-lot","notice-identifier","notice-version","place-of-performance-city-lot","place-of-performance-country-lot","place-of-performance-city-proc","place-of-performance-country-proc"],scope:"ACTIVE",page,limit:pageSize}),signal:AbortSignal.timeout(15000),redirect:"error"});
  if(!r.ok)throw Error("TED upstream "+r.status);
  const data=await readJson(r,2000000),items=normalizeBatch(data);
  const result=await rpc("gw_v2_import_ted",{p_items:items});
  imported+=Number(result.imported||0);skipped+=Number(result.skipped||0);pages++;
  if(data.notices.length<pageSize)return {imported,skipped,pages,next_page:1};
 }
 return {imported,skipped,pages,next_page:startPage>=150?1:startPage+1};
}
Deno.serve(async(req)=>{
 const origin=req.headers.get("origin")||"";const allowed=["http://127.0.0.1:8765","https://gewerkora-staging.onrender.com","https://gewerkora.com","https://www.gewerkora.com"].includes(origin)?origin:"";
 if(env("SUPABASE_URL").replace(/\/$/,"")!=="https://oyyvkppkqtermfzqbbeb.supabase.co")return reply(503,{error:"WRONG_PROJECT"});
 if(req.method==="OPTIONS")return origin&&origin===allowed?new Response(null,{status:204,headers:{"Access-Control-Allow-Origin":origin,"Access-Control-Allow-Methods":"POST, OPTIONS","Access-Control-Allow-Headers":"authorization, apikey, content-type","Vary":"Origin"}}):reply(403,{error:"ORIGIN"});
 if(req.method!=="POST")return reply(405,{error:"METHOD"});
 try{
  // Worker route is authenticated with a distinct server-only secret.
  if(new URL(req.url).pathname.endsWith("/import-canada")){
    const secret=req.headers.get("x-gw-import-secret")||"";
    if(origin||!/^[a-f0-9]{64}$/.test(secret)||!(await rpc("gw_v32_canada_worker_ok",{p_secret:secret})))return reply(403,{error:"IMPORT_FORBIDDEN"});
    const result=await fetchCanada();
    const write=await rpc("gw_v32_import_canada",{p_items:result.items});
    return reply(200,{...write,rows:result.rows,eligible:result.items.length,stats:result.stats,diagnostics:result.diagnostics});
  }
  if(new URL(req.url).pathname.endsWith("/import-bkms")){
    const secret=req.headers.get("x-gw-import-secret")||"";
    if(origin||!/^[a-f0-9]{64}$/.test(secret)||!(await rpc("gw_v3_bkms_worker_ok",{p_secret:secret})))return reply(403,{error:"IMPORT_FORBIDDEN"});
    const day=new URL(req.url).searchParams.get("day")||new Date(Date.now()-86400000).toISOString().slice(0,10);
    if(!/^\d{4}-\d{2}-\d{2}$/.test(day)||Date.parse(day)<Date.now()-91*86400000||Date.parse(day)>Date.now())return reply(400,{error:"DAY"});
    const result=await fetchBkms(day);let imported=0,skipped=0;
    for(let i=0;i<result.items.length;i+=100){const b=await rpc("gw_v3_import_bkms",{p_items:result.items.slice(i,i+100)});imported+=Number(b.imported);skipped+=Number(b.skipped)}
    return reply(200,{imported,skipped,files:result.files,malformed:result.malformed,stats:result.stats,day});
  }
  if(new URL(req.url).pathname.endsWith("/import-ted")){
    const secret=req.headers.get("x-gw-import-secret")||"";
    if(origin||!/^[a-f0-9]{64}$/.test(secret)||!(await rpc("gw_v2_cloud_worker_ok",{p_secret:secret})))return reply(403,{error:"IMPORT_FORBIDDEN"});
    const p=Number(new URL(req.url).searchParams.get('page')||1); return reply(200,await importTed(Number.isInteger(p)&&p>=1&&p<=150?p:1));
  }
  if(!allowed||origin!==allowed)return reply(403,{error:"ORIGIN"});
  const input=await readJson(req);
  if(input?.action==="public_market")return reply(200,await rpc("gw_v2_public_jobs",{}),origin);
  if(input?.action==="centers")return reply(200,await rpc("gw_v32_centers",{}),origin);
  // Only the isolated, explicitly released non-binding intake is public.
  if(input?.action==="private_intake_status"||input?.action==="private_intake_submit"){
    if(!allowed||req.headers.has("authorization")||typeof input.data?.access!=="string"||! /^[a-f0-9]{64}$/.test(input.data.access))return reply(403,{error:"PRIVATE_ACCESS_REQUIRED"},origin);
    const submit=input.action==="private_intake_submit";
    const result=await rpc("gw_private_online_intake",{p_action:submit?"submit":"status",p_access:input.data.access,p_data:submit?input.data.payload||{}:{}});
    if(submit&&result?.pilot===true&&result?.guest===true&&uuid.test(result.id||"")){
      const state=result.replayed===false?await sendTestReceipt(result.id,rpc,env("RESEND_API_KEY")):"previous_attempt";
      return reply(200,{...result,receipt_state:state},origin);
    }
    return reply(200,result,origin);
  }
  if(input?.action==="pilot_intake_status")return reply(200,await rpc("gw_pilot_intake_public",{p_action:"status",p_data:{}}),origin);
  if(input?.action==="pilot_intake_submit"){
    if(!input.data||typeof input.data!=="object"||Array.isArray(input.data))return reply(400,{error:"INVALID_INPUT"},origin);
    const result=await rpc("gw_pilot_intake_public",{p_action:"submit",p_data:input.data});
    if(result?.pilot===true&&result?.guest===true&&result?.replayed!==true&&uuid.test(result.id||"")){
      const state=await sendTestReceipt(result.id,rpc,env("RESEND_API_KEY"),fetch,input.data.code);
      return reply(200,{...result,receipt_state:state},origin);
    }
    return reply(200,result,origin);
  }
  // Owner operations require the same live AAL2 session lease as ERP RPCs.
  // Identity and me are bootstrap-only: the login UI must discover the owner before MFA.
  const caller=req.headers.has("authorization")?await verifiedUser(req):null;
  const bootstrap=input?.action==="me"||(input?.action==="team"&&input.data?.op==="identity");
  if(caller&&!bootstrap){
    const identity=await rpc("gw_v37_team",{p_actor:caller.id,p_action:"identity",p_data:{}});
    if(identity?.owner===true){
      const lease=await fetch(env("SUPABASE_URL")+"/rest/v1/rpc/gw_owner_session_touch",{method:"POST",headers:{apikey:publicKey(),Authorization:req.headers.get("authorization")||"","Content-Type":"application/json"},body:"{}",signal:AbortSignal.timeout(10000)});
      if(!lease.ok||(await lease.json())?.unlocked!==true)return reply(403,{error:"OWNER_SESSION_REQUIRED"},origin);
    }
  }

  if(["account","subscribers","grant_test_basic","revoke_test_basic","searches","save_search","delete_search","tender_alerts","read_tender_alert"].includes(input?.action)){
    const user=caller;
    if(!user)return reply(401,{error:"AUTH_REQUIRED"},origin);
    if(!(await rpc("gw_v2_cloud_allowed",{p_actor:user.id})))return reply(403,{error:"TESTER_NOT_APPROVED"},origin);
    return reply(200,await rpc("gw_v32_account",{p_actor:user.id,p_action:input.action,p_data:input.data||{}}),origin);
  }
  if(["favorites","add_favorite","remove_favorite","alert_count","cockpit_summary","owner_premium","source_runs","quality","alert_preferences","set_alert_preferences"].includes(input?.action)){
    const user=caller;
    if(!user)return reply(401,{error:"AUTH_REQUIRED"},origin);
    if(!(await rpc("gw_v2_cloud_allowed",{p_actor:user.id})))return reply(403,{error:"TESTER_NOT_APPROVED"},origin);
    if(input.action==="cockpit_summary")return reply(200,await rpc("gw_v34_cockpit",{p_actor:user.id}),origin);
    if(input.action==="owner_premium")return reply(200,await rpc("gw_v34_owner_premium",{p_actor:user.id}),origin);
    if(input.action==="source_runs")return reply(200,await rpc("gw_v34_source_runs",{p_actor:user.id}),origin);
    if(input.action==="quality")return reply(200,await rpc("gw_v34_quality",{p_actor:user.id}),origin);
    if(["alert_preferences","set_alert_preferences"].includes(input.action))return reply(200,await rpc("gw_v34_alert_preferences",{p_actor:user.id,p_action:input.action,p_data:input.data||{}}),origin);
    return reply(200,await rpc("gw_v34_customer",{p_actor:user.id,p_action:input.action,p_data:input.data||{}}),origin);
  }
  if(input?.action==="catalog"){
    let actor=null;
    if(req.headers.has("authorization")){
      const user=caller;
      if(!user)return reply(401,{error:"AUTH_REQUIRED"},origin);
      if(!(await rpc("gw_v2_cloud_allowed",{p_actor:user.id})))return reply(403,{error:"TESTER_NOT_APPROVED"},origin);
      actor=user.id;
    }
    const d=input.data||{};
    const page=Number.isSafeInteger(d.page)?Math.max(1,Math.min(10000,d.page)):1;
    const filters=Object.fromEntries(["query","sector","cpv","country","city","radius","center_country","center_city"].map(k=>[k,String(d[k]??"").slice(0,100)]));
    return reply(200,await rpc("gw_v32_catalog",{p_actor:actor,p_page:page,p_filters:filters}),origin);
  }
  if(input?.action==="guest_intake"){
    const d=input.data||{};
    if(!["submit_guest","guest_status","contact","create_code","codes","revoke_code","contacts","close_contact","link_legacy"].includes(d.op))return reply(400,{error:"INVALID_INPUT"},origin);
    let actor=null;
    if(req.headers.has("authorization")){
      const user=caller;
      if(!user)return reply(401,{error:"AUTH_REQUIRED"},origin);
      if(!(await rpc("gw_v2_cloud_allowed",{p_actor:user.id})))return reply(403,{error:"TESTER_NOT_APPROVED"},origin);
      actor=user.id;
    }
    if(!actor&&!["submit_guest","guest_status","contact"].includes(d.op))return reply(401,{error:"AUTH_REQUIRED"},origin);
    const result=await rpc("gw_v311_intake",{p_actor:actor,p_action:d.op,p_data:d.payload||{}});
    // Only the newly committed code-free fictional request can trigger this one restricted email.
    if(!actor&&d.op==="submit_guest"&&d.payload?.public_test===true&&result?.test_only===true&&result?.replayed===false&&uuid.test(result.id||"")){
      await sendTestReceipt(result.id,rpc,env("RESEND_API_KEY"));
    }
    return reply(200,result,origin);
  }
  if(input?.action==="customer_portal"){
    const user=caller;
    if(!user)return reply(401,{error:"AUTH_REQUIRED"},origin);
    if(!(await rpc("gw_v2_cloud_allowed",{p_actor:user.id})))return reply(403,{error:"TESTER_NOT_APPROVED"},origin);
    const d=input.data||{};
    return reply(200,await rpc("gw_v310_customer",{p_actor:user.id,p_action:d.op,p_data:d.payload||{}}),origin);
  }
  if(input?.action==="checks"){
    const user=caller;
    if(!user)return reply(401,{error:"AUTH_REQUIRED"},origin);
    if(!(await rpc("gw_v2_cloud_allowed",{p_actor:user.id})))return reply(403,{error:"TESTER_NOT_APPROVED"},origin);
    const d=input.data||{};
    return reply(200,await rpc("gw_v39_checks",{p_actor:user.id,p_action:d.op,p_data:d.payload||{}}),origin);
  }
  if(input?.action==="research"){
    const user=caller;
    if(!user)return reply(401,{error:"AUTH_REQUIRED"},origin);
    const identity=await rpc("gw_v37_team",{p_actor:user.id,p_action:"identity",p_data:{}});
    if(!identity?.owner)return reply(403,{error:"OWNER_REQUIRED"},origin);
    const d=input.data||{};
    return reply(200,await rpc("gw_v38_research",{p_actor:user.id,p_action:d.op,p_data:d.payload||{}}),origin);
  }
  if(input?.action==="team"){
    const user=caller;
    if(!user)return reply(401,{error:"AUTH_REQUIRED"},origin);
    const d=input.data||{};
    const identity=await rpc("gw_v37_team",{p_actor:user.id,p_action:"identity",p_data:{}});
    if(d.op==="identity")return reply(200,identity,origin);
    if(!identity?.owner&&!identity?.staff_role)return reply(403,{error:"TEAM_REQUIRED"},origin);
    if(!identity?.owner&&!["my_tasks","start","submit"].includes(d.op))return reply(403,{error:"OWNER_REQUIRED"},origin);
    return reply(200,await rpc("gw_v37_team",{p_actor:user.id,p_action:d.op,p_data:d.payload||{}}),origin);
  }
  if(input?.action==="operations"){
    const user=caller;
    if(!user)return reply(401,{error:"AUTH_REQUIRED"},origin);
    if(!(await rpc("gw_v2_cloud_allowed",{p_actor:user.id})))return reply(403,{error:"TESTER_NOT_APPROVED"},origin);
    const me=await rpc("gw_v2_dispatch",{p_actor:user.id,p_action:"me",p_data:{}});
    if(!me?.owner)return reply(403,{error:"OWNER_REQUIRED"},origin);
    const d=input.data||{};
    return reply(200,await rpc("gw_v36_operations",{p_actor:user.id,p_action:d.op,p_data:d.payload||{}}),origin);
  }
  if(["restored_test_request","track_test_request","owner_request_details"].includes(input?.action)){
    const user=caller;
    if(!user)return reply(401,{error:"AUTH_REQUIRED"},origin);
    if(!(await rpc("gw_v2_cloud_allowed",{p_actor:user.id})))return reply(403,{error:"TESTER_NOT_APPROVED"},origin);
    if(input.action==="owner_request_details")return reply(200,await rpc("gw_v35_owner_request_details",{p_actor:user.id}),origin);
    if(input.action==="track_test_request")return reply(200,await rpc("gw_v35_track_request",{p_actor:user.id,p_id:input.data?.id}),origin);
    return reply(200,await rpc("gw_v35_test_request",{p_actor:user.id,p_email:user.email,p_data:input.data||{}}),origin);
  }
  if(input?.action==="premium_request"){
    const user=caller;
    if(!user)return reply(401,{error:"AUTH_REQUIRED"},origin);
    if(!(await rpc("gw_v2_cloud_allowed",{p_actor:user.id})))return reply(403,{error:"TESTER_NOT_APPROVED"},origin);
    const d=input.data||{};
    return reply(200,await rpc("gw_v3_premium_request",{p_actor:user.id,p_kind:d.kind,p_title:d.title,p_sector:d.sector,p_region:d.region,p_description:d.description,p_budget:d.budget_cents,p_name:d.name,p_email:user.email}),origin);
  }
  if(input?.action==="basic_price"){
    const user=caller;
    if(!user)return reply(401,{error:"AUTH_REQUIRED"},origin);
    if(!(await rpc("gw_v2_cloud_allowed",{p_actor:user.id})))return reply(403,{error:"TESTER_NOT_APPROVED"},origin);
    return reply(200,await rpc("gw_v3_set_price",{p_actor:user.id,p_price:input.data?.price_cents}),origin);
  }
  const user=caller;
  if(!user)return reply(401,{error:"AUTH_REQUIRED"},origin);
  if(!(await rpc("gw_v2_cloud_allowed",{p_actor:user.id})))return reply(403,{error:"TESTER_NOT_APPROVED"},origin);
  if(!input||typeof input!=="object"||!actions.has(input.action)||!input.data||typeof input.data!=="object"||Array.isArray(input.data))return reply(400,{error:"INVALID_INPUT"},origin);
  const data={...input.data};
  if(input.action==="legacy_sync"||input.action==="legacy_review"){
    const me=await rpc("gw_v2_dispatch",{p_actor:user.id,p_action:"me",p_data:{}});
    if(!me?.owner)return reply(403,{error:"OWNER_REQUIRED"},origin);
    const result=input.action==="legacy_sync"?await rpc("gw_v2_sync_legacy",{}):await rpc("gw_v2_review_legacy",{p_actor:user.id,p_job:data.id,p_title:data.title,p_sector:data.sector,p_region:data.region,p_description:data.description,p_budget:data.budget_cents??null});
    return reply(200,result,origin);
  }
  if(input.action==="register")data.email=user.email; // verified email only
  // Identity and authorization never come from the client. SQL verifies roles and relationships.
  const result=await rpc("gw_v2_dispatch",{p_actor:user.id,p_action:input.action,p_data:data});
  return reply(200,result,origin);
 }catch(e){console.error("GW V2 request failed",e instanceof Error?e.message:"unknown");return reply(400,{error:"REQUEST_FAILED"},origin===allowed?origin:"")}
});
