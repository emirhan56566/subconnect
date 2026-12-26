import pdf from 'npm:pdfmake@0.2.20/build/pdfmake.js'
import fonts from 'npm:pdfmake@0.2.20/build/vfs_fonts.js'
import {layout430} from './layout430.js'
pdf.addVirtualFileSystem(fonts)
const origins=['https://gewerkora.com','https://www.gewerkora.com','https://gewerkora-staging.onrender.com']
const limit=12582912
const bucket='gw-vault430'
const bytes64=s=>Uint8Array.from(atob(s),x=>x.charCodeAt(0))
const hash=async b=>[...new Uint8Array(await crypto.subtle.digest('SHA-256',b))].map(x=>x.toString(16).padStart(2,'0')).join('')
const fail=message=>{throw new Error(message)}
const exact=x=>/^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$/.test(x)
const byteLimit=async(req,max)=>{
 if(Number(req.headers.get('content-length'))>max||!req.body)fail('input')
 const reader=req.body.getReader(),out=[]
 let n=0
 while(true){
  const r=await reader.read()
  if(r.done)break
  if((n+=r.value.length)>max){await reader.cancel();fail('input')}
  out.push(r.value)
 }
 if(!n)fail('input')
 const v=new Uint8Array(n)
 let pos=0
 for(const x of out){v.set(x,pos);pos+=x.length}
 return v
}
export async function handle430(req,env,send=fetch){
 const origin=req.headers.get('origin')
 const headers={'Cache-Control':'private, no-store','Vary':'Origin','Access-Control-Allow-Origin':origins.includes(origin)?origin:origins[0],
  'Access-Control-Allow-Headers':'authorization, apikey, content-type, x-client-info','Access-Control-Allow-Methods':'POST, OPTIONS',
  'Access-Control-Expose-Headers':'x-gw-digest','X-Content-Type-Options':'nosniff'}
 const json=(data,status=200)=>Response.json(data,{headers,status})
 if(origin&&!origins.includes(origin))return json({error:'origin'},403)
 if(req.method==='OPTIONS')return new Response(null,{status:204,headers})
 if(req.method!=='POST')return json({error:'method'},405)
 const auth=req.headers.get('Authorization')
 if(!auth?.startsWith('Bearer '))return json({error:'access'},401)
 const base=env('SUPABASE_URL'),service=env('SUPABASE_SERVICE_ROLE_KEY'),anon=env('SUPABASE_ANON_KEY')
 const api=async(path,body,admin=false,method='POST',mime='application/json')=>{
  const key=admin?service:anon
  return send(base+path,{method,headers:{apikey:key,Authorization:admin?'Bearer '+service:auth,'Content-Type':mime,'x-upsert':'false'},
   body:body==null?undefined:body instanceof Uint8Array?body:JSON.stringify(body),redirect:'error'})
 }
 const call=async(op,p)=>{
  const response=await api('/rest/v1/rpc/gw_vault430',{op,p})
  if(!response.ok)fail('access')
  const x=await response.json()
  if(!x.test_only||!exact(x.actor))fail('access')
  return x
 }
 const storage=(path,body,method,mime)=>api('/storage/v1/'+path,body,true,method,mime)
 async function ensureBucket(){
  const url='bucket/'+bucket
  let r=await storage(url,null,'GET')
  if(r.status===404||(!r.ok&&r.status===400)){
   await storage('bucket',{name:bucket,id:bucket,public:false,file_size_limit:limit,allowed_mime_types:['application/pdf','image/jpeg','image/png']})
   r=await storage(url,null,'GET')
  }
  if(!r.ok||(await r.json()).public!==false)fail('storage')
 }
 const read=async(path,digest)=>{
  const r=await storage('object/authenticated/'+path,null,'GET')
  if(!r.ok)fail('storage')
  const bytes=await byteLimit(r,limit)
  if(await hash(bytes)!==digest)fail('integrity')
  return bytes
 }
 try{
  const args=new URL(req.url).searchParams
  const op=args.get('op'),id=args.get('id')
  if(!['upload','seal','fetch','backup'].includes(op))fail('input')
  let file,digest,ctx,mime,j=null,k=null,label=null
  if(op==='upload'){
   j=args.get('job');k=args.get('kind');label=args.get('title')?.trim()
   if(!exact(j)||!['incoming','contract','offer','proof','photo','file'].includes(k)||!label||label.length>160||/[\x00-\x1f]/.test(label))fail('input')
   file=await byteLimit(req,limit)
   const sig=String.fromCharCode(...file.slice(0,8))
   mime=sig.startsWith('%PDF-')?'application/pdf':sig==='\x89PNG\r\n\x1a\n'?'image/png':sig.startsWith('\xff\xd8\xff')?'image/jpeg':''
   if(!mime||mime!==req.headers.get('Content-Type')||id)fail('input')
   digest=await hash(file)
   ctx=await call('check',{job:j,digest})
   if(ctx.same)return json({test_only:true,id:ctx.same,duplicate:true,digest,size:file.length})
   if(ctx.external)fail('existing')
  }else{
   if(!exact(id))fail('input')
   ctx=await call(op,{id})
   if(ctx.id!==id)fail('access')
   mime=ctx.mime;digest=ctx.digest
   if(!digest){
    if(ctx.seed?.id!==id||mime!=='application/pdf')fail('integrity')
    file=new Uint8Array(await new Promise((resolve,reject)=>{
     const timer=setTimeout(()=>reject(Error('render')),15000)
     pdf.createPdf(layout430(ctx.seed)).getBuffer(b=>{clearTimeout(timer);resolve(b)})
    }))
    digest=await hash(file)
   }else if(op==='seal')return json({test_only:true,id,digest})
   else if(ctx.data){file=bytes64(ctx.data);if(await hash(file)!==digest)fail('integrity')}
  }
  if(!/^[a-f0-9]{64}$/.test(digest))fail('integrity')
  const path=bucket+'/'+ctx.actor+'/'+digest
  if(!ctx.data)await ensureBucket()
  if(op==='upload'||!ctx.digest){
   if(!file?.length||file.length>limit)fail('input')
   if(!ctx.exists){
    const r=await storage('object/'+path,file,'POST',mime)
    if(!r.ok&&![400,409].includes(r.status))fail('storage')
   }
   await read(path,digest)
   const r=await api('/rest/v1/rpc/gw_store430',{a:ctx.actor,f:id,j,k,label,m:mime,h:digest,n:file.length},true)
   if(!r.ok)fail('commit')
   const saved=await r.json()
   if(!saved.test_only||saved.digest!==digest)fail('integrity')
   if(op==='seal'||op==='upload')return json(saved)
  }
  if(!file)file=await read(path,digest)
  return new Response(file,{headers:{...headers,'Content-Type':'application/octet-stream','Content-Disposition':'attachment','x-gw-digest':digest}})
 }catch(e){
  const key=['storage','access','input','existing','render','integrity','commit'].includes(e.message)?e.message:'worker'
  return json({error:key},key==='access'?403:key==='input'?400:409)
 }
}
if(import.meta.main)Deno.serve(req=>handle430(req,k=>Deno.env.get(k)))

