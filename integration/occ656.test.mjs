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
await sql(`
create schema cron;
create table cron.job(jobid bigint,jobname text,active boolean);
create table cron.job_run_details(runid bigint,jobid bigint,status text,start_time timestamptz,end_time timestamptz);
alter table process_events add column step_key text,add column due_on date;
alter table audit350 add column rule_id bigint,add column data jsonb;
alter table inbox350 add column trigger_key text,add column effect text,add column state text,add column task uuid,add column rule_rev int,add column due_on date,add column priority text,add column escalated timestamptz;
alter table workflow_runs add column workflow_id uuid,add column workflow_revision int,add column task_ids uuid[];
alter table events100 add column rev int;
alter table bills100 add column num text,add column state text,add column delivery280 text,add column due date,add column dispute boolean;
alter table post29 add column actor uuid,add column kind text,add column attachment uuid,add column task uuid;
create table rules350(id bigint,title text,enabled bool);
create table rules640(id uuid,actor uuid,enabled bool);
create table log640(id bigint,rule_id uuid,item uuid,at timestamptz,actor uuid,event text,detail jsonb);
create table actions640(id uuid,job uuid,actor uuid,phase text,state text,task uuid,tries int,next_at timestamptz,level int,config jsonb,rule_rev int);
create table workspace_events(id bigint,entity_id uuid,actor_id uuid,action text,created_at timestamptz,before_data jsonb,after_data jsonb);
create table automation_config_events(id bigint,rule_key text,actor_id uuid,enabled bool,revision bigint,created_at timestamptz);
create table automation_runs(id bigint,run_kind text,actor_id uuid,created_count int,created_at timestamptz);
create table automation_rules(rule_key text,enabled bool);
create table workflow_auto_settings(workflow_id uuid,enabled bool);
create table ai_test_attempts(id uuid,actor_id uuid,task text,created_at timestamptz);
create table cockpit_events(seq bigint,item uuid,ver int,kind text,job uuid,actor uuid,created timestamptz,data jsonb);
create table support_events(id bigint,ticket_id uuid,actor_id uuid,state text,created_at timestamptz);
create table hr_decisions(id bigint,request_id uuid,actor_id uuid,state text,created_at timestamptz);
create table marketing_versions(rev bigint,saved_at timestamptz,actor uuid);
create table events55(id bigint,actor uuid,action text,object_id uuid,at_time timestamptz);
create table control_events620(id bigint,actor uuid,job uuid,kind text,event text,created timestamptz);
create table capacity_backup_evidence(kind text,completed_on date,recorded_at timestamptz,actor_id uuid);
create table gewerkora_v2.cloud_import_attempts(id bigint,created_at timestamptz,status int,imported int,skipped int,outcome text);
create table gewerkora_v2.international_runs(id bigint,source text,created_at timestamptz,imported int,updated int,outcome text);
create table gewerkora_v2.bkms_attempts(id bigint,created_at timestamptz,status int,imported int,skipped int,files int,malformed int,outcome text);
create table gewerkora_v2.research_runs(id bigint,page int,outcome text,imported int,created_at timestamptz);
create table gewerkora_v2.rge_import_runs(id bigint,imported int,outcome text,created_at timestamptz);
create table gewerkora_v2.source_policy_events(id bigint,operation text,actor uuid,policy_version int,created_at timestamptz);
`)
await sql(fs.readFileSync('integration/occ656.sql','utf8'))
const occ=async known=>(await db.query('select public.gw_occ656($1) as data',[known||''])).rows[0].data
assert.equal((await occ()).events.length,0)
const job='aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa'
await sql(`
insert into gewerkora_v2.jobs values('${job}','direct','56564 Neuwied'),('${pilot}','sos','Berlin');
insert into pilot_intake_log values('${pilot}',now());
insert into case_numbers values('${job}','inquiry',now()-interval '3 minutes','AN-DEMO','manual'),('${job}','order',now()-interval '2 minutes','AU-DEMO','manual'),('${pilot}','inquiry',now(),'SECRET-PILOT','manual');
insert into process_events(id,job_id,action,actor_id,created_at,step_key) values(1,'${job}','confirm','${admin}',now()-interval '1 minute','contacted'),(2,'${pilot}','confirm','${admin}',now(),'SECRET-PILOT-STEP');
insert into rules350 values(1,'Anfrage prüfen',true);
insert into inbox350(id,job,trigger_key,effect,state,rule_rev,priority) values(1,'${job}','new','task','open',1,'normal'),(2,'${pilot}','SECRET-PILOT','task','open',1,'normal');
insert into audit350(id,item,op,actor,at,rule_id,data) values(1,1,'created','${admin}',now(),1,'{"secret":"never output"}'),(2,2,'created','${admin}',now(),1,'{}');
insert into workspace_events values(1,null,'${admin}','settings',now(),'{"revision":1,"password":"SECRET"}','{"revision":2,"token":"SECRET"}');
insert into cron.job values(1,'gw-test',true),(2,'unrelated',true);
insert into cron.job_run_details values(1,1,'succeeded',now()-interval '3 seconds',now()),(2,2,'failed',now(),now());
insert into gewerkora_v2.international_runs values(1,'FR',now(),0,0,'http_500');
`)
const out=await occ()
assert.equal(out.summary.rules350,1)
assert.equal(out.summary.workflow_open,1)
assert.equal(out.summary.cron_enabled,1)
assert.equal(out.summary.cron_failed_last,0)
assert(out.events.some(x=>x.label==='Aufgabe erstellt'&&x.detail.effect==='task'&&x.detail.rule==='Anfrage prüfen'))
assert(out.events.some(x=>x.area==='process'&&x.detail.step==='contacted'))
assert(out.events.some(x=>x.area==='settings'&&x.detail.before.revision===1&&x.detail.after.revision===2))
assert(out.events.some(x=>x.area==='import'&&x.state==='error'&&x.detail.outcome==='http_500'))
assert(out.events.some(x=>x.area==='system'&&x.state==='done'&&x.detail.duration_ms===3000))
assert(out.events.every(x=>!JSON.stringify(x).includes('SECRET')))
assert(out.events.some(x=>x.mode==='pilot'&&!x.job&&!x.code))
assert(!(JSON.stringify(out).includes('unrelated')))
assert.equal((await occ(out.version)).unchanged,true)
assert.equal((await db.query("select public.gw_occ656_access() as ok")).rows[0].ok,true)
await sql("set fixture.mfa='false'")
await assert.rejects(occ(),/access/)
await assert.rejects(db.query('select public.gw_occ656_access()'),/access/)
await sql("set fixture.mfa='true';set fixture.uid='"+staff+"'")
await assert.rejects(occ(),/access/)
await sql("set fixture.uid='"+admin+"';set role anon")
await assert.rejects(occ(),/permission denied/)
await sql("reset role;set role authenticated")
await assert.rejects(db.query("select gewerkora_erp.occ656_collect('{}'::jsonb,null,now())"),/permission denied/)
await sql("reset role;update gewerkora_admin_security.action_leases set last_activity=now()-interval '16 minutes'")
await assert.rejects(occ(),/access/)
await db.close()
console.log('PASS R656 · actual R520 session gate, chronology, workflow effects, settings diffs, cron, imports, pilot isolation, secret redaction, stable version, MFA, staff, anon & idle denial')
