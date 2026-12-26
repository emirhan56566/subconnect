// EU staging mailbox, owner only. No sending, forwarding or marking as read.
const origins=new Set(['https://gewerkora-staging.onrender.com','https://gewerkora.com','https://www.gewerkora.com'])
const env=(k:string)=>Deno.env.get(k)||''
const valid=(s:unknown)=>typeof s==='string'&&/^\d{1,32}$/.test(s)
const get=async(url:string,opts:RequestInit)=>fetch(url,{...opts,redirect:'error',signal:AbortSignal.timeout(10000)})
let token='',until=0
Deno.serve(async(req:Request)=>{
 const origin=req.headers.get('origin')||''
 if(!origins.has(origin))return new Response(null,{status:403})
 const headers={'Access-Control-Allow-Origin':origin,'Vary':'Origin','Access-Control-Allow-Headers':'authorization, apikey, content-type','Access-Control-Allow-Methods':'POST, OPTIONS','Content-Type':'application/json','Cache-Control':'no-store'}
 const reply=(value:unknown,status=200)=>new Response(JSON.stringify(value),{status,headers})
 if(req.method==='OPTIONS')return reply({})
 const auth=req.headers.get('authorization')||''
 if(req.method!=='POST'||!auth.startsWith('Bearer '))return reply({},401)
 try{
 const check=await get(env('SUPABASE_URL')+'/rest/v1/rpc/gw_hub480',{method:'POST',headers:{Authorization:auth,apikey:env('GW_V2_PUBLISHABLE_KEY')||env('SUPABASE_ANON_KEY'),'Content-Type':'application/json'},body:JSON.stringify({op:'provider',p:{}})})
 if(!check.ok||await check.json()!==true)return reply({error:'Inhaberzugang und aktuelle MFA erforderlich.'},403)
 const account=env('GW_ZOHO_TEST_ACCOUNT'),folder=env('GW_ZOHO_TEST_FOLDER')
 const creds={client_id:env('GW_ZOHO_CLIENT_ID'),client_secret:env('GW_ZOHO_CLIENT_SECRET'),refresh_token:env('GW_ZOHO_REFRESH_TOKEN'),grant_type:'refresh_token'}
 if(!valid(account)||!valid(folder)||Object.values(creds).some(x=>!x))return reply({error:'Zoho EU · OAuth oder Testordner nicht eingerichtet.'},503)
 const {id,file,start=1}=await req.json()
 if((id!==undefined&&!valid(id))||(file!==undefined&&(!valid(file)||!id))||!Number.isSafeInteger(start)||start<1||start>10001)return reply({},400)
 if(!token||until<Date.now()){
 const res=await get('https://accounts.zoho.eu/oauth/v2/token',{method:'POST',body:new URLSearchParams(creds)})
 const data=await res.json()
 if(!res.ok||!data.access_token)throw Error()
 token=data.access_token;until=Date.now()+Math.max(1,Math.min(3000,Number(data.expires_in)||3000)-60)*1000
 }
 const api=async(path:string,raw=false)=>{
 const res=await get('https://mail.zoho.eu/api/accounts/'+account+path,{headers:{Authorization:'Zoho-oauthtoken '+token}})
 if(!res.ok){if(res.status===401)until=0;throw Error()}
 if(raw){
 const reader=res.body!.getReader();let s=''
 for(;;){const b=await reader.read();if(b.done)break;if(s.length+b.value.length>2097152){await reader.cancel();throw Error()}
 for(let i=0;i<b.value.length;i+=8192)s+=String.fromCharCode(...b.value.subarray(i,i+8192))}
 return {data:btoa(s)}
 }
 const data=await res.json();if(!data.data)throw Error();return data.data
 }
 if(!id){
 const rows=await api('/messages/view?folderId='+folder+'&limit=20&start='+start+'&threadedMails=false')
 return reply({rows:rows.filter((x:any)=>String(x.folderId)===folder&&valid(x.messageId)).map((x:any)=>({id:x.messageId,address:x.fromAddress,subject:x.subject,time:x.receivedTime,attached:x.hasAttachment==='1'}))})
 }
 const path='/folders/'+folder+'/messages/'+id
 if(file)return reply(await api(path+'/attachments/'+file,true))
 const data=await api(path+'/content')
 const files=(await api(path+'/attachmentinfo')).attachments||[]
 return reply({html:String(data.content||'').slice(0,200000),files:files.filter((f:any)=>valid(f.attachmentId)).map((f:any)=>({id:f.attachmentId,name:f.attachmentName,size:Number(f.attachmentSize)}))})
 }catch{return reply({error:'Zoho-Abruf fehlgeschlagen. Testordner, Dateigröße und Leserecht prüfen.'},502)}
})

