const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict')
const src=require('node:module').stripTypeScriptTypes(fs.readFileSync('staff-invite.ts','utf8'))
const origin='https://gewerkora-staging.onrender.com',addr='test@example.invalid'
let handler,link,hash,sent=0,fail=false,created=false
const response=(data,status=200)=>new Response(JSON.stringify(data),{status})
const mocks=async(url,opt)=>{
 const body=JSON.parse(opt.body)
 if(url.endsWith('/gw_staff_invite')){
  assert.equal(opt.headers.Authorization,'Bearer mock')
  return response({id:'ticket'})
 }
 if(url.endsWith('/gw_staff_dispatch')){
  if(body.p_op==='prepare'){hash=body.p_digest;return response({email:addr,name:'Test'})}
  if(body.p_digest!==hash)return response({},403)
  if(body.p_op==='resolve')return response({email:addr,id:'ticket'})
  if(body.p_op==='finish'){assert.equal(body.p_account,'user');hash=null;return response({accepted:true})}
  if(body.p_op==='failed')hash=null
  return response({status:body.p_op})
 }
 if(url.endsWith('/admin/users')){
  assert.equal(body.app_metadata.gw_invite,'ticket');assert.equal(body.email,addr);assert.equal(body.email_confirm,true)
  created=true;return response({id:'user'})
 }
 assert.equal(url,'https://api.resend.com/emails')
 sent++;link=new URL(body.text.split('\n').find(x=>x.startsWith('https:')))
 assert.equal(link.origin,origin);assert.equal(link.search,'')
 return fail?response({},500):response({id:'mail'})
}
vm.runInNewContext(src,{Response,TextEncoder,AbortSignal,crypto:globalThis.crypto,fetch:mocks,Deno:{serve:f=>handler=f,env:{get:k=>'mock'}}})
const call=(op,data={},auth=true)=>handler(new Request(origin,{method:'POST',headers:{origin,'Content-Type':'application/json',...(auth?{Authorization:'Bearer mock'}:{})},body:JSON.stringify({op,data})}))
;(async()=>{
 assert.equal((await call('send',{},false)).status,403);assert.equal(sent,0)
 let res=await call('send');assert.equal(res.status,200);assert.equal(sent,1)
 const code=link.hash.split('=')[1];assert.equal(code.length,64);assert.ok(!(await res.text()).includes(code))
 assert.equal((await call('accept',{code,password:'short'},false)).status,400);assert.equal(created,false)
 let input={code,password:'ExampleOnly-123456'}
 assert.equal((await call('accept',input,false)).status,200);assert.equal(created,true)
 assert.equal((await call('accept',input,false)).status,410)
 fail=true;assert.equal((await call('resend')).status,502);assert.equal(hash,null)
 const built=fs.readFileSync('staging-public/marketplace-staging.js','utf8')
 assert.ok(built.includes("view='staff_set_password'")&&built.includes('<gw-accept>')&&built.includes('<gw-invites>'))
 assert.ok(!built.includes('SUPABASE_SERVICE_ROLE_KEY'))
 console.log('Mock invitation, password, replay, provider failure and frontend integration OK')
})().catch(err=>{console.error(err);process.exitCode=1})
