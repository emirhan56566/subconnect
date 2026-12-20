const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict')
const src=require('node:module').stripTypeScriptTypes(fs.readFileSync('zoho29.ts','utf8'))
let handler,authorized=false,configured=false,requests=0
const origin='https://gewerkora-staging.onrender.com'
const Deno={serve:f=>handler=f,env:{get:k=>k.startsWith('SUPABASE')?'test':configured?'123':''}}
const fetch=async(url,opts)=>{
 if(url.includes('rpc/gw_post29'))return Response.json(authorized)
 requests++
 if(url.includes('oauth/v2/token'))return Response.json({access_token:'dummy',expires_in:3600})
 assert.equal(opts.method,undefined)
 assert.ok(url.startsWith('https://mail.zoho.eu/api/accounts/123/'))
 if(url.includes('messages/view'))return Response.json({data:[{messageId:'1234',folderId:'123'},{messageId:'456',folderId:'234'}]})
 if(url.endsWith('/content'))return Response.json({data:{content:'<p>Text</p>'}})
 if(url.endsWith('/attachmentinfo'))return Response.json({data:{attachments:[{attachmentId:'34'}]}})
 return new Response('1234')
}
vm.runInNewContext(src,{Deno,fetch,URLSearchParams,Response,AbortSignal,btoa})
const call=d=>handler(new Request(origin,{method:'POST',headers:{origin,authorization:'Bearer test'},body:JSON.stringify(d)}))
;(async()=>{
 assert.equal((await call({})).status,403)
 authorized=true;assert.equal((await call({})).status,503)
 configured=true;assert.equal((await call({id:'invalid'})).status,400)
 assert.equal(requests,0)
 assert.equal((await (await call({})).json()).rows.length,1)
 assert.equal((await (await call({id:'1234'})).json()).files[0].id,'34')
 assert.equal((await (await call({id:'1234',file:'34'})).json()).data,'MTIzNA==')
 console.log('Zoho mock · owner check, setup, list, attachment, body OK')
})()
