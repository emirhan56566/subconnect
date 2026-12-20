const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict')
const src=require('node:module').stripTypeScriptTypes(fs.readFileSync('delivery29.ts','utf8'))
let handler,authorized=false,configured=false,requests=0
const origin='https://gewerkora-staging.onrender.com',owner='owner@example.invalid',id='12345678-2222-1111-2222-123456789012'
const Deno={serve:f=>handler=f,env:{get:k=>k==='GW_R29_TEST_TO'?(configured?owner:'wrong@example.invalid'):k==='GW_R29_TEST_FROM'?'test@example.invalid':'test'}}
const fetch=async(url,opts)=>{
 if(url.includes('rpc/gw_post29'))return Response.json(authorized)
 if(url.endsWith('/auth/v1/user'))return Response.json({email_confirmed_at:'test',id,email:owner})
 if(url.includes('gw_dispatch29')){
 const d=JSON.parse(opts.body)
 return Response.json(d.p_op==='reserve'?{subject:'Test',body:'Test',address:'ignored@example.invalid'}:d.p_op==='lookup'?{provider:id}:{status:d.p_state})
 }
 if(url.endsWith('/'+id))return Response.json({id,last_event:'delivered'})
 requests++
 assert.deepEqual(JSON.parse(opts.body).to,[owner])
 return Response.json({id})
}
vm.runInNewContext(src,{Deno,fetch,Response,AbortSignal})
const call=(op='send',confirmed=true)=>handler(new Request(origin,{method:'POST',headers:{origin,authorization:'Bearer test'},body:JSON.stringify({id,op,confirmed})}))
;(async()=>{
 assert.equal((await call()).status,403)
 authorized=true;assert.equal((await call()).status,503)
 configured=true;assert.equal((await call('send',false)).status,400)
 assert.equal(requests,0)
 assert.equal((await (await call()).json()).status,'accepted')
 assert.equal(requests,1)
 assert.equal((await (await call('status')).json()).status,'delivered')
 console.log('Resend mock · access, recipient, confirmation and status OK')
})()
