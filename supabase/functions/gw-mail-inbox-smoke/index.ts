// One-time mailbox delivery test; fixed recipient, no customer data.
const PROJECT = "https://oyyvkppkqtermfzqbbeb.supabase.co";
const env = (name: string) => Deno.env.get(name) || "";
const response = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: {
    "Content-Type": "application/json", "Cache-Control": "no-store"
  } });

function configuredKey(name: string, prefix: string) {
  try {
    const key = JSON.parse(env(name)).default;
    return typeof key === "string" && key.startsWith(prefix) ? key : "";
  } catch { return ""; }
}

async function rpc(name: string, args: Record<string,unknown>) {
 const secret=configuredKey("SUPABASE_SECRET_KEYS","sb_secret_");
 const legacy=env("SUPABASE_SERVICE_ROLE_KEY");
 const key=secret||legacy;
 if(!key)throw Error("SERVER_CONFIG");
 const r=await fetch(PROJECT+"/rest/v1/rpc/"+name,{
  method:"POST",headers:{apikey:key,...(secret?{}:{Authorization:"Bearer "+legacy}),"Content-Type":"application/json"},
  body:JSON.stringify(args),signal:AbortSignal.timeout(8000),redirect:"error"
 });
 if(!r.ok)throw Error("RPC_FAILED");
 return await r.json();
}

Deno.serve(async(req:Request)=>{
 if(env("SUPABASE_URL").replace(/\/$/,"")!==PROJECT)return response(503,{error:"WRONG_PROJECT"});
 if(req.method!=="POST")return response(405,{error:"METHOD"});
 try{
 const token=req.headers.get("x-gw-mail-scheduler")||"";
 if(!/^[0-9a-f]{64}$/.test(token)||await rpc("gw_mail_scheduler_ok",{p_token:token})!==true)return response(403,{error:"FORBIDDEN"});
 const key=env("RESEND_API_KEY");
 if(!key)return response(503,{error:"RESEND_NOT_CONFIGURED"});
 if(await rpc("gw_mail_inbox_smoke_claim",{})!==true)return response(409,{error:"ALREADY_CLAIMED"});
 let status:number|null=null,id:string|null=null;
 try{
 const r=await fetch("https://api.resend.com/emails",{
 method:"POST",headers:{Authorization:"Bearer "+key,"Content-Type":"application/json","Idempotency-Key":"gewerkora-inbox-smoke-v1"},
 body:JSON.stringify({from:"Gewerkora | Benachrichtigungen <noreply@mail.gewerkora.com>",to:["info@gewerkora.com"],reply_to:"support@gewerkora.com",subject:"[TEST] Gewerkora – E-Mail-Zustellung erfolgreich gestartet",text:"Hallo Gewerkora-Team,\n\ndies ist eine einmalige interne Testnachricht aus Supabase über Resend. Wenn diese Nachricht in Zoho ankommt, funktioniert die Zustellung an das Geschäftspostfach.\n\nEs wurden keine Kundendaten verarbeitet.\n\nIhr Gewerkora-Team"}),
 signal:AbortSignal.timeout(12000),redirect:"error"});
 status=r.status;
 if(r.ok){const d=await r.json();if(typeof d.id==="string"&&d.id.length>0&&d.id.length<=100)id=d.id;}
 }catch{/* ambiguous delivery; never retry automatically */}
 const recorded=await rpc("gw_mail_inbox_smoke_finish",{p_status:status,p_id:id});
 return response(id&&recorded===true?200:502,{accepted:!!id,provider_status:status,recorded:recorded===true});
 }catch{return response(502,{error:"SMOKE_FAILED"});}
});