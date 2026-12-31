import assert from 'node:assert/strict'
import {readFileSync as read} from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
let handler,allowed=false,providers=0
const env={SUPABASE_URL:'https://staging.example'}
globalThis.Deno={env:{get:k=>env[k]},serve:fn=>handler=fn}
const sha='a'.repeat(40),ts='2026-12-30T10:00:00Z'
globalThis.fetch=async (url,options)=>{
 if(url.startsWith(env.SUPABASE_URL)){assert(options.headers.authorization.startsWith('Bearer '));return new Response(JSON.stringify(allowed),{status:allowed?200:403})}
 providers++
 if(url.includes('/commits?'))return new Response(JSON.stringify([{sha,commit:{message:'SECRET_FIXTURE_COMMIT',committer:{date:ts}}}]))
 if(url.includes('/actions/runs?'))return new Response(JSON.stringify({workflow_runs:[{id:1,head_sha:sha,created_at:ts,run_started_at:ts,updated_at:ts,status:'completed',conclusion:'failure',name:'CI'},{id:2,head_sha:sha,created_at:ts,run_started_at:ts,status:'in_progress',name:'CI'}]}))
 if(url.endsWith('/health'))return new Response(JSON.stringify({release:'R656'}))
 throw Error('unexpected provider')
}
new Function(stripTypeScriptTypes(read('supabase/functions/gw-occ656/index.ts','utf8'),{mode:'transform'}))()
const call=(origin='https://gewerkora-staging.onrender.com',auth=true)=>handler(new Request('https://staging.example/functions/v1/gw-occ656',{method:'POST',headers:{origin,...(auth?{authorization:'Bearer fixturefixturefixture',apikey:'fixture'}:{})}}))
assert.equal((await call('https://unrelated.example')).status,403)
assert.equal((await call(undefined,false)).status,401)
assert.equal((await call()).status,403);assert.equal(providers,0)
allowed=true
const response=await call();assert.equal(response.status,200);const out=await response.json()
assert.equal(out.sources.find(x=>x.source==='GitHub').state,'connected')
assert.equal(out.sources.find(x=>x.source==='Render').state,'unconfigured')
assert.equal(out.sources.find(x=>x.source==='Vercel').state,'unconfigured')
assert(out.events.some(x=>x.state==='error'&&x.detail.conclusion==='failure'))
assert(out.events.some(x=>x.state==='running'&&x.detail.run===2))
assert(out.events.every(x=>x.trace==='dev/'+sha))
assert(!JSON.stringify(out).includes('SECRET'))
const count=providers;await call();assert.equal(providers,count)
allowed=false;assert.equal((await call()).status,403);assert.equal(providers,count)
console.log('PASS R656 provider · origin, owner access before fetch/cache, genuine provider statuses, unconfigured status, secret exclusion, cache')
