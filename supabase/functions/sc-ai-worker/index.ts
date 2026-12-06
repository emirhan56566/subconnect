// Owner-triggered AI worker: only aggregate data and boolean intake metadata.
const origin='https://emirhan56566.github.io';
const cors={'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Headers':'apikey, authorization, content-type','Access-Control-Allow-Methods':'POST, OPTIONS','Vary':'Origin'};
function reply(status:number,data:unknown){return new Response(JSON.stringify(data),{status,headers:{...cors,'Content-Type':'application/json','Cache-Control':'no-store'}})}
Deno.serve(async req=>{
 if(req.headers.get('origin')!==origin)return reply(403,{error:'Zugriff nicht erlaubt.'});
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers:cors});
 if(req.method!=='POST')return reply(405,{error:'Methode nicht erlaubt.'});
 const url=Deno.env.get('SUPABASE_URL'), auth=req.headers.get('authorization'),publicKey=req.headers.get('apikey');
 if(!url||!auth?.startsWith('Bearer ')||!publicKey)return reply(401,{error:'Anmeldung erforderlich.'});
 let service='';try{const keys=JSON.parse(Deno.env.get('SUPABASE_SECRET_KEYS')||'{}');if(typeof keys.default==='string'&&keys.default.startsWith('sb_secret_'))service=keys.default}catch{}
 service ||=Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')||'';
 try{
 const role=await fetch(url+'/rest/v1/rpc/sc_role',{method:'POST',headers:{apikey:publicKey,Authorization:auth,'Content-Type':'application/json'},body:'{}',signal:AbortSignal.timeout(10000)});
 if(!role.ok||await role.json()!=='owner')return reply(403,{error:'Nur Geschäftsleitung.'});
 const key=Deno.env.get('OPENAI_API_KEY');
 if(!key||!service)return reply(503,{error:'KI-Zugang noch nicht eingerichtet.'});
 async function rpc(name:string,body:unknown){const r=await fetch(url+'/rest/v1/rpc/'+name,{method:'POST',headers:{apikey:service,...(service.startsWith('sb_secret_')?{}:{Authorization:'Bearer '+service}),'Content-Type':'application/json'},body:JSON.stringify(body),signal:AbortSignal.timeout(10000)});if(!r.ok)throw Error('Datenbankfehler');return r.text().then(x=>x?JSON.parse(x):null)}
 const job=await rpc('sc_ai_claim',{});
 if(!job)return reply(200,{message:'Keine freigegebene Aufgabe oder Nutzungslimit erreicht.'});
 try{
 const input=JSON.stringify(job.input);
 if(input.length>2000)throw Error('Eingabelimit');
 const res=await fetch('https://api.openai.com/v1/responses',{method:'POST',headers:{Authorization:'Bearer '+key,'Content-Type':'application/json'},body:JSON.stringify({model:'gpt-5.4-mini',store:false,max_output_tokens:700,instructions:'Du bist eine interne SubConnect Unternehmensassistenz. Erstelle auf Deutsch kurze Handlungsempfehlungen ausschließlich aus den gelieferten aggregierten Zahlen oder booleschen Angaben. Keine erfundenen Fakten, keine Zusagen, keine Rechts- oder Zahlungsfreigaben. Keine Aktionen ausführen. Unbekannte Angaben als unbekannt kennzeichnen.',input}),signal:AbortSignal.timeout(45000)});
 if(!res.ok)throw Error('Modellaufruf fehlgeschlagen');
 const x=await res.json();
 const result=(x.output||[]).flatMap((v:any)=>v.type==='message'?(v.content||[]):[]).filter((v:any)=>v.type==='output_text').map((v:any)=>v.text).join('\n');
 if(!result||x.status!=='completed')throw Error('Unvollständige Modellantwort');
 await rpc('sc_ai_finish',{p_id:job.id,p_ok:true,p_result:result,p_input:x.usage?.input_tokens??null,p_output:x.usage?.output_tokens??null});
 return reply(200,{message:'Empfehlung zur Prüfung gespeichert.'});
 }catch{await rpc('sc_ai_finish',{p_id:job.id,p_ok:false,p_result:'KI-Aufruf fehlgeschlagen. Keine automatische Wiederholung.',p_input:null,p_output:null});return reply(502,{error:'KI-Aufruf fehlgeschlagen.'})}
 }catch{return reply(502,{error:'KI-Verarbeitung nicht verfügbar.'})}
});
