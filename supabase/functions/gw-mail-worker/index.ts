// Gewerkora staging only. No real recipient, no client-supplied message.
// Test delivery via Resend's simulator. Existing auth and application routes unchanged.
const PROJECT = "https://oyyvkppkqtermfzqbbeb.supabase.co";
const env = (name: string) => Deno.env.get(name) || "";
const response = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: {
    "Content-Type": "application/json", "Cache-Control": "no-store"
  } });

async function equalSecret(a: string, b: string) {
  if (!a || !b || a.length > 12000) return false;
  const digest = async (s: string) =>
    new Uint8Array(await crypto.subtle.digest("SHA-256", new TextEncoder().encode(s)));
  const [x,y] = await Promise.all([digest(a), digest(b)]);
  let diff = 0;
  for (let i=0;i<x.length;i++) diff |= x[i]^y[i];
  return diff === 0;
}

function configuredKey(name: string, prefix: string) {
  try {
    const key = JSON.parse(env(name)).default;
    return typeof key === "string" && key.startsWith(prefix) ? key : "";
  } catch { return ""; }
}

async function authorized(req: Request): Promise<boolean> {
  const bearer = req.headers.get("authorization") || "";
  const token = bearer.startsWith("Bearer ") ? bearer.slice(7) : "";
  const apiKey = req.headers.get("apikey") || "";
  const secret = configuredKey("SUPABASE_SECRET_KEYS", "sb_secret_");
  const legacy = env("SUPABASE_SERVICE_ROLE_KEY");
  // Dashboard/service calls may use either the new secret key or legacy service-role JWT.
  if (await equalSecret(apiKey, secret) || await equalSecret(token, secret) ||
      await equalSecret(token, legacy) || await equalSecret(apiKey, legacy)) return true;
  if (!/^Bearer [A-Za-z0-9_.-]+$/.test(bearer) || bearer.length > 12000) return false;
  const pub = configuredKey("SUPABASE_PUBLISHABLE_KEYS", "sb_publishable_") ||
    env("GW_V2_PUBLISHABLE_KEY") || env("SUPABASE_ANON_KEY");
  if (!pub || !(secret || legacy)) return false;
  const auth = await fetch(PROJECT + "/auth/v1/user", {
    headers: { apikey: pub, Authorization: bearer }, signal: AbortSignal.timeout(8000)
  });
  if (!auth.ok) return false;
  const user = await auth.json();
  if (!/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(user.id || "") ||
      !user.email_confirmed_at || user.is_anonymous) return false;
  const serverKey = secret || legacy;
  const identity = await fetch(PROJECT + "/rest/v1/rpc/gw_v37_team", {
    method: "POST",
    headers: { apikey: serverKey, ...(secret ? {} : { Authorization: "Bearer " + legacy }),
      "Content-Type": "application/json" },
    body: JSON.stringify({p_actor:user.id,p_action:"identity",p_data:{}}),
    signal: AbortSignal.timeout(8000)
  });
  return identity.ok && (await identity.json()).owner === true;
}


type EventKind = keyof typeof templates;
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
,
 status_changed: {"subject":"Gewerkora – Aktualisierung Ihres Auftrags","heading":"Der Auftragsstatus wurde aktualisiert.","body":"In Ihrem Gewerkora-Konto finden Sie den aktuellen Stand. Bitte melden Sie sich an, um die Änderungen einzusehen. Eine Statusänderung allein ist keine neue Beauftragung."},
 internal_sos: {"subject":"Gewerkora – interne SOS-Meldung","heading":"Neue SOS-Anfrage zur Prüfung","body":"Bitte prüfen Sie den neuen dringenden Vorgang im geschützten Arbeitscockpit. Diese Meldung ersetzt keine Notfallversorgung."},
 internal_request: {"subject":"Gewerkora – neue Kundenanfrage","heading":"Neue Vermittlungsanfrage eingegangen","body":"Bitte öffnen Sie das geschützte Arbeitscockpit, prüfen Sie den Vorgang und koordinieren Sie die nächsten Schritte."},
 tender_alert: {"subject":"Gewerkora – neue passende Ausschreibung","heading":"Eine Ausschreibung passt zu Ihrer gespeicherten Suche.","body":"Details und Teilnahmebedingungen finden Sie nach der Anmeldung im Ausschreibungsbereich. Diese Information ist keine Auftragszusage."},
 customer_message: {"subject":"Gewerkora – neue Nachricht zu Ihrer Anfrage","heading":"Sie haben eine neue Nachricht.","body":"Bitte melden Sie sich bei Gewerkora an, um die Nachricht in Ihrem Kundenbereich zu lesen."},
 internal_message: {"subject":"Gewerkora – interne Nachrichtenmeldung","heading":"Neue Nachricht zur Bearbeitung","body":"Bitte prüfen Sie die Nachricht im geschützten Arbeitscockpit. Der Nachrichteninhalt wird aus Datenschutzgründen nicht per E-Mail übertragen."},
 company_message: {"subject":"Gewerkora – neue Nachricht im Fachbetriebsbereich","heading":"Eine neue Nachricht ist verfügbar.","body":"Bitte melden Sie sich an, um Ihre Nachrichten einzusehen. Inhalte werden aus Datenschutzgründen nicht per E-Mail übertragen."}
