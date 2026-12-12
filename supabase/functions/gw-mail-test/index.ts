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

Deno.serve(async (req: Request) => {
  if (env("SUPABASE_URL").replace(/\/$/, "") !== PROJECT)
    return response(503, { error: "WRONG_PROJECT" });
  if (req.method !== "POST") return response(405, { error: "METHOD" });
  try {
    if (!await authorized(req)) return response(403, { error: "FORBIDDEN" });
    const key = env("RESEND_API_KEY");
    if (!key) return response(503, {error:"RESEND_NOT_CONFIGURED"});
    // A fixed simulator recipient and constant payload limit accidental sends and abuse.
    // No personal information or order data is transmitted.
    const day = new Date().toISOString().slice(0,10);
    const result = await fetch("https://api.resend.com/emails", {
      method:"POST", headers:{
        Authorization:"Bearer "+key,
        "Content-Type":"application/json",
        "Idempotency-Key":"gewerkora-staging-smoke-v1/"+day
      },
      body:JSON.stringify({
        from:"Gewerkora <noreply@mail.gewerkora.com>",
        to:["delivered@resend.dev"],
        subject:"Gewerkora – Test des E-Mail-Versands",
        text:"Dies ist eine technische Testnachricht von Gewerkora. Es werden keine Kundendaten verarbeitet.",
        html:"<!doctype html><html lang=\"de\"><body style=\"font-family:Arial,sans-serif;color:#142332\"><h1>Gewerkora</h1><h2>E-Mail-Versand: Test</h2><p>Dies ist eine technische Testnachricht aus der Testumgebung. Es werden keine Kundendaten verarbeitet.</p></body></html>"
      }), signal:AbortSignal.timeout(12000), redirect:"error"
    });
    if (!result.ok) {
      // Do not expose provider response bodies or credentials.
      console.warn("GW mail simulator provider status",result.status);
      return response(502,{error:"RESEND_REJECTED",provider_status:result.status});
    }
    const data = await result.json();
    if (typeof data.id !== "string" || !data.id)
      return response(502,{error:"RESEND_INVALID_RESPONSE"});
    return response(200,{ok:true,mode:"simulator",provider_id:data.id});
  } catch {
    return response(502,{error:"MAIL_TEST_FAILED"});
  }
});
