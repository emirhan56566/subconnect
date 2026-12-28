import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const db=new PGlite(), admin='11111111-1111-4111-8111-111111111111', staff='22222222-2222-4222-8222-222222222222',pilot='33333333-3333-4333-8333-333333333333'
const sql=s=>db.exec(s)
const get=async (q='select public.gw_live520() as data',args=[])=>(await db.query(q,args)).rows[0].data
await sql(`
create role anon;create role authenticated;create role service_role;
create schema gewerkora_erp;create schema gewerkora_v2;create schema gewerkora_admin_security;create schema auth;create schema realtime;
set search_path=gewerkora_erp,public;
create function auth.uid() returns uuid language sql as $$select current_setting('fixture.uid')::uuid$$;
create function auth.jwt() returns jsonb language sql as $$select '{"aal":"aal2"}'::jsonb$$;
create function gewerkora_admin_security.owner_session() returns uuid language sql as $$select auth.uid()$$;
create function gewerkora_admin_security.mfa_state(uuid) returns jsonb language sql as $$select jsonb_build_object('aal2',current_setting('fixture.mfa'))$$;
create table gewerkora_admin_security.action_leases(actor_id uuid,session_id uuid,last_activity timestamptz,opened_at timestamptz);
create function owner350() returns uuid language sql as $$select '${admin}'::uuid$$;
set fixture.uid='${admin}';set fixture.mfa='true';
insert into gewerkora_admin_security.action_leases values(auth.uid(),auth.uid(),now(),now());
create table realtime.messages(extension text,topic text,payload jsonb);
alter table realtime.messages enable row level security;
create function realtime.topic() returns text language sql as $$select 'gw520:'||auth.uid()$$;
create function realtime.send(jsonb,text,text,boolean) returns void language sql as $$insert into realtime.messages values('broadcast',$3,$1)$$;
create table gewerkora_v2.jobs(id uuid,kind text,region text);
create table gewerkora_v2.postal_places(postal_code text,lat float8,lon float8);
create table gewerkora_v2.staff_members(user_id uuid,display_name text,active bool);
create table gewerkora_v2.case_tasks(id uuid,created_at timestamptz,done_at timestamptz,job_id uuid,created_by uuid);
create table case_list_disposition(job_id uuid,state text);
create table pilot_intake_log(job_id uuid,created_at timestamptz);
create function is_pilot_case(uuid) returns boolean language sql as $$select exists(select from gewerkora_erp.pilot_intake_log where job_id=$1)$$;
create table case_numbers(job_id uuid,kind text,assigned_at timestamptz,code text,source text);
create table process_events(id bigint,job_id uuid,action text,actor_id uuid,created_at timestamptz);
create table log26(id bigint,job uuid,op text,actor uuid,created timestamptz);
create table lots55(id uuid,job uuid,actor uuid,created timestamptz);
create table trail29(id bigint,msg uuid,actor uuid,created timestamptz,state text);
create table post29(id uuid,job uuid,body text);
create table case_file_events(id bigint,job_id uuid,kind text,actor_id uuid,created_at timestamptz);
create table workflow_runs(id uuid,job_id uuid,actor_id uuid,created_at timestamptz);
create table audit350(id bigint,item bigint,op text,actor uuid,at timestamptz);
create table inbox350(id bigint,job uuid);
create table watch480(item text,job uuid,actor uuid,since timestamptz);
create table events100(id bigint,bill bigint,op text,at timestamptz,actor uuid,payload jsonb);
create table bills100(id bigint,job uuid,actor uuid);
create table switch350(stopped bool,last_tick timestamptz,singleton bool);
insert into switch350 values(false,now(),true);
`)
await sql(fs.readFileSync('integration/live520.sql','utf8'))
assert.deepEqual((await get()).events,[])
await sql(`
insert into gewerkora_v2.jobs values(auth.uid(),'direct','56564 Neuwied'),('${pilot}','sos','Berlin'),('${staff}','external','Berlin');
insert into gewerkora_v2.postal_places values('56564',50.43,7.47);
insert into gewerkora_v2.staff_members values('${staff}','Test-Team',true);
insert into case_numbers values(auth.uid(),'inquiry',now(),'AN-1','intake'),(auth.uid(),'order',now(),'AU-1','owner_conversion'),('${pilot}','inquiry',now(),'PRIVATE','intake'),('${staff}','inquiry',now(),'EXTERNAL','intake');
insert into pilot_intake_log values('${pilot}',now());
insert into process_events values(1,auth.uid(),'confirm','${staff}',now()),(2,auth.uid(),'reopen',auth.uid(),now()-interval '9 days');
insert into gewerkora_v2.case_tasks values(auth.uid(),now(),null,auth.uid(),auth.uid());
update gewerkora_v2.case_tasks set done_at=now();
insert into lots55 values(auth.uid(),auth.uid(),auth.uid(),now());
insert into workflow_runs values(auth.uid(),auth.uid(),auth.uid(),now());
insert into post29 values(auth.uid(),auth.uid(),'PRIVATE');
insert into trail29 values(1,auth.uid(),auth.uid(),now(),'Testfehler');
insert into audit350 values(1,null,'engine_error',null,now()),(2,null,'scheduled',null,now());
insert into bills100 values(1,auth.uid(),auth.uid());
insert into events100 values(1,1,'pay',now(),auth.uid(),'{"amount":16000,"note":"PRIVATE"}'),(2,1,'refund',now(),auth.uid(),'{"amount":3000}');
`)
const snap=await get(),rows=snap.events
assert.equal(rows.length,12)
assert.equal(rows.filter(x=>x.alarm).length,2)
assert.equal(rows.reduce((n,x)=>n+(x.cents||0),0),13000)
assert.equal(rows.find(x=>x.op==='confirm').person,'Test-Team')
assert.equal(rows.find(x=>x.mode==='pilot').job,null)
assert.equal(rows.find(x=>x.op==='order').lon,7.5)
assert.equal(rows.find(x=>x.op==='order').lat,50.4)
assert(!/PRIVATE|EXTERNAL|56564/.test(JSON.stringify(snap)))
assert((await get('select public.gw_live520($1) data',[snap.version])).unchanged)
assert.equal(await get("select count(*)::int data from realtime.messages where payload='{}' and topic=realtime.topic()"),15)
await sql("set role anon")
await assert.rejects(get(),/permission denied/)
await sql("reset role;set role authenticated;set fixture.mfa='false'")
await assert.rejects(get(),/access/)
await sql("set fixture.mfa='true';set fixture.uid='"+staff+"'")
await assert.rejects(get(),/access/)
await sql("reset role;set fixture.uid='"+admin+"';insert into process_events select i,auth.uid(),'confirm',auth.uid(),now() from generate_series(3,530) i")
const many=await get()
assert.equal(many.events.length,500);assert(many.limited)
await sql("insert into case_list_disposition values(auth.uid(),'archived')")
assert.equal((await get()).events.length,2)
await sql("update gewerkora_admin_security.action_leases set last_activity=now()-interval '16 minutes'")
await assert.rejects(get(),/access/)
await db.close()
console.log('PASS R520 PostgreSQL · roles, lease, pilot, archive, map, workflow, alerts, payments, limits, private wake-ups')