,
 mediation_confirmed: {"subject":"Gewerkora – Vermittlung bestätigt","heading":"Die Vermittlung wurde bestätigt.","body":"Die Beauftragung wurde von beiden Seiten bestätigt. Den aktuellen Stand und die weiteren Schritte finden Sie in Ihrem Gewerkora-Konto. Die Ausführung der Arbeiten ist damit noch nicht bestätigt."},
 offer_received: {"subject":"Gewerkora – neues Angebot eingegangen","heading":"Ein neues Angebot liegt vor.","body":"Bitte melden Sie sich bei Gewerkora an, um das Angebot zu prüfen. Der Eingang eines Angebots stellt noch keine Annahme oder Beauftragung dar."},
 case_completed: {"subject":"Gewerkora – Vermittlungsvorgang abgeschlossen","heading":"Ihr Vermittlungsvorgang wurde abgeschlossen.","body":"Der Vermittlungsvorgang wurde in Gewerkora als abgeschlossen markiert. Dies ist keine Bestätigung der Ausführung oder Abnahme von Handwerksleistungen."},
 invoice_issued: {"subject":"Gewerkora – Ihre Rechnung liegt vor","heading":"Eine Rechnung steht bereit.","body":"Bitte melden Sie sich in Ihrem Gewerkora-Konto an, um Ihre Rechnung und die zugehörigen Angaben einzusehen. Diese Nachricht ersetzt keine Rechnung."},
 payment_confirmed: {"subject":"Gewerkora – Zahlungseingang bestätigt","heading":"Ihre Zahlung wurde bestätigt.","body":"Der Zahlungseingang für die Gewerkora-Vermittlungsgebühr wurde bestätigt. Die zugehörigen Informationen finden Sie in Ihrem Konto. Dies ist keine Bestätigung einer Zahlung an den ausführenden Fachbetrieb."}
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

