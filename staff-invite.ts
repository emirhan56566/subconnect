// Public redemption with a single-use secret. Issuance requires a verified owner session and fresh MFA.
const origin="https://gewerkora-staging.onrender.com"
const headers={"Content-Type":"application/json","Cache-Control":"no-store","Access-Control-Allow-Origin":origin,"Access-Control-Allow-Methods":"POST, OPTIONS","Access-Control-Allow-Headers":"authorization, apikey, content-type"}
const env=(k:string)=>Deno.env.get(k)||""
const url=env("SUPABASE_URL")
function key(){try{return JSON.parse(env("SUPABASE_SECRET_KEYS")).default||env("SUPABASE_SERVICE_ROLE_KEY")}catch{return env("SUPABASE_SERVICE_ROLE_KEY")}}
const hex=(bytes:Uint8Array)=>Array.from(bytes,x=>x.toString(16).padStart(2,"0")).join("")
const digest=async(s:string)=>hex(new Uint8Array(await crypto.subtle.digest("SHA-256",new TextEncoder().encode(s))))
const reply=(status:number,result:unknown)=>new Response(JSON.stringify(result),{headers,status})
async function post(path:string,body:unknown,auth?:string){
 const k=auth?(env("GW_V2_PUBLISHABLE_KEY")||env("SUPABASE_ANON_KEY")):key()
 const bearer=auth||(k.startsWith("sb_secret_")?"":"Bearer "+k)
 const res=await fetch(url+path,{method:"POST",headers:{apikey:k,"Content-Type":"application/json",...(bearer?{Authorization:bearer}:{})},body:JSON.stringify(body),redirect:"error",signal:AbortSignal.timeout(12000)})
 const data=await res.json()
 if(!res.ok)throw Error(data?.message||"Abgelehnt")
 return data
}
const dispatch=(p_op:string,p_digest:string,p_id?:string,p_account?:string)=>post("/rest/v1/rpc/gw_staff_dispatch",{p_op,p_digest,p_id,p_account})
Deno.serve(async(req:Request)=>{
 if(req.headers.get("origin")!==origin)return reply(403,{error:"Ungültiger Ursprung"})
 if(req.method==="OPTIONS")return new Response(null,{status:204,headers})
 if(req.method!=="POST"||!req.headers.get("content-type")?.startsWith("application/json"))return reply(400,{error:"Ungültige Anfrage"})
 try{
 const raw=await req.text()
 if(raw.length>6000)return reply(413,{error:"Eingabe zu lang"})
 const {op,data}=JSON.parse(raw)
 if(op==="accept"){
  if(typeof data?.code!=="string"||!/^[a-f0-9]{64}$/.test(data.code)||typeof data.password!=="string"||data.password.trim().length<12||new TextEncoder().encode(data.password).length>72)return reply(400,{error:"Link oder Passwort prüfen. Mindestens 12 Zeichen und höchstens 72 Byte."})
  const hash=await digest(data.code)
  let invite
  try{invite=await dispatch("resolve",hash)}catch{return reply(410,{error:"Einladung ungültig, abgelaufen oder bereits genutzt. Bitte beim Inhaber nachfragen."})}
  let user
  try{user=await post("/auth/v1/admin/users",{email:invite.email,password:data.password,email_confirm:true,app_metadata:{gw_invite:invite.id}})}
  catch{return reply(409,{error:"Konto konnte nicht angelegt werden. Passwort prüfen oder beim Inhaber nachfragen."})}
  try{
   if(!user.id)throw Error()
   return reply(200,await dispatch("finish",hash,undefined,user.id))
  }catch{return reply(409,{error:"Konto angelegt, Teamzuordnung noch offen. Bitte den Inhaber um Prüfung bitten."})}
 }
 const auth=req.headers.get("authorization")||""
 if(!/^Bearer [A-Za-z0-9._-]+$/.test(auth)||!["list","revoke","send","resend"].includes(op))return reply(403,{error:"Inhaberzugang erforderlich"})
 const send=op==="send"||op==="resend"
 if(send&&!env("RESEND_API_KEY"))return reply(503,{error:"Versand ist nicht eingerichtet."})
 const ticket=await post("/rest/v1/rpc/gw_staff_invite",{p_op:op,p_data:data||{}},auth)
 if(!send)return reply(200,ticket)
 const code=hex(crypto.getRandomValues(new Uint8Array(32))),hash=await digest(code)
 const v=await dispatch("prepare",hash,ticket.id)
 let ok=false
 try{
 const res=await fetch("https://api.resend.com/emails",{method:"POST",headers:{Authorization:"Bearer "+env("RESEND_API_KEY"),"Content-Type":"application/json","Idempotency-Key":"staff-"+ticket.id},redirect:"error",signal:AbortSignal.timeout(12000),body:JSON.stringify({
  from:"Gewerkora | Team <noreply@mail.gewerkora.com>",to:[v.email],subject:"Deine Einladung zum Gewerkora-Team · Testumgebung",
  text:"Hallo "+v.name+",\n\ndu wurdest zu Gewerkora eingeladen. Lege dein persönliches Passwort innerhalb von 48 Stunden über diesen einmaligen Link fest:\n\n"+origin+"/erp-20261220-r26-13.html#team_invite="+code+"\n\nMelde dich anschließend mit dieser E-Mail-Adresse an und öffne Einarbeitung. Bitte nur Testdaten verwenden. Teile diesen Link mit niemandem. Falls du keine Einladung erwartet hast, ignoriere die Nachricht.\n\nDein Gewerkora-Team"} )})
 ok=res.ok&&!!(await res.json()).id
 }catch{ok=false}
 const result=await dispatch(ok?"sent":"failed",hash,ticket.id)
 return ok?reply(200,result):reply(502,{error:"Versand fehlgeschlagen. Link gesperrt. Bitte erneut senden."})
 }catch(err){
 const message=err instanceof Error?err.message:""
 const allowed=["Konto vorhanden","Bitte 60 Sekunden warten","Versandlimit erreicht","Teamlimit erreicht","Einladung offen","Eingaben prüfen"]
 return reply(400,{error:allowed.includes(message)?message:"Vorgang fehlgeschlagen. Sitzung und Authenticator prüfen, danach Liste aktualisieren."})
 }
})
