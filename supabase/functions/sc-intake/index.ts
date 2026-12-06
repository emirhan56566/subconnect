// Deploy as sc-intake with verify_jwt=false. CAPTCHA is verified on the server.
const origin='https://emirhan56566.github.io';
const cors={'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Methods':'POST, OPTIONS','Access-Control-Allow-Headers':'apikey, content-type','Vary':'Origin'};
function reply(status:number,body:unknown){return new Response(JSON.stringify(body),{status,headers:{...cors,'Content-Type':'application/json','Cache-Control':'no-store'}})}
Deno.serve(async(req)=>{
 if(req.headers.get('origin')!==origin)return reply(403,{error:'Zugriff nicht erlaubt.'});
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
 if(req.method!=='POST')return reply(405,{error:'Methode nicht erlaubt.'});
 try{
  const reader=req.body?.getReader();if(!reader)return reply(400,{error:'Anfrage fehlt.'});
  const chunks:Uint8Array[]=[];let size=0;
  while(true){const {done,value}=await reader.read();if(done)break;size+=value.length;if(size>30000){await reader.cancel();return reply(413,{error:'Anfrage zu groß.'})}chunks.push(value)}
  const data=new Uint8Array(size);let offset=0;for(const c of chunks){data.set(c,offset);offset+=c.length}
  const {kind,payload,captcha}=JSON.parse(new TextDecoder().decode(data));
  if(!['project','sos','contact'].includes(kind)||!payload||typeof payload!=='object'||Array.isArray(payload)||typeof captcha!=='string'||captcha.length<1||captcha.length>2048)return reply(400,{error:'Ungültige Anfrage.'});
  const secret=Deno.env.get('TURNSTILE_SECRET_KEY'),url=Deno.env.get('SUPABASE_URL');
  let service='';
  try{const keys=JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS')||'{}');if(typeof keys.default==='string'&&keys.default.startsWith('sb_secret_'))service=keys.default}catch{}
  if(!service)service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')||'';
  if(!secret||!url||!service)console.error('Intake configuration missing:',JSON.stringify({turnstile:!secret,url:!url,serverKey:!service}));
  if(!secret||!url||!service)return reply(503,{error:'Empfang noch nicht eingerichtet.'});
  const verification=await fetch('https://challenges.cloudflare.com/turnstile/v0/siteverify',{method:'POST',body:new URLSearchParams({secret,response:captcha}),signal:AbortSignal.timeout(10000)});
  if(!verification.ok)return reply(503,{error:'Sicherheitsprüfung vorübergehend nicht verfügbar.'});
  const checked=await verification.json();
  if(checked.success!==true||checked.hostname!=='emirhan56566.github.io'||checked.action!=='sc_intake')return reply(400,{error:'Sicherheitsprüfung fehlgeschlagen. Bitte erneut versuchen.'});
  const result=await fetch(url+'/rest/v1/rpc/sc_submit',{method:'POST',headers:{apikey:service,...(service.startsWith('sb_secret_')?{}:{Authorization:'Bearer '+service}),'Content-Type':'application/json'},body:JSON.stringify({p_kind:kind,p_payload:payload}),signal:AbortSignal.timeout(10000)});
  if(!result.ok){return reply(400,{error:'Anfrage konnte nicht angenommen werden. Bitte Angaben prüfen oder später erneut versuchen.'})}
  return reply(200,await result.json());
 }catch{return reply(400,{error:'Übermittlung fehlgeschlagen. Bitte erneut versuchen.'})}
});