// Resolve only verified account addresses; never send them to Resend in staging.
const teamRoutes: Record<string,string> = {team_sos:"sos@gewerkora.com",team_intake:"vermittlung@gewerkora.com",team_support:"support@gewerkora.com"};
async function verifiedAddress(id: unknown): Promise<string|null> {
 if(typeof id!=="string"||! /^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/i.test(id))return null;
 const secret=configuredKey("SUPABASE_SECRET_KEYS","sb_secret_"),legacy=env("SUPABASE_SERVICE_ROLE_KEY"),key=secret||legacy;
 if(!key)throw Error("SERVER_CONFIG");
 const r=await fetch(PROJECT+"/auth/v1/admin/users/"+id,{headers:{apikey:key,...(secret?{}:{Authorization:"Bearer "+legacy})},signal:AbortSignal.timeout(8000),redirect:"error",cache:"no-store"});
 if(!r.ok)return null;
 const u=await r.json();
 if(u.id!==id||!u.email_confirmed_at||u.is_anonymous||u.deleted_at||(u.banned_until&&Date.parse(u.banned_until)>Date.now())||typeof u.email!=="string"||u.email.length>254||! /^[^\s@<>(),;:\\"\[\]]+@[^\s@<>(),;:\\"\[\]]+\.[^\s@<>(),;:\\"\[\]]+$/.test(u.email))return null;
 return u.email.trim().toLowerCase();
}
async function resolveRoute(id: string) {
 const route=await rpc("gw_mail_route",{p_id:id});
 if(route?.status==="fixture")return {status:"fixture",roles:[]};
 if(route?.status!=="resolved"||!Array.isArray(route.targets)||route.targets.length<1||route.targets.length>2)return {status:"blocked",roles:[]};
 const roles:string[]=[],addresses=new Set<string>();
 for(const t of route.targets){
  if(typeof t?.role!=="string")return {status:"blocked",roles:[]};
  const internal=Object.hasOwn(teamRoutes,t.role);
  if(!internal&&!["buyer","supplier","tender_subscriber"].includes(t.role))return {status:"blocked",roles:[]};
  const address=internal?teamRoutes[t.role]:await verifiedAddress(t.user_id);
  if(!address||addresses.has(address)||roles.includes(t.role))return {status:"blocked",roles:[]};
  addresses.add(address);roles.push(t.role);
 }
 return {status:"resolved",roles};
}

Deno.serve(async(req:Request)=>{
 if(env("SUPABASE_URL").replace(/\/$/,"")!==PROJECT)return response(503,{error:"WRONG_PROJECT"});
 if(req.method!=="POST")return response(405,{error:"METHOD"});
 try{
  const schedulerToken=req.headers.get("x-gw-mail-scheduler")||"";
  const allowed=schedulerToken ? (/^[0-9a-f]{64}$/.test(schedulerToken)&&await rpc("gw_mail_scheduler_ok",{p_token:schedulerToken})===true) : await authorized(req);
  if(!allowed)return response(403,{error:"FORBIDDEN"});
  const key=env("RESEND_API_KEY");
  if(!key)return response(503,{error:"RESEND_NOT_CONFIGURED"});
  const item=await rpc("gw_mail_claim",{});
  if(item===null)return response(200,{ok:true,mode:"simulator",state:"empty"});
  if(!/^[a-f0-9-]{36}$/i.test(item.id)||!Object.hasOwn(templates,item.event_kind))return response(500,{error:"INVALID_QUEUE_ITEM"});
  const id=item.id as string;
  // Invoices must be sent only through a separate owner-confirmed workflow.
  if(item.event_kind==="invoice_issued"){
   if(await rpc("gw_mail_record_route",{p_id:id,p_status:"blocked",p_roles:[]})!==true)return response(502,{error:"ROUTE_NOT_RECORDED"});
   return response(200,{ok:true,mode:"simulator",state:"blocked",error:"INVOICE_REQUIRES_OWNER_MANUAL_SEND"});
  }
  const route=await resolveRoute(id);
  if(await rpc("gw_mail_record_route",{p_id:id,p_status:route.status,p_roles:route.roles})!==true)return response(502,{error:"ROUTE_NOT_RECORDED"});
  if(route.status==="blocked")return response(200,{ok:true,mode:"simulator",state:"blocked",event_kind:item.event_kind});

  let providerId:string|null=null,providerStatus:number|null=null,errorCode:string|null=null;
  try{
   const r=await fetch("https://api.resend.com/emails",{
    method:"POST",headers:{Authorization:"Bearer "+key,"Content-Type":"application/json","Idempotency-Key":"gw-staging-mail-v1/"+id},
    body:JSON.stringify(render(item.event_kind as EventKind)),signal:AbortSignal.timeout(12000),redirect:"error"
   });
   providerStatus=r.status;
   if(!r.ok)errorCode="PROVIDER_REJECTED";
   else {
    const data=await r.json();
    if(typeof data.id==="string"&&data.id.length>0&&data.id.length<=100)providerId=data.id;
    else errorCode="INVALID_RESPONSE";
   }
  }catch{errorCode="UNCERTAIN";}
  try{
   const recorded=await rpc("gw_mail_finish",{p_id:id,p_provider_id:providerId,p_provider_status:providerStatus,p_error_code:errorCode});
   if(recorded!==true)throw Error("NOT_RECORDED");
  }catch{return response(502,{error:"OUTCOME_NOT_RECORDED",state:"processing",mode:"simulator"});}
  return response(providerId?200:502,{ok:!!providerId,mode:"simulator",event_kind:item.event_kind,state:providerId?"accepted":"failed",provider_id:providerId,provider_status:providerStatus,error:errorCode});
 }catch{return response(502,{error:"MAIL_WORKER_FAILED"});}
});
