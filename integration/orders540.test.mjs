// Real R100 and R170 code, isolated database with synthetic records.
import fs from 'node:fs'
const load=n=>fs.readFileSync('integration/'+n,'utf8')
const initial=load('finance100.test.mjs').split("let b=null,v=null")[0].replace("'pilot',true","'pilot',false")
const r170=load('close170.test.mjs').split('const fixture=`')[1].split('`')[0]
const extra=`
create function gewerkora_admin_security.owner_session() returns uuid language sql as $$select auth.uid()$$;
create function gewerkora_erp.owner350() returns uuid language sql as $$select auth.uid()$$;
create function gewerkora_admin_security.mfa_state(uuid) returns jsonb language sql as $$select '{"aal2":true}'::jsonb$$;
create table gewerkora_admin_security.action_leases(session_id uuid,actor_id uuid,last_activity timestamptz,opened_at timestamptz);
insert into gewerkora_admin_security.action_leases values(auth.uid(),auth.uid(),now(),now());
alter table gewerkora_erp.bills100 add column delivery280 text default 'confirmed';
alter table gewerkora_erp.case_numbers add column assigned_at timestamptz default now(),add column code text default 'AU-001';
create function gewerkora_erp.case_number_info(uuid) returns jsonb language sql as $$select jsonb_build_object('order_number',code,'inquiry_number','AN-555') from gewerkora_erp.case_numbers where job_id=$1$$;
create function gewerkora_erp.task_dependencies(uuid) returns table(task_id uuid,prerequisite_id uuid,active boolean) language sql as $$select null::uuid,null::uuid,true where false$$;
create table gewerkora_v2.jobs(id uuid primary key, title text, sector text, region text, kind text, status text, public_description text,budget_cents bigint);
insert into gewerkora_v2.jobs values(auth.uid(),'Umbau','Elektro','Bonn','request','pending','Küche',1000);
insert into gewerkora_v2.jobs values('22222222-2222-4222-8222-222222222222','Haus','Maler','Köln','sos','pending','Haus',2000);
insert into gewerkora_erp.case_numbers(job_id,kind,code) select id,'order','AU-002' from gewerkora_v2.jobs where id<>auth.uid();
create table gewerkora_v2.case_work(job_id uuid primary key,priority text,stage text,followup_on date,next_action text,updated_by uuid,updated_at timestamptz);
create table gewerkora_v2.case_tasks(id uuid default gen_random_uuid(),job_id uuid,title text,created_at timestamptz default now(),created_by uuid,due_on date,done_at timestamptz);
create table gewerkora_v2.request_contacts(job_id uuid,contact_name text,contact_email text,contact_phone text);
create table gewerkora_erp.process_schedules(job_id uuid,end_on date);
create table gewerkora_erp.process_events(id int,job_id uuid,created_at timestamptz,actor_id uuid,action text,step_key text);
create table gewerkora_erp.order_doc_versions(id int,job_id uuid,created_at timestamptz,actor_id uuid,kind text,state text);
create table gewerkora_erp.case_file_events(id int,job_id uuid,created_at timestamptz,actor_id uuid,kind text);
create table gewerkora_erp.task_dependency_events(id int,job_id uuid,created_at timestamptz,actor_id uuid,active boolean,reason text);
create table gewerkora_erp.workflow_runs(id int,job_id uuid,created_at timestamptz,actor_id uuid);
create table gewerkora_v2.case_candidates(job_id uuid);
create table gewerkora_erp.post29(id int,job uuid,created timestamptz,actor uuid,kind text);
create table gewerkora_erp.log26(id int,job uuid,created timestamptz,actor uuid,op text);
create table gewerkora_v2.case_notes(id int,job_id uuid,created_at timestamptz,actor uuid);
create table gewerkora_v2.audit_log(id int,entity_id uuid,created_at timestamptz,actor uuid,action text);
alter table gewerkora_erp.support_events add column created_at timestamptz,add column actor_id uuid;
`
const checks=`
const id='11111111-1111-4111-8111-111111111111'
const rpc=async(op,p={})=>(await db.query('select public.gw_orders540($1,$2) r',[op,p])).rows[0].r
const info=()=>rpc('case',{id})
assert.equal((await rpc('list')).total,2)
assert.equal((await rpc('list',{query:'au-001'})).total,1)
await rpc('save',{name:'Woche',priority:'high',filter:'week'})
assert.equal((await rpc('list')).views[0].config.filter,'week')
await rpc('drop',{name:'Woche'})
assert.equal((await rpc('list')).views.length,0)
const items=(await rpc('list')).rows.map(({id,stamp})=>({id,stamp}))
const bulk={priority:'high',items,reason:'Terminprüfung'}
await assert.rejects(rpc('bulk',{...bulk,items:[items[0],{...items[1],stamp:'bad'}]}),/conflict/)
assert.equal((await rpc('list',{priority:'high'})).total,0)
assert.equal((await rpc('bulk',bulk)).saved,2)
await assert.rejects(rpc('bulk',bulk),/conflict/)
assert.equal((await rpc('list',{priority:'high'})).total,2)
assert((await rpc('history',{id})).some(x=>x.event==='bulk'))
await db.exec("insert into gewerkora_v2.case_tasks(job_id,title,due_on) values(auth.uid(),'A',current_date-2)")
assert.equal((await rpc('list',{filter:'late'})).total,1)
assert.equal((await info()).tasks.length,1)
assert.equal((await rpc('arm',{id,confirm:'yes'})).state,'waiting')
await read();await act('commission');await act('settle')
assert(!(await read()).finished)
await db.exec("update gewerkora_v2.case_tasks set done_at=now()")
assert((await read()).finished)
assert(!(await info()).armed)
assert((await info()).history.some(x=>x.event==='automatic'))
assert.equal((await rpc('list',{filter:'done'})).total,1)
await act('reopen170',{reason:'Nachtrag'})
assert(!(await read()).finished)
assert.equal((await rpc('list',{filter:'reopened'})).total,1)
await db.exec("insert into gewerkora_erp.support_tickets values(1,auth.uid())")
assert.equal((await rpc('arm',{id,confirm:'yes'})).state,'waiting')
await rpc('off',{id})
await db.exec("delete from gewerkora_erp.support_tickets")
assert.equal((await rpc('arm',{id,confirm:'yes'})).state,'done')
await db.exec("insert into gewerkora_erp.case_list_disposition values(auth.uid(),'archived')")
await assert.rejects(info(),/scope/)
await db.exec("set role anon")
await assert.rejects(rpc('list'),/permission denied/)
await db.exec("reset role;delete from gewerkora_admin_security.action_leases")
await assert.rejects(rpc('list'),/access/)
await db.close()
console.log('PASS R540: search, views, rollback, stale writes, history, deadlines, task and support guards, automatic completion, reopen, archive, access')
`
const src=initial.replace("'@electric-sql/pglite'",JSON.stringify(import.meta.resolve('@electric-sql/pglite')))+
 "\nawait db.exec("+JSON.stringify(r170+load('close170.sql')+extra+load('orders540.sql'))+")\nlet b=null,v=null\n"+
 load('finance100.test.mjs').split('let b=null,v=null')[1].split('\nawait read()')[0]+checks
try{await import('data:text/javascript;base64,'+Buffer.from(src).toString('base64'))}
catch(e){console.error(e.message,e.where?.slice(0,350),e.detail,e.query?.slice(0,130));process.exitCode=1}
