// Test limits and attribution using R640's disposable database and real sales RPC.
import fs from 'node:fs'
import {PGlite} from '@electric-sql/pglite'
import assert from 'node:assert/strict'
const db=new PGlite(),read=p=>fs.readFileSync(p,'utf8')
const source=read('integration/growth640.test.mjs')
const snippet=source.slice(source.indexOf('const fixture='),source.indexOf('if(process.argv'))
const rpc=await new Function('db','fs','read','assert','return (async()=>{'+snippet+';return rpc})()')(db,fs,read,assert)
await db.exec(`
insert into gewerkora_v2.jobs(id,kind,title,region,sector)
select ('65000000-0000-4000-8000-'||lpad(i::text,12,'0'))::uuid,case when i%5=0 then 'sos' else 'request' end,
'Test '||i,'Neuwied','Bau' from generate_series(1,100) i;
insert into gewerkora_v2.jobs(id,kind,title) select gen_random_uuid(),'information','Ausschreibung' from generate_series(1,500);
insert into gewerkora_v2.request_contacts(job_id,contact_email) select id,id::text||'@example.invalid' from gewerkora_v2.jobs where region='Neuwied';
`)
const board=()=>rpc('board'),active=b=>b.leads.filter(l=>l.info.region==='Neuwied')
const start=await board()
assert.equal(start.leads.length,101)
assert.equal(active(start).filter(l=>l.info.sos).length,20)
const config={name:'Batch',phase:'Neu',joiner:'all',groups:[{mode:'all',terms:[{field:'region',value:'Neuwied'},{field:'linked',value:'true'}]}],delay:0,days:1,step:1,minutes:20,escalate:1,limit:100,effect:'task'}
const confirm='yes',sim=await rpc('simulate',{confirm,config})
assert.equal(sim.hits.length,100)
const run=()=>rpc('run',{confirm})
assert.equal((await run()).processed,0)
await rpc('enable',{confirm,rule:sim.rule,rev:sim.rev})
assert.equal((await run()).processed,100)
assert.equal((await run()).processed,0)
const list=(await board()).items
assert.equal(new Set(list.map(x=>x.job)).size,100)
assert.equal(new Set(list.map(x=>x.task)).size,100)
const events=[]
for(let n=0;n<10;n++){
 const page=await rpc('log',{before:events.at(-1)?.id})
 events.push(...page.rows)
 if(page.rows.length<100)break
}
assert.equal(events.filter(e=>e.event==='applied').length,100)
assert.equal(new Set(events.map(e=>e.id)).size,events.length)
await db.exec("insert into case_numbers(job_id,code,kind) select id,title,'order' from gewerkora_v2.jobs where region='Neuwied'")
assert.equal(active(await board()).filter(l=>l.phase==='Gewonnen').length,100)
await db.close()
console.log('PASS 100 jobs, 500 public listings excluded, 100 unique assignments, replay, order conversion and log entries',events.length)
