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
if(process.argv.includes('--browser-fixture')){
 const io=(await import('node:readline')).createInterface({input:process.stdin})
 for await(const line of io){
  try{
   const {op,p}=JSON.parse(line)
   const result=await one('select public.gw_auto350($1,$2) r',[op,p])
   console.log(JSON.stringify({ok:true,result:result.r}))
  }catch(err){console.log(JSON.stringify({ok:false,message:err.message}))}
 }
}else{
assert.equal((await api()).scheduler,true)
assert.equal((await api()).templates.length,25)
assert.equal((await one("select has_function_privilege('anon','public.gw_auto350(text,jsonb)','execute') b")).b,false)
assert.equal((await one("select has_function_privilege('authenticated','gewerkora_erp.run350(boolean)','execute') b")).b,false)
assert.equal((await one("select has_table_privilege('authenticated','gewerkora_erp.inbox350','select') b")).b,false)
const r=await rule('reply')
assert.equal((await api('preview',r)).ready,1)
assert.equal((await api('preview',{...r,delay_h:500})).ready,0)
assert.equal((await api('preview',{...r,scope:'sos'})).ready,0)
assert.equal((await api()).items.length,0)
await assert.rejects(api('save',{...r,effect:'send'}),/config/)
await assert.rejects(api('save',{...r,max_day:1000}),/config/)
await raw("insert into gewerkora_erp.post29 values('"+firm+"','"+job+"',null,now()-interval '7 hours','Test','in')")
const initial=await tick()
assert.equal(initial.errors,0,JSON.stringify((await api()).history))
assert(initial.created>=5)
assert.equal((await tick()).created,0)
assert.equal(await count(),1)
assert.equal((await active('reply')).length,1)
assert.equal((await active('dunning')).length,1)
assert.equal((await active('budget')).length,1)
assert.equal((await active('invoice')).length,0)
assert.equal((await active('offer'))[0].info.spread,500)
const draft=(await active('reply'))[0]
await api('edit',{...draft,note:'Überarbeiteter Entwurf'})
await assert.rejects(api('approve',draft),/conflict/)
const edited=(await active('reply'))[0]
assert.equal(edited.note,'Überarbeiteter Entwurf')
await api('approve',edited)
assert.equal((await api('archive')).rows[0].state,'approved')
assert.equal((await tick()).created,0)
assert.equal((await one("select count(*)::int n from gewerkora_erp.post29 where kind='out'")).n,0)
const custom=await api('save',{...r,id:null,effect:'task',title:'Wiedervorlage ohne Doppelung'})
let cr=(await api()).rules.find(x=>x.id===custom.rule)
assert(!cr.enabled)
await api('toggle',cr)
await assert.rejects(api('toggle',cr),/conflict/)
await tick()
assert.equal(await count(),1)
assert.equal((await active('reply'))[0].task,firm)
await raw("insert into gewerkora_erp.candidate_case_events(job_id,candidate_id,kind,payload) values('"+job+"','"+firm+"','incoming','{}');update gewerkora_erp.bills100 set dispute=true")
await tick()
assert.equal((await active('reply')).length,0)
assert.equal((await active('dunning')).length,0)
const email=(await active('mail'))[0]
await assert.rejects(api('transfer',email),/stale/)
await api('approve',email)
const approved=(await api('archive')).rows.find(e=>e.id===email.id)
assert.equal((await api('transfer',approved)).message,firm)
await raw("insert into gewerkora_erp.post29 values(gen_random_uuid(),'"+job+"','"+firm+"',now(),'Test','out')")
await assert.rejects(api('transfer',approved),/stale/)
const waiting=await rule('waiting')
await api('toggle',waiting)
await api('stop',{rev:1,reason:'Teststopp'})
assert.equal((await tick()).blocked,true)
await assert.rejects(api('run'),/stopped/)
assert.equal((await one("select gewerkora_erp.automation_tick('scheduled') r")).r.blocked,true)
assert.equal((await one("select gewerkora_erp.workflow_auto_tick() r")).r.blocked,true)
await assert.rejects(one("select gewerkora_erp.workflow_apply(null,null,1,true)"),/stopped/)
await api('resume',{rev:2,reason:'Weiter'})
await raw("alter table gewerkora_v2.case_tasks add constraint testfail check (title not like '[Workflow]%')")
assert.equal((await tick()).errors,1)
assert.equal((await tick()).errors,0)
const err=(await active('waiting'))[0]
assert.equal(err.state,'error')
await raw("alter table gewerkora_v2.case_tasks drop constraint testfail")
await api('retry',err)
assert.equal(await count(),2)
assert.equal((await tick()).created,0)
await raw("update gewerkora_erp.inbox350 set created=now()-interval '5 days' where trigger_key='waiting'")
assert((await tick()).escalated>=1)
assert.equal((await tick()).escalated,0)
await raw("update gewerkora_v2.case_work set stage='done'")
await tick()
assert.equal((await active('waiting')).length,0)
await raw("update gewerkora_billing.issuer_profile set issuance_enabled=true")
assert.equal((await tick()).blocked,true)
await assert.rejects(api(),/session/)
await raw("update gewerkora_billing.issuer_profile set issuance_enabled=false;update auth.users set banned_until=now()+interval '1 day'")
await assert.rejects(api(),/session/)
assert.equal((await tick()).blocked,true)
console.log('PASS R350 · staging, templates, preview, scope, task reuse, drafts, controls, finance, stale state, retry, escalation, stop, permissions')
}
await db.close()
