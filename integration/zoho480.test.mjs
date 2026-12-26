// No network. Exercise the real edge handler with stubbed EU mail and staging responses.
import {stripTypeScriptTypes} from 'node:module'
import {readFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const code=stripTypeScriptTypes(readFileSync('integration/zoho480.ts','utf8'))
let handler,access=false,configured=false,large=false
const log=[]
const Deno={serve(fn){handler=fn},env:{get:k=>k.startsWith('GW_ZOHO')?(configured?'123':''):'https://test.invalid'}}
const service=async(url,o)=>{
 log.push([url,o.method||'GET'])
 if(url.includes('gw_hub480')){
  assert.equal(JSON.parse(o.body).op,'provider')
  assert.equal(o.headers.Authorization,'Bearer test')
  return Response.json(access)
 }
 if(url.includes('/oauth/v2/token'))return Response.json({access_token:'test',expires_in:3600})
 assert.equal(o.method,undefined);assert.equal(o.headers.Authorization,'Zoho-oauthtoken test')
 assert.ok(url.startsWith('https://mail.zoho.eu/api/accounts/123/'))
 if(url.includes('messages/view'))return Response.json({data:[{messageId:'41',folderId:'123',fromAddress:'test@example.org',subject:'Test'},{messageId:'42',folderId:'000'}]})
 assert.ok(url.includes('/folders/123/messages/41/'))
 if(url.endsWith('/content'))return Response.json({data:{content:'Test'}})
 if(url.endsWith('/attachmentinfo'))return Response.json({data:{attachments:[{attachmentId:'888',attachmentName:'file.pdf',attachmentSize:3}]}})
 if(url.endsWith('/attachments/888'))return new Response(large?new Uint8Array(2100000):new Uint8Array([1,2,3]))
 assert.fail('Unexpected provider request')
}
Function('Deno','fetch',code)(Deno,service)
const origin='https://gewerkora.com'
const call=(data={},site=origin,auth='Bearer test',method='POST')=>handler(new Request('https://test.invalid/',{method,headers:{origin:site,authorization:auth},body:method==='POST'?JSON.stringify(data):undefined}))
assert.equal((await call({},'https://unknown.invalid')).status,403)
assert.equal((await call({},origin,'')).status,401)
assert.equal((await call({},origin,'','OPTIONS')).headers.get('Access-Control-Allow-Origin'),origin)
assert.equal(log.length,0)
assert.equal((await call()).status,403)
access=true
assert.equal((await call()).status,503)
configured=true
for(const x of [{id:'abcd'},{id:'3',file:'x'},{file:'2'},{start:-1},{start:99999}])assert.equal((await call(x)).status,400)
const batch=await (await call({start:21})).json()
assert.deepEqual(batch.rows.map(m=>m.id),['41'])
assert.match(log.at(-1)[0],/start=21/)
const msg=await (await call({id:'41'},'https://www.gewerkora.com')).json()
assert.equal(msg.html,'Test')
assert.equal(msg.files[0].name,'file.pdf')
assert.equal((await (await call({id:'41',file:'888'})).json()).data,'AQID')
large=true
assert.equal((await call({id:'41',file:'888'})).status,502)
access=false
assert.equal((await call({id:'41'})).status,403)
assert.ok(!log.some(([url,method])=>url.includes('mail.zoho.eu')&&method!=='GET'))
console.log('PASS Zoho R480 · MFA, allowed origins, folder, test configuration, page, content and attachment limits')
