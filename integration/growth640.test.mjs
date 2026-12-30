import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {createInterface} from 'node:readline'
const db=new PGlite(),read=p=>fs.readFileSync(p,'utf8')
const fixture=read('integration/studio600.test.mjs').split('\nconst rpc=')[0]
await new Function('db','fs','read','return (async()=>{'+fixture.slice(fixture.indexOf('const fixture='))+'})()')(db,fs,read)
const once=async(sql,v=[])=>(await db.query(sql,v)).rows[0]
const job=(await once('select auth.uid() id')).id
await db.exec(`
create schema cron;
create table cron.job(jobname text,active boolean);
insert into cron.job values('gw-erp-growth640',true);
alter table marketing_versions add actor uuid, add saved_at timestamptz default now();
alter table switch350 add singleton boolean default true;
insert into marketing_versions(rev,snapshot) values(1,'{"ads":[],"channels":[{"id":"c0","name":"Musterkanal"}],"config":[{"budget":500,"reserve":50}],"plans":[],"leads":[],"costs":[],"history":[]}');
create function open580(uuid) returns boolean language sql as $$select true$$;
create function allow580(uuid,uuid,int) returns boolean language sql as $$select ready390($1) and $3=1$$;
create function away580(uuid,date) returns boolean language sql as $$select false$$;
`)
const network=read('integration/network580.sql')
await db.exec(network.slice(network.indexOf('create table gewerkora_erp.work580'),network.indexOf('create index work580_person')))
await db.exec(read('integration/growth640.sql').split('-- Scheduler')[0])
const rpc=async(op,p={},name='gw_growth640')=>{
 assert(['gw_growth640','gw_studio600'].includes(name))
 return (await once('select public.'+name+'($1,$2) r',[op,p])).r
}
if(process.argv.includes('--browser-fixture')){
 for await(const line of createInterface({input:process.stdin})){
  try{const {op,p,name}=JSON.parse(line);console.log(JSON.stringify(await rpc(op,p,name)))}catch(e){console.log(JSON.stringify({error:e.message}))}
 }
 process.exit()
}
const board=()=>rpc('board'),confirm='yes'
const save=async(op,p={})=>rpc(op,{confirm,rev:(await board()).rev,...p})
const initial=await board(),date=initial.day
assert.equal(initial.leads[0].score,50)
await save('campaign',{name:'Kampagne',channel:'c0',state:'Entwurf',date})
const ad=(await board()).board.ads[0].id
await save('cost',{ad,note:'Testbeleg',date,cents:1500})
await assert.rejects(save('cost',{ad,note:'Testbeleg',date,cents:1500}),/cost/)
const budget={month:date.slice(0,7),cents:10000,reserve:1000,parts:{[ad]:9500}}
await assert.rejects(save('budget',budget),/budget/)
await save('budget',{...budget,reserve:500})
const lead={code:job,name:'Testanfrage',phase:'Neu',ad,need:'yes',timing:'yes',budgetOk:'yes',cents:23000}
await save('lead',lead)
assert.equal((await board()).leads[0].score,100)
await assert.rejects(save('lead',{...lead,rev:1}),/stale/)
await assert.rejects(save('lead',{...lead,phase:'Verloren'}),/lead/)
const config={name:'Erstkontakt',phase:'Neu',joiner:'all',groups:[{mode:'any',terms:[{field:'score',value:'90'},{field:'sos',value:'true'}]},{mode:'all',terms:[{field:'linked',value:'true'}]}],delay:0,days:1,step:1,minutes:20,escalate:1,limit:10,effect:'task'}
const sim=await save('simulate',{config})
assert.equal(sim.hits.length,1)
const run=()=>rpc('run',{confirm})
assert.equal((await run()).processed,0)
const enable=({rule,rev})=>rpc('enable',{rule,rev,confirm})
await enable(sim)
await assert.rejects(enable(sim),/stale/)
await db.exec('update switch350 set stopped=true')
assert((await run()).blocked)
await db.exec('update switch350 set stopped=false')
assert.equal((await run()).processed,1)
assert.equal((await run()).processed,0)
assert.equal((await once('select count(*)::int n from work580')).n,1)
for(let i=1;i<=2;i++){
 await db.exec("update actions640 set next_at=now()-interval '1 minute'")
 assert.equal((await run()).escalated,1)
 assert.equal((await board()).items[0].level,i)
}
await db.exec("update work580 set state='done'")
await run()
assert.equal((await board()).items.length,0)
const bad=await save('simulate',{config:{...config,step:2}})
assert.equal(bad.hits[0].eligible,false)
await enable(bad)
for(let i=1;i<=3;i++){
 await db.exec("update actions640 set next_at=now() where state='error'")
 assert.equal((await run()).errors,1)
}
const failed=(await board()).items[0]
assert.equal(failed.state,'failed')
await rpc('retry',{item:failed.id,tries:3,state:'failed',note:'Geprüft',confirm})
assert.equal((await run()).errors,1)
await enable(await save('simulate',{config:{...config,effect:'advance'}}))
assert.equal((await run()).processed,1)
assert.equal((await board()).leads[0].phase,'Prüfung')
assert((await rpc('log')).rows.length>=18)
const extra=await save('lead',{name:'Manuell',phase:'Neu',cents:0,person:'Test',email:'lead@example.org'})
assert.equal((await rpc('contact',extra)).email,'lead@example.org')
assert(!JSON.stringify(await board()).includes('lead@example.org'))
await db.exec("set role authenticated")
await assert.rejects(db.exec("select * from actions640"),/permission/)
await db.exec('reset role;update gewerkora_v2.owner_identity set user_id=gen_random_uuid()')
await assert.rejects(board(),/session/)
console.log('PASS R640 · scoring, campaigns, budget, controls, simulation, stop, assignment, escalation, retry, transitions, log, access')
