// Run the migration in disposable PostgreSQL with synthetic data only.
import {PGlite} from '@electric-sql/pglite'
import {readFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const db=new PGlite()
const id=i=>'00000000-0000-4000-8000-'+String(i).padStart(12,'0')
const owner=id(90),job=id(1)
await db.exec(`
set time zone 'Europe/Berlin';
create role authenticated;create role anon;create role service_role;
create schema auth;create schema gewerkora_admin_security;
create schema gewerkora_v2;create schema gewerkora_erp;
grant usage on schema gewerkora_erp to authenticated;
set search_path=gewerkora_erp,public;
create function auth.uid() returns uuid language sql as $$select current_setting('fixture.uid',true)::uuid$$;
create function owner350() returns uuid language sql as $$select '${owner}'::uuid$$;
create function gewerkora_admin_security.require_lease() returns void language plpgsql as $$
begin if current_setting('fixture.lease',true) is distinct from 'yes' then raise exception 'missing lease'; end if;end$$;
create table gewerkora_v2.jobs(id uuid,title text,sector text,kind text,status text);
create table gewerkora_v2.test_request_details(job_id uuid,trade text);
create table case_list_disposition(job_id uuid,state text);
create table call_sessions(job_id uuid,actor_id uuid,payload jsonb,ended_at timestamptz,updated_at timestamptz,id bigint);
create table gewerkora_v2.case_tasks(id uuid,job_id uuid,done_at timestamptz,due_on date,title text);
create table process_task_links(job_id uuid,task_id uuid,step_key text);
create table process_events(id int,job_id uuid,due_on date,step_key text,action text);
create table bills100(job uuid,actor uuid,state text,due date,gross bigint,credit bigint,paid bigint);
create function task_dependencies(uuid) returns table(task_id uuid,prerequisite_id uuid,active bool) language sql as $$
select '${id(11)}'::uuid,'${id(12)}'::uuid,true$$;
create function is_pilot_case(uuid) returns bool language sql as $$select $1='${id(3)}'$$;
create function case_number_info(uuid) returns jsonb language sql as $$select '{}'::jsonb$$;
create function status170(uuid,jsonb,uuid) returns jsonb language sql as $$select $2$$;
create function process_state(uuid) returns jsonb language sql as $$
select jsonb_build_object('finished170',$1='${id(5)}','steps',case when $1='${job}' then
 jsonb_build_array(jsonb_build_object('key','contact','title','Kontakt','waiting',true,'done',false,'phase_no',1,'task',jsonb_build_object('due_on',current_date))) else '[]'::jsonb end)$$;
insert into gewerkora_v2.jobs values
${[1,2,3,4,5,6].map(i=>"('"+id(i)+"','Vorgang "+i+"','trade','"+(i===2?'sos':'request')+"','"+(i===6?'cancelled':'open')+"')").join(',')};
insert into case_list_disposition values ('${id(4)}','archive');
insert into gewerkora_v2.case_tasks select id,id,null,current_date-1,'Prüfung' from gewerkora_v2.jobs where id<>'${job}';
insert into gewerkora_v2.case_tasks values ('${id(11)}','${job}',null,current_date,'Rückruf'),('${id(12)}','${job}',null,current_date+1,'Vorprüfung'),('${id(13)}','${job}',now(),current_date-6,'Bereits erledigt');
insert into process_task_links values ('${job}','${id(11)}','contact');
insert into process_events values (1,'${job}',current_date-5,'contact','waiting'),(2,'${job}',current_date-3,'contact','waiting');
insert into bills100 values ('${job}','${owner}','sent',current_date-1,300,50,100),('${job}','${owner}','sent',current_date-1,300,50,250);
insert into call_sessions values ('${job}','${owner}','{"contact":{"status":"applied","data":{"phone":"private"}},"extra":{"status":"draft","data":{"catalog":"Dach"}}}',now(),now(),1),('${job}','${id(91)}','{"contact":{"status":"conflict"}}',null,now(),2);
`)
await db.exec(readFileSync(new URL('./guide560.sql',import.meta.url),'utf8'))
const get=async(job=null)=>(await db.query('select public.gw_guide560($1) guide',[job])).rows[0].guide
await db.exec("set role anon")
await assert.rejects(get(),/permission denied/)
await db.exec("set role authenticated")
await assert.rejects(get(),/R560 owner/)
await db.exec("set fixture.uid='"+id(91)+"'")
await assert.rejects(get(job),/R560 owner/)
await db.exec("set fixture.uid='"+owner+"'")
await assert.rejects(get(),/missing lease/)
await db.exec("set fixture.lease='yes'")
for(const i of [3,4])await assert.rejects(get(id(i)),/R560 scope/)
const fields=await get(job)
assert.equal(fields.tasks.length,2)
assert.deepEqual(fields.tasks[0].before,['Vorprüfung'])
assert.equal(fields.sections.contact.status,'applied')
assert.equal(fields.sections.contact.data,null)
assert.equal(fields.sections.extra.data.catalog,'Dach')
assert.equal(fields.sections.extra.active,false)
const {rows}=await get()
assert.deepEqual(rows.map(x=>[x.step,x.level,x.days]),[['contact',2,3],['tasks',2,1],['paid',1,1],['contact',0,0]])
assert.equal(rows[0].due,fields.waiting.contact)
assert.equal(rows[1].id,id(2))
await db.exec("reset role;update gewerkora_erp.process_events set due_on=current_date where id=2;set role authenticated")
assert.equal((await get()).rows.length,3)
await db.close()
console.log('PASS R560 · owner, lease, pilot, archive, calls, dependencies, SOS, deadlines, duplicate dates, paid and closed cases')
