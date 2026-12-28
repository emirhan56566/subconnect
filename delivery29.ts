// Explicitly confirmed owner test delivery only. The draft's contact address is never used for routing.
const origin='https://gewerkora-staging.onrender.com'
const env=(k:string)=>Deno.env.get(k)||''
const headers={'Access-Control-Allow-Origin':origin,'Access-Control-Allow-Headers':'authorization, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS','Content-Type':'application/json','Cache-Control':'no-store'}
const reply=(value:unknown,status=200)=>new Response(JSON.stringify(value),{status,headers})
const url=env('SUPABASE_URL')
const valid=(s:unknown)=>typeof s==='string'&&/^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$/.test(s)
async function request(path:string,h:Record<string,string>,data?:unknown){
 const r=await fetch(path,{method:data?'POST':'GET',headers:{...h,'Content-Type':'application/json'},body:data?JSON.stringify(data):undefined,signal:AbortSignal.timeout(10000),redirect:'error'})
 if(!r.ok)throw Error('request')
 return await r.json()
}
Deno.serve(async(req:Request)=>{
 if(req.headers.get('origin')!==origin)return reply({},403)
 if(req.method==='OPTIONS')return reply({})
 const auth=req.headers.get('authorization')||''
 if(req.method!=='POST'||!auth.startsWith('Bearer '))return reply({},401)
 const pub={Authorization:auth,apikey:env('GW_V2_PUBLISHABLE_KEY')||env('SUPABASE_ANON_KEY')}
 let actor
 try{
 if(await request(url+'/rest/v1/rpc/gw_post29',pub,{p_job:null,p_op:'provider'})!==true)throw Error()
 actor=await request(url+'/auth/v1/user',pub)
 if(!valid(actor.id)||!actor.email_confirmed_at)throw Error()
 }catch{return reply({error:'Inhaberzugang und aktuelle MFA erforderlich.'},403)}
 const to=env('GW_R29_TEST_TO'),from=env('GW_R29_TEST_FROM'),resend=env('RESEND_API_KEY')
 if(!to||to!==actor.email||![to,from].every(v=>/^[a-zA-Z0-9._%+-]+@[a-zA-Z0-9.-]+\.[a-zA-Z]{2,}$/.test(v))||!resend)return reply({error:'Testversand gesperrt. Absender und bestätigtes Inhaberpostfach einrichten.'},503)
 try{
 const {id,op,confirmed}=await req.json()
 if(!valid(id)||!['send','status'].includes(op)||confirmed!==true)return reply({},400)
 let key=env('SUPABASE_SERVICE_ROLE_KEY')
 if(!key)key=JSON.parse(env('SUPABASE_SECRET_KEYS')).default
 const service:Record<string,string>={apikey:key}
 if(!key.startsWith('sb_secret_'))service.Authorization='Bearer '+key
 const rpc=(p_op:string,p_provider?:string,p_state?:string)=>request(url+'/rest/v1/rpc/gw_dispatch29',service,{p_op,p_id:id,p_actor:actor.id,p_provider,p_state})
 const h={Authorization:'Bearer '+resend}
 if(op==='status'){
 const {provider}=await rpc('lookup')
 if(!valid(provider))return reply({error:'Keine bestätigte Versand-ID.'},409)
 const data=await request('https://api.resend.com/emails/'+provider,h)
 if(data.id!==provider)throw Error()
 return reply(await rpc('sync',provider,data.last_event))
 }
 const m=await rpc('reserve')
 let result
 try{
 result=await request('https://api.resend.com/emails',{...h,'Idempotency-Key':'r29-'+id},{from,to:[to],subject:'[GEWERKORA INTERNER TEST] '+m.subject,text:'TEST · Kein Kundenversand\n\n'+m.body,attachments:m.attachment?[m.attachment]:[]})
 if(!valid(result.id))throw Error()
 }catch{
 await rpc('finish',undefined,'unknown')
 return reply({error:'Versandstatus unklar. Postfach prüfen. Kein automatischer Neuversand.'},502)
 }
 return reply(await rpc('finish',result.id,'accepted'))
 }catch{return reply({error:'Status unklar. Akte neu laden und Prüfverlauf kontrollieren.'},409)}
})
