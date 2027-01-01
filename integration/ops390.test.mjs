// Local, isolated PostgreSQL fixture. No network or hosted credentials.
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {PGlite} from '@electric-sql/pglite'
const db=new PGlite()
const raw=async s=>db.exec(s)
const one=async(s,params=[])=>(await db.query(s,params)).rows[0]
const actor='10000000-0000-4000-8000-000000000001'
const job='20000000-0000-4000-8000-000000000002'
const firm='30000000-0000-4000-8000-000000000003'
await raw("create role anon;create role authenticated;create role service_role;create schema auth;create schema gewerkora_v2;create schema gewerkora_erp;create schema gewerkora_billing;create schema gewerkora_admin_security;create schema cron;")
const fixture=fs.readFileSync('integration/auto350.fixture.sql','utf8').replaceAll('@actor',actor).replaceAll('@job',job).replaceAll('@firm',firm)
await raw(fixture)
await raw(fs.readFileSync('integration/auto350.sql','utf8'))
const api=async(op='read',p={})=>(await one('select public.gw_auto350($1,$2) r',[op,{confirm:'yes',...p}])).r
const tick=async()=>(await one('select gewerkora_erp.run350(false) r')).r
const rule=async k=>(await api()).rules.find(r=>r.trigger_key===k)
const active=async k=>(await api()).items.filter(i=>i.trigger_key===k)
const count=async()=>(await one('select count(*)::int n from gewerkora_v2.case_tasks')).n
const member='40000000-0000-4000-8000-000000000004',second='50000000-0000-4000-8000-000000000005',peer='60000000-0000-4000-8000-000000000006'
const role=uid=>raw("create or replace function auth.uid() returns uuid language sql as $$select '"+uid+"'::uuid$$;")
await raw(fs.readFileSync('integration/ops390.fixture.sql','utf8').replaceAll('@member',member).replaceAll('@second',second).replaceAll('@job',job).replaceAll('@firm',firm).replaceAll('@peer',peer))
try{await raw(fs.readFileSync('integration/ops390.sql','utf8'))}catch(e){console.error(e.message,e.where,e.position,e.internalQuery?.slice(-170));process.exit(1)}
await raw(fs.readFileSync('integration/team400.sql','utf8'))
const call=async(op,p={})=>(await one('select public.gw_ops390($1,$2) r',[op,{confirm:'yes',rev:0,...p}])).r
await tick()
if(process.argv.includes('--browser-fixture')){
 // The scoring fixture requires a completed, fully paid local test order.
 if(process.argv.includes('--completed-order'))await raw("update gewerkora_erp.bills100 set paid=gross,finished='test'")
 const io=(await import('node:readline')).createInterface({input:process.stdin})
 for await(const line of io){
  try{
   const {op,p}=JSON.parse(line)
   if(op==='fixture_member'){await role(member);console.log(JSON.stringify({ok:true,result:true}));continue}
   const result=await one('select public.gw_ops390($1,$2) r',[op,p])
   console.log(JSON.stringify({ok:true,result:result.r}))
  }catch(err){console.log(JSON.stringify({ok:false,message:err.message}))}
 }
}else{
for(const op of ['home','inbox','partners','files','finance'])await call(op)
assert.equal((await one("select has_function_privilege('anon','public.gw_ops390(text,jsonb)','execute') b")).b,false)
assert.equal((await one("select has_table_privilege('authenticated','gewerkora_erp.scans390','select') b")).b,false)
const home=await call('home')
assert.equal(home.people.length,2)
assert.equal((await call('rights',{job,person:member})).rights.length,35)
const grant={person:member,active:'yes',version:1,start:home.today,until:home.today}
await assert.rejects(call('permit',{...grant,until:'2001-01-01'}),/period/)
await call('permit',grant)
await assert.rejects(call('permit',grant),/changed/)
assert.equal((await call('rights',{job,person:member})).rights[27].route,false)
assert.equal(home.people[0].passed,true)
assert.equal(home.people[0].finance,false)
assert.equal(home.people[0].mail,true)
const route={rule_version:(await rule('reply')).rev,rule:(await rule('reply')).id,active:'yes',priority:'all',timing:'all',minutes:4}
assert.equal((await call('preview',route)).rows[0].person,member)
await raw("update gewerkora_erp.team26 set cfg=cfg||jsonb_build_object('deputy','"+second+"','start','"+home.today+"','end','"+home.today+"') where uid='"+member+"'")
assert.equal((await call('preview',route)).rows[0].person,null)
await call('permit',{...grant,person:second})
assert.equal((await call('preview',route)).rows[0].person,second)
await raw("update gewerkora_erp.team26 set cfg=cfg-'deputy' where uid='"+member+"'")
assert.equal((await call('preview',{...route,priority:'urgent'})).rows[0].person,null)
assert.equal((await call('inbox')).rows.length,0)
await call('route',route)
assert.equal((await call('changes',{kind:'route',ref:String(route.rule)})).rows.length,1)
await role(second)
await assert.rejects(call('home'),/role/)
assert.equal((await call('inbox')).rows.length,0)
await role(member)
const t=(await call('inbox')).rows[0]
assert.ok(t)
await raw("update gewerkora_erp.rules350 set rev=rev+1 where trigger_key='reply'")
assert.equal((await call('inbox')).rows.length,0)
await role(actor)
await assert.rejects(call('route',{...route,rev:1}),/R400 rule/)
await call('route',{...route,rev:1,rule_version:route.rule_version+1})
await role(member)
assert.equal((await call('inbox')).rows.length,1)
await assert.rejects(call('file',{ref:'d:'+firm}),/role/)
await assert.rejects(call('route',route),/role/)
await raw("update gewerkora_erp.team26 set version=2 where uid=auth.uid()")
assert.equal((await call('inbox')).rows.length,0)
await assert.rejects(call('done',{item:t.id,version:t.version}),/changed/)
await raw("update gewerkora_erp.team26 set version=1")
await call('done',{item:t.id,version:t.version})
await assert.rejects(call('done',{item:t.id,version:t.version}),/changed/)
await role(actor)
assert.equal((await call('home')).minutes,4)
const transfer={person:member,target:second,assigned:home.people[0].assigned,reason:'Wechsel',version:1}
await assert.rejects(call('handover',{...transfer,assigned:[]}),/changed/)
await call('handover',transfer)
assert.equal((await call('home')).people[1].assigned.length,1)
const docs={job,title:'Leistung',category:'Angebot',size:256,body:'Renovierung im Bad'}
await assert.rejects(call('scan',{...docs,image:'YWJj'}),/image/)
const {file}=await call('scan',docs)
const ref='s:'+file
await call('scan',{...docs,file,rev:1,body:'Renovierung der Garage'})
await assert.rejects(call('scan',{...docs,file,rev:1}),/changed/)
assert.equal((await call('files',{q:'Bad'})).rows.length,0)
const row=(await call('files',{q:'Garage'})).rows[0]
assert.equal((await call('file',{ref})).versions.length,2)
await call('archive',{ref,stamp:row.stamp,state:'archived',hold:'yes',until:home.today,note:'Test'})
await assert.rejects(call('scan',{...docs,file,rev:2}),/changed/)
assert.equal((await call('files',{archived:'archived'})).rows.length,1)
const firmData={partner:firm,note:'Test'}
await call('capacity',{...firmData,slots:2,day:home.today,km:70,lat:50.4,lon:7.5})
await call('check',{...firmData,state:'blocked'})
assert.equal((await call('partners')).rows[0].held,true)
await call('alias',{partner:peer,canonical:firm,note:'Gleiche Firma'})
assert.equal((await call('partners')).rows[1].held,true)
await assert.rejects(call('alias',{...firmData,canonical:peer}),/duplicate/)
await assert.rejects(call('score',{...firmData,job,score:4}),/score/)
await raw("update gewerkora_erp.bills100 set paid=gross,finished='test'")
await call('score',{...firmData,job,score:4})
await assert.rejects(raw("update gewerkora_erp.bills100 set num='Override'"),/number/)
await assert.rejects(raw("update gewerkora_erp.bills100 set state='review',gross=1"),/amount/)
await raw("update gewerkora_erp.bills100 set state='review'")
await raw("insert into gewerkora_erp.links190 values(auth.uid(),'"+job+"','buyer','KD-1')")
await assert.rejects(raw("update gewerkora_erp.bills100 set state='approved'"),/link/)
await raw("delete from gewerkora_erp.links190;update gewerkora_erp.bills100 set state='approved'")
await raw("update gewerkora_billing.issuer_profile set issuance_enabled=true")
await assert.rejects(call('home'),/session/)
console.log('PASS R390 · grants, revocation, inbox, preview, versions, handover, roles, search, archive, partner holds, conflicts and bill checks')
}
