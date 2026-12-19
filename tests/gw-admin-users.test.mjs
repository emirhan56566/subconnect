import {test} from 'node:test';
import assert from 'node:assert/strict';
import {makeHandler} from '../supabase/functions/gw-admin-users/handler.mjs';
const project='https://oyyvkppkqtermfzqbbeb.supabase.co', origin='https://gewerkora-staging.onrender.com', owner='10000000-0000-4000-8000-000000000001', customer='10000000-0000-4000-8000-000000000002';
const own={id:owner,email:'owner@example.test',email_confirmed_at:'2026-01-01'}, other={id:customer,email:'customer@example.test',email_confirmed_at:'2026-01-01',encrypted_password:'never-return',user_metadata:{private:'never-return'}};
const json=(data,status=200)=>new Response(JSON.stringify(data),{status,headers:{'Content-Type':'application/json'}});
function fixture({unlocked=true,mail=true,auth=true,rate=false,target=other,wrongProject=false}={}){
 const calls=[];
 const env=k=>({SUPABASE_URL:wrongProject?'https://example.test':project,SUPABASE_ANON_KEY:'test-publishable',SUPABASE_SERVICE_ROLE_KEY:'server-test-key',GW_ADMIN_AUTH_MAIL_ENABLED:String(mail)})[k]||'';
 const handler=makeHandler({env,request:async(url,options)=>{const u=new URL(url),body=options.body?JSON.parse(options.body):null;calls.push({path:u.pathname,query:u.searchParams,options,body});assert.equal(u.origin,project);
  if(u.pathname==='/auth/v1/user')return auth?json(own):json({},401);
  if(u.pathname==='/rest/v1/rpc/gw_owner_session_touch')return json({unlocked});
  if(u.pathname==='/auth/v1/admin/users')return json({users:[own,other,{id:customer,is_anonymous:true}]});
  if(u.pathname==='/auth/v1/admin/users/'+customer)return json(target);
  if(u.pathname==='/auth/v1/invite'||u.pathname==='/auth/v1/recover')return rate?json({},429):json({access_token:'never-return'});
  throw Error('unexpected path');}});
 const submit=(d,{o=origin,a='Bearer signed.test.token'}={})=>handler(new Request(project+'/functions/v1/gw-admin-users',{method:'POST',headers:{origin:o,authorization:a,'Content-Type':'application/json'},body:JSON.stringify(d)}));
 return {calls,submit};
}
test('unauthorized and locked sessions cannot call Auth Admin',async()=>{for(const opts of [{unlocked:false},{auth:false},{wrongProject:true}]){const f=fixture(opts);const r=await f.submit({action:'list',page:1});assert.equal(r.status,403);assert.ok(!f.calls.some(c=>c.path.includes('/admin/')));}});
test('wrong origin denied without touching Auth',async()=>{const f=fixture();assert.equal((await f.submit({action:'list',page:1},{o:'https://example.test'})).status,403);assert.equal(f.calls.length,0);});
test('list only returns minimal user fields; auth key stays server-side',async()=>{const f=fixture();const r=await f.submit({action:'list',page:1});assert.equal(r.status,200);const d=await r.json();assert.equal(d.users.length,2);assert.equal(d.users[0].own,true);assert.equal(d.users[1].confirmed,true);assert.ok(!JSON.stringify(d).includes('never-return'));assert.equal(f.calls.at(-1).options.headers.apikey,'server-test-key');assert.equal(r.headers.get('Cache-Control'),'no-store');});
test('disabled mail gate blocks invites and reset',async()=>{const f=fixture({mail:false});for(const d of [{action:'invite',email:other.email,confirmed:true},{action:'reset',user_id:customer,confirmed:true}])assert.equal((await f.submit(d)).status,403);assert.ok(!f.calls.some(c=>/\/(recover|invite)$/.test(c.path)));});
test('invitation is explicit and uses fixed redirect; no provider token returned',async()=>{const f=fixture();assert.equal((await f.submit({action:'invite',email:other.email,confirmed:false})).status,400);const r=await f.submit({action:'invite',email:other.email,confirmed:true});assert.equal(r.status,200);assert.deepEqual(await r.json(),{accepted:true,action:'invite'});const c=f.calls.at(-1);assert.equal(c.path,'/auth/v1/invite');assert.equal(c.query.get('redirect_to'),origin+'/account-password.html');assert.deepEqual(c.body,{email:other.email});});
test('reset only to the stored email, cannot substitute arbitrary recipient',async()=>{const f=fixture();assert.equal((await f.submit({action:'reset',user_id:customer,email:'attacker@example.test',confirmed:true})).status,400);const r=await f.submit({action:'reset',user_id:customer,confirmed:true});assert.equal(r.status,200);const c=f.calls.at(-1);assert.equal(c.path,'/auth/v1/recover');assert.deepEqual(c.body,{email:other.email});assert.equal(c.options.headers.apikey,'test-publishable');assert.equal(c.query.get('redirect_to'),origin+'/account-password.html');});
test('owner protected; unconfirmed and banned users denied',async()=>{for(const d of [{action:'reset',user_id:owner,confirmed:true},{action:'invite',email:own.email,confirmed:true}]){const f=fixture();assert.equal((await f.submit(d)).status,400);assert.ok(!f.calls.some(c=>/\/(recover|invite)$/.test(c.path)));}for(const target of [{...other,email_confirmed_at:null},{...other,banned_until:'2099-01-01'},{...other,id:owner}]){const f=fixture({target});assert.equal((await f.submit({action:'reset',user_id:customer,confirmed:true})).status,400);assert.ok(!f.calls.some(c=>c.path.endsWith('/recover')));}});
test('provider rate limit reported without retry',async()=>{const f=fixture({rate:true});const r=await f.submit({action:'reset',user_id:customer,confirmed:true});assert.equal(r.status,429);assert.equal((await r.json()).error,'RATE_LIMIT');assert.equal(f.calls.filter(c=>c.path.endsWith('/recover')).length,1);});
