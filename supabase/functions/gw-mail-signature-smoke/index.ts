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

type EventKind = "request_received" | "sos_received";
const templates = {
 request_received: {
  subject: "Gewerkora – Ihre Anfrage ist eingegangen",
  heading: "Vielen Dank für Ihre Anfrage!",
  body: "Wir haben Ihre Anfrage erhalten und prüfen sie. Sobald es Neuigkeiten gibt, informieren wir Sie. Eine Vermittlung oder Beauftragung ist damit noch nicht bestätigt."
 },
 sos_received: {
  subject: "Gewerkora – Ihre SOS-Anfrage ist eingegangen",
  heading: "Ihre dringende Anfrage ist eingegangen.",
  body: "Wir prüfen Ihre SOS-Anfrage. Eine sofortige Bearbeitung oder Vermittlung ist nicht garantiert. Bei akuter Gefahr wenden Sie sich bitte an die zuständigen Notdienste."
 }
} as const;
function render(kind: EventKind) {
 const t=templates[kind];
 return {
  from: "Gewerkora | Benachrichtigungen <noreply@mail.gewerkora.com>",
  reply_to: "support@gewerkora.com",
  to: ["delivered@resend.dev"],
  subject: "[TEST] "+t.subject,
  text: "GEWERKORA\n\n"+t.heading+"\n\n"+t.body+"\n\nMit freundlichen Grüßen\nIhr Gewerkora-Team\n\nGEWERKORA\nPersönliche Fachbetriebsvermittlung\nBau · Handwerk · Gewerbe\nE-Mail: info@gewerkora.com\nWeb: https://gewerkora.com\n\nWir verbinden Auftraggeber mit passenden Fachbetrieben.\n\nNur Testumgebung – keine echte Kundenkommunikation.",
  html: '<!doctype html><html lang="de"><body style="margin:0;background:#f2f5f7;font-family:Arial,sans-serif;color:#142332"><table role="presentation" width="100%" cellpadding="0" cellspacing="0"><tr><td align="center" style="padding:24px"><table role="presentation" width="100%" style="max-width:560px;background:white;border-radius:12px;overflow:hidden" cellpadding="0" cellspacing="0"><tr><td style="padding:24px;background:#142332;color:white;font-size:24px;font-weight:bold">GEWERKORA</td></tr><tr><td style="padding:28px"><p style="font-size:12px;color:#526373">TESTUMGEBUNG</p><h1 style="font-size:24px;line-height:1.3">'+t.heading+'</h1><p style="font-size:16px;line-height:1.6">'+t.body+'</p><p style="margin-top:24px">Mit freundlichen Grüßen<br><strong>Ihr Gewerkora-Team</strong></p><div style="border-top:2px solid #142332;padding-top:16px;margin-top:22px"><strong style="font-size:22px;color:#142332">GEWERKORA</strong><br><span style="font-size:14px">Persönliche Fachbetriebsvermittlung</span><br><span style="font-size:12px;color:#526373">Bau · Handwerk · Gewerbe</span><p style="font-size:14px;line-height:1.6">E-Mail: <a style="color:#142332" href="mailto:info@gewerkora.com">info@gewerkora.com</a><br>Web: <a style="color:#142332" href="https://gewerkora.com">gewerkora.com</a></p><p style="font-size:13px;font-style:italic;color:#526373">Wir verbinden Auftraggeber mit passenden Fachbetrieben.</p></div></td></tr><tr><td style="padding:18px 28px;background:#e8eef2;font-size:12px;color:#405263">Nur Testumgebung – keine echte Kundenkommunikation.</td></tr></table></td></tr></table></body></html>'
 };
}

Deno.serve(async(req:Request)=>{
 if(env("SUPABASE_URL").replace(/\/$/,"")!==PROJECT)return response(503,{error:"WRONG_PROJECT"});
 if(req.method!=="POST")return response(405,{error:"METHOD"});
 try{
 const token=req.headers.get("x-gw-mail-scheduler")||"";
 if(!/^[0-9a-f]{64}$/.test(token)||await rpc("gw_mail_scheduler_ok",{p_token:token})!==true)return response(403,{error:"FORBIDDEN"});
 const key=env("RESEND_API_KEY");
 if(!key)return response(503,{error:"RESEND_NOT_CONFIGURED"});
 if(await rpc("gw_mail_signature_smoke_claim",{})!==true)return response(409,{error:"ALREADY_CLAIMED"});
 let status:number|null=null,id:string|null=null;
 try{
 const r=await fetch("https://api.resend.com/emails",{
 method:"POST",headers:{Authorization:"Bearer "+key,"Content-Type":"application/json","Idempotency-Key":"gewerkora-signature-smoke-v1"},
 body:JSON.stringify({...render("request_received"),to:["info@gewerkora.com"],subject:"[TEST] Gewerkora – neue E-Mail-Signatur"}),
 signal:AbortSignal.timeout(12000),redirect:"error"});
 status=r.status;
 if(r.ok){const d=await r.json();if(typeof d.id==="string"&&d.id.length>0&&d.id.length<=100)id=d.id;}
 }catch{/* ambiguous delivery; never retry automatically */}
 const recorded=await rpc("gw_mail_signature_smoke_finish",{p_status:status,p_id:id});
 return response(id&&recorded===true?200:502,{accepted:!!id,provider_status:status,recorded:recorded===true});
 }catch{return response(502,{error:"SMOKE_FAILED"});}
});