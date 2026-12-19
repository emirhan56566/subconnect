// Isolated Gewerkora staging. Auth credentials stay inside this Edge Function.
const project = 'https://oyyvkppkqtermfzqbbeb.supabase.co';
const origin = 'https://gewerkora-staging.onrender.com';
const callback = origin + '/account-password.html';
const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const emailPattern = /^[^\s@<>]+@[^\s@<>]+\.[^\s@<>]+$/;
const email = v => typeof v === 'string' && v.length <= 254 && emailPattern.test(v) && !/[\x00-\x1f\x7f]/.test(v);
const bearer = v => typeof v === 'string' && v.length <= 12000 && /^Bearer [A-Za-z0-9_.-]+$/.test(v);
function key(env, modern, fallback, prefix) {
  try { const k = JSON.parse(env(modern)).default; if (typeof k === 'string' && k.startsWith(prefix)) return k; } catch {}
  return env(fallback) || '';
}
function headers(k, authorization = '') {
  return { apikey: k, ...(authorization ? {Authorization: authorization} : {}), 'Content-Type': 'application/json' };
}
function response(status, data, allowed = false) {
  return new Response(JSON.stringify(data), {status, headers: {'Content-Type':'application/json','Cache-Control':'no-store','X-Content-Type-Options':'nosniff',...(allowed ? {'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Headers':'authorization, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS','Vary':'Origin'} : {})}});
}
const safeUser = (u, actor) => ({id:u.id,email:u.email,confirmed:!!u.email_confirmed_at,created_at:u.created_at || null,banned:!!u.banned_until && Date.parse(u.banned_until)>Date.now(),own:u.id===actor});
function validUser(u) {return u && uuid.test(u.id||'') && email(u.email) && !u.is_anonymous;}
export function makeHandler({env, request = fetch}) {
  const read = async (path, method, h, body) => request(project+path, {method,headers:h,...(body===undefined?{}:{body:JSON.stringify(body)}),redirect:'error',cache:'no-store',signal:AbortSignal.timeout(12000)});
  return async req => {
    if(req.headers.get('origin')!==origin) return response(403,{error:'ORIGIN'});
    if(req.method==='OPTIONS') return new Response(null,{status:204,headers:{'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Headers':'authorization, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS','Vary':'Origin'}});
    if(req.method!=='POST'||(env('SUPABASE_URL')||'').replace(/\/$/,'')!==project) return response(403,{error:'STAGING_ONLY'},true);
    const pub=key(env,'SUPABASE_PUBLISHABLE_KEYS','SUPABASE_ANON_KEY','sb_publishable_');
    const secret=key(env,'SUPABASE_SECRET_KEYS','SUPABASE_SERVICE_ROLE_KEY','sb_secret_');
    const authorization=req.headers.get('authorization');
    if(!pub||!secret||!bearer(authorization)) return response(403,{error:'OWNER_REQUIRED'},true);
    try {
      const actorResponse=await read('/auth/v1/user','GET',headers(pub,authorization));
      if(!actorResponse.ok) return response(403,{error:'OWNER_REQUIRED'},true);
      const actor=await actorResponse.json();
      if(!validUser(actor)||!actor.email_confirmed_at) return response(403,{error:'OWNER_REQUIRED'},true);
      // Same server-side check as existing ERP: confirmed singleton owner, current session, MFA and lease.
      const lease=await read('/rest/v1/rpc/gw_owner_session_touch','POST',headers(pub,authorization),{});
      if(!lease.ok||(await lease.json()).unlocked!==true) return response(403,{error:'OWNER_REQUIRED'},true);
      const raw=await req.text();
      if(raw.length>1024) return response(413,{error:'SIZE'},true);
      let d;try {d=JSON.parse(raw);} catch {return response(400,{error:'INPUT'},true);}
      if(!d||typeof d!=='object'||Array.isArray(d)) return response(400,{error:'INPUT'},true);
      const keys=Object.keys(d).sort().join(',');
      const admin=headers(secret,secret.startsWith('sb_secret_')?'':'Bearer '+secret);
      const enabled=env('GW_ADMIN_AUTH_MAIL_ENABLED')==='true';
      if(d.action==='list'&&keys==='action,page'&&Number.isInteger(d.page)&&d.page>=1&&d.page<=10000) {
        const r=await read('/auth/v1/admin/users?page='+d.page+'&per_page=50','GET',admin);
        if(!r.ok) return response(502,{error:'AUTH_UNAVAILABLE'},true);
        const result=await r.json();if(!Array.isArray(result.users)) return response(502,{error:'AUTH_UNAVAILABLE'},true);
        return response(200,{users:result.users.filter(validUser).map(u=>safeUser(u,actor.id)),has_more:result.users.length===50,mail_enabled:enabled},true);
      }
      if(d.action==='invite'&&keys==='action,confirmed,email'&&d.confirmed===true&&email(d.email)) {
        if(!enabled) return response(403,{error:'MAIL_DISABLED'},true);
        if(d.email.toLowerCase()===actor.email.toLowerCase()) return response(400,{error:'OWNER_PROTECTED'},true);
        const r=await read('/auth/v1/invite?redirect_to='+encodeURIComponent(callback),'POST',admin,{email:d.email.trim().toLowerCase()});
        if(!r.ok) return response(r.status===429?429:r.status===422?409:502,{error:r.status===429?'RATE_LIMIT':r.status===422?'INVITE_CONFLICT':'MAIL_UNAVAILABLE'},true);
        // Provider accepted request; do not expose credentials, invite tokens or assert delivery.
        return response(200,{accepted:true,action:'invite'},true);
      }
      if(d.action==='reset'&&keys==='action,confirmed,user_id'&&d.confirmed===true&&typeof d.user_id==='string'&&uuid.test(d.user_id)) {
        if(!enabled) return response(403,{error:'MAIL_DISABLED'},true);
        if(d.user_id.toLowerCase()===actor.id.toLowerCase()) return response(400,{error:'OWNER_PROTECTED'},true);
        const target=await read('/auth/v1/admin/users/'+d.user_id,'GET',admin);
        if(!target.ok) return response(404,{error:'USER_NOT_FOUND'},true);
        const u=await target.json();
        if(!validUser(u)||u.id.toLowerCase()!==d.user_id.toLowerCase()||!u.email_confirmed_at||safeUser(u,actor.id).banned) return response(400,{error:'USER_NOT_ELIGIBLE'},true);
        // Only the confirmed stored address, never an address supplied by the reset form.
        const r=await read('/auth/v1/recover?redirect_to='+encodeURIComponent(callback),'POST',headers(pub),{email:u.email});
        if(!r.ok) return response(r.status===429?429:502,{error:r.status===429?'RATE_LIMIT':'MAIL_UNAVAILABLE'},true);
        return response(200,{accepted:true,action:'reset'},true);
      }
      return response(400,{error:'INPUT'},true);
    } catch {return response(502,{error:'AUTH_UNAVAILABLE'},true);}
  };
}
