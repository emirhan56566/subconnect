// Use the original R190 fixture and number allocation in isolated PGlite.
import fs from 'node:fs'
import assert from 'node:assert/strict'
const fixture=fs.readFileSync('integration/master190.test.mjs','utf8').split('const call=')[0]
const db=await Function('return (async(PGlite,fs,baseImport)=>{'+fixture.slice(fixture.indexOf('const db='))+';return db})')()((await import('@electric-sql/pglite')).PGlite,fs)
await db.exec(`
create function gewerkora_erp.owner350() returns uuid language sql as $$select user_id from gewerkora_v2.owner_identity$$;
alter table gewerkora_v2.jobs add region text,add status text default 'open',add currency text default 'EUR',add budget_cents bigint default 40000,add created_at timestamptz default now();
create table gewerkora_erp.case_numbers(job_id uuid,kind text);
insert into gewerkora_erp.case_numbers values(auth.uid(),'order');
create function gewerkora_erp.internal540(uuid) returns boolean language sql as $$select $1=auth.uid() and not gewerkora_erp.is_pilot_case($1)$$;
create or replace function gewerkora_erp.case_number_info(uuid) returns jsonb language sql as $$select '{"order_number":"AU-1"}'::jsonb$$;
create table gewerkora_v2.customer_messages(job_id uuid,from_owner boolean,body text,created_at timestamptz);
insert into gewerkora_v2.customer_messages values(auth.uid(),false,'Muster',now());
alter table gewerkora_erp.bills100 add delivery280 text;
`)
await db.exec(fs.readFileSync('integration/crm550.sql','utf8'))
const call=async(op,p={})=>(await db.query('select public.gw_crm550($1,$2) r',[op,p])).rows[0].r
const job='11111111-1111-4111-8111-111111111111'
const d={name:'Test AG',category:'Geschäft',segment:'A',email:'a@example.org',people:[{name:'Lisa',phone:'+49 151 1234567'}],sites:[{label:'Lager',address:'Haus 7'}]}
const {code}=await call('save',{d})
assert.equal(code,'KD-000001')
const pk={code,rev:1}
const detail=()=>call('detail',{code})
assert.equal((await detail()).available.length,1)
assert.equal((await detail()).members[0].d.people[0].name,'Lisa')
await assert.rejects(call('save',{d:{...d,people:[{email:'xx'}]}}),/person/)
const b={...d,name:'Test Max',category:'Privat',email:'',people:[],phone:'01511234567'}
assert.deepEqual((await call('save',{d:b})).duplicates,[code])
const {code:source}=await call('save',{d:b,separate:'yes'})
assert.deepEqual((await detail()).matches[0].reasons,['Telefon'])
await call('note',{code:source,rev:1,body:'Rückruf',channel:'Telefon',due:'2026-12-27'})
await call('link',{code:source,rev:1,job,confirm:'yes'})
await assert.rejects(call('link',{...pk,job,confirm:'yes'}),/linked/)
assert.equal((await call('list',{job})).job.code,source)
const merge={...pk,source,version:1,body:'Testbeleg',confirm:source}
await assert.rejects(call('merge',{...merge,confirm:'no'}))
await assert.rejects(call('merge',{...merge,version:2}))
await call('merge',merge)
assert.equal((await call('list',{job})).job.code,code)
const info=await detail()
assert.equal(info.available.length,0)
assert.equal(info.value.orders,1)
assert.equal(info.value.budget,40000)
assert.equal(info.value.paid,null)
assert.equal(info.jobs[0].code,source)
assert.equal(info.members.length,2)
assert(info.history.some(x=>x.body==='Muster'))
const id=info.history.find(x=>x.due).id
await call('done',{...pk,id})
await assert.rejects(call('done',{...pk,id}))
await assert.rejects(call('save',{code:source,rev:1,d}))
await db.query(`update gewerkora_erp.bills100 set doc=$1,state='sent',gross=5000,credit=1000,paid=3000 where job=auth.uid()`,[{recipient190:'buyer',number190:source}])
assert.equal((await detail()).value.open,1000)
await db.exec("update gewerkora_erp.bills100 set dispute=true")
assert.equal((await detail()).value.bills,0)
await call('save',{...pk,d:{...d,segment:'B'}})
await assert.rejects(call('save',{...pk,d}),/conflict/)
const rows=[b,{...b,name:'Name Neu',phone:'4444444'},{...b,name:'Name Neu',phone:'5555555'}]
const skip=(await call('preview',{rows})).result.map(r=>r.skip)
assert.deepEqual(skip,[true,false,true])
await assert.rejects(call('import',{rows,skip:[],confirm:'yes'}),/preview/)
assert.equal((await call('export')).rows.length,2)
assert.equal((await call('import',{rows,skip,confirm:'yes'})).saved,1)
assert.equal((await call('export')).rows.length,3)
await db.exec("create or replace function gewerkora_erp.is_pilot_case(uuid) returns boolean language sql as $$select true$$")
await assert.rejects(call('list',{job}),/scope/)
assert.equal((await detail()).jobs.length,0)
await db.exec('set role anon')
await assert.rejects(call('list'),/permission/)
await db.exec('reset role;delete from gewerkora_v2.owner_identity')
await assert.rejects(call('list'),/owner/)
await db.close()
console.log('PASS CRM R550 · R190, multiple contacts, duplicate match, merge, timeline, reminders, value, import rollback, pilot, owner')

