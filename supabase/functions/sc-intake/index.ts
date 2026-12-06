// Self-hosted intake; no third-party CAPTCHA or custom secret required.
const origin='https://emirhan56566.github.io';
const cors={'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Methods':'POST, OPTIONS','Access-Control-Allow-Headers':'apikey, content-type','Vary':'Origin'};
function reply(status:number,body:unknown){return new Response(JSON.stringify(body),{status,headers:{...cors,'Content-Type':'application/json','Cache-Control':'no-store'}})}
Deno.serve(async(req)=>{
 if(req.headers.get('origin')!==origin)return reply(403,{error:'Zugriff nicht erlaubt.'});
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
 if(req.method!=='POST')return reply(405,{error:'Methode nicht erlaubt.'});
 try{
  const url=Deno.env.get('SUPABASE_URL');let service='';
  try{const keys=JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS')||'{}');if(typeof keys.default==='string'&&keys.default.startsWith('sb_secret_'))service=keys.default}catch{}
  if(!service)service=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')||'';
  if(!url||!service)return reply(503,{error:'Serverkonfiguration fehlt.'});
  async function rpc(name:string,body:unknown){return fetch(url+'/rest/v1/rpc/'+name,{method:'POST',headers:{apikey:service,...(service.startsWith('sb_secret_')?{}:{Authorization:'Bearer '+service}),'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(10000)})}
  const reader=req.body?.getReader();if(!reader)return reply(400,{error:'Anfrage fehlt.'});
  const chunks:Uint8Array[]=[];let size=0;
  while(true){const {done,value}=await reader.read();if(done)break;size+=value.length;if(size>30000){await reader.cancel();return reply(413,{error:'Anfrage zu groß.'})}chunks.push(value)}
  const data=new Uint8Array(size);let offset=0;for(const c of chunks){data.set(c,offset);offset+=c.length}
  const input=JSON.parse(new TextDecoder().decode(data));
  if(input.action==='challenge'){
   const res=await rpc('sc_challenge_issue',{});if(!res.ok)return reply(429,{error:'Sicherheitslimit erreicht. Bitte später erneut versuchen.'});
   return reply(200,{challenge:await res.json(),difficulty:4});
  }
  const {kind,payload,proof,website}=input;
  if(website||!['project','sos','contact'].includes(kind)||!payload||typeof payload!=='object'||Array.isArray(payload)||!proof||typeof proof.id!=='string'||!Number.isInteger(proof.nonce)||proof.nonce<0||proof.nonce>20000000||!/^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(proof.id))return reply(400,{error:'Ungültige Anfrage oder Sicherheitsprüfung.'});
  const verified=await rpc('sc_challenge_consume',{p_id:proof.id,p_nonce:proof.nonce});
  if(!verified.ok||await verified.json()!==true)return reply(400,{error:'Sicherheitsprüfung ungültig oder abgelaufen. Bitte erneut versuchen.'});
  const res=await rpc('sc_submit',{p_kind:kind,p_payload:payload});
  if(!res.ok){console.error('Intake RPC failed:',res.status);return reply(400,{error:'Anfrage konnte nicht angenommen werden. Bitte Angaben prüfen oder später erneut versuchen.'})}
  const result=await res.json();if(!result?.id||!result?.token)return reply(502,{error:'Keine gültige Empfangsbestätigung.'});
  return reply(200,result);
 }catch{return reply(400,{error:'Übermittlung fehlgeschlagen. Bitte erneut versuchen.'})}
});
