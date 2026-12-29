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
const src=f=>fs.readFileSync(f,'utf8')
const extract=(file,key)=>src(file).split(key)[1].split('$$;')[0]+'$$;'
await raw(`set search_path=gewerkora_erp,public;
alter table team26 add column personal jsonb default '{}';
alter table partner_master add column created_at timestamptz default now(),add primary key(id);
alter table partner_master_entries add column job_id uuid,add column created_at timestamptz default now();
alter table partner_master_links add column candidate_id uuid,add column created_at timestamptz default now();
alter table gewerkora_v2.jobs add column sector text;
create table gewerkora_v2.test_request_details(job_id uuid,trade text);
insert into gewerkora_v2.test_request_details values('${job}','Elektro');
create table gewerkora_v2.staff_assignments(task_id uuid,assignee uuid);
alter table gewerkora_v2.staff_members add column role text default 'coordinator';
create table flow161(taken uuid,job uuid,rating int,started timestamptz,accepted timestamptz);
create table process_contact_records(job_id uuid,candidate_id uuid,created_at timestamptz,channel text,content text);
alter table received_offers add column reference text,add column description text;
create table hr_requests(id uuid,staff_id uuid,start_on date,end_on date,kind text);
create table hr_decisions(id bigint,request_id uuid,state text);
create table gewerkora_v2.candidate_checks(candidate_id uuid,qualification text,evidence text,capacity text,capacity_note text,checked_at timestamptz);
create table case_file_archive(id uuid,job_id uuid,candidate_id uuid,created_at timestamptz,category text,filename text);
create table case_file_events(file_id uuid,job_id uuid,created_at timestamptz,kind text,note text);
create table staff_time(actor_id uuid,work_on date,minutes int);
create table staff_shifts(id uuid,staff_id uuid,shift_on date,start_min int,end_min int);
create table shift_cancellations(shift_id uuid);
create table staff_org(staff_id uuid,department_id uuid,weekly_minutes int,function_label text);
create table departments(id uuid,name text);
create table work27(kind text,job uuid,data jsonb,changed timestamptz);
insert into departments values('${job}','Planung');
insert into staff_org values ('${member}','${job}',2400,'Einsatzleitung');
insert into staff_shifts values ('${actor}','${member}',current_date,600,1080);
insert into staff_time values ('${member}',current_date,170);
update gewerkora_v2.jobs set lat=50.43,lon=7.49;
update directory55 set trade='Elektro';
insert into lots55(id,job,title,deadline,created) values ('${peer}','${job}','Muster LV',current_date-1,now()-interval '2 days');
insert into invites55(partner,lot,answered,state) values ('${firm}','${peer}',now()-interval '45 hours','Angebot');
grant usage on schema gewerkora_erp to authenticated;
reset search_path;`)
for(const [file,start] of [['r26.sql','create function gewerkora_erp.scope26'],['r27.sql','create or replace function gewerkora_erp.access26']])
 await raw(start+extract(file,start))
await raw(src('integration/network580.sql'))
const rpc=async(op,p={})=>(await one('select public.gw_network580($1,$2) r',[op,{confirm:'yes',rev:0,...p}])).r
const {roles,recommend}=Function(src('team-r26.js').split('\n').slice(1).join('\n').split('const phases=')[0]+';return {roles,recommend}')()
const configure=async(name,uid=member)=>db.query("update gewerkora_erp.team26 set cfg=cfg||$1::jsonb where uid=$2",[{role:name,scope:'Eigene',leader:name==='Teamleitung',rights:recommend(name)},uid])
await configure('Vertrieb')
if(process.argv.includes('--browser-fixture')){
 const io=(await import('node:readline')).createInterface({input:process.stdin})
 for await(const line of io){
  try{const {op,p,staff}=JSON.parse(line);await role(staff?member:actor);console.log(JSON.stringify(await rpc(op,p)))}
  catch(e){console.log(JSON.stringify({error:e.message}))}
 }
 process.exit()
}
const {today,people}=await rpc('roster')
assert.equal(people[0].department,'Planung')
assert.equal(people[0].worked,170)
assert.equal(people[0].planned,480)
const audit=async(person=member)=>(await rpc('audit',{job,person})).rows
for(const name of Object.keys(roles)){
 await configure(name)
 const rows=await audit(),rights=recommend(name)
 assert.equal(rows.length,35)
 assert.deepEqual(rows.map(x=>x.effective),rights)
 assert.equal(rows[0].mail,rights[0]==='direct'&&rights[2]==='direct')
 assert.equal(rows[31].case_task,rights[31]==='direct')
 assert.ok(rows.every(x=>!x.simulation))
 assert.deepEqual(rows.map(x=>x.review),rights.map(r=>name==='Teamleitung'&&['approve','direct'].includes(r)))
 assert.deepEqual(rows.map(x=>x.plan),rights.map((level,i)=>!(i>=26&&i<=29)&&(i!==31||level==='direct')&&(['direct','submit'].includes(level)||level==='approve'&&name==='Teamleitung')))
}
await db.query("update gewerkora_erp.team26 set cfg=cfg||$1::jsonb where uid=$2",[{rights:Array(35).fill('direct'),finance28:true,mail29:true},member])
assert.equal((await audit()).filter(r=>r.simulation).length,4)
assert.equal((await audit())[0].mail,true)
await raw("update gewerkora_erp.team26 set cfg=cfg||'{\"finance28\":false,\"mail29\":false}'")
assert.equal((await audit())[0].mail,false)
assert.equal((await audit()).filter(r=>r.simulation).length,0)
const firmData={partner:firm,trades:['Elektro','Rohbau'],skills:'PV',km:55,lat:50.4,lon:7.49}
await assert.rejects(rpc('special',{...firmData,lat:91}),/profile/)
await rpc('special',firmData)
await assert.rejects(rpc('special',firmData),/changed/)
const dir=(await rpc('firms')).rows.find(x=>x.id===firm)
assert.equal(dir.response.hours,3)
assert.equal(dir.response.onTime,1)
assert.ok((await rpc('timeline',{partner:firm})).rows.length>=5)
await configure('Vertrieb')
await configure('Vertrieb',second)
const task={person:member,job,step:4,title:'Kontakt prüfen',minutes:30,due:today}
await assert.rejects(rpc('plan',{...task,person:second}),/rights/)
await assert.rejects(rpc('plan',{...task,step:2}),/rights/)
await raw(`insert into gewerkora_erp.hr_requests values('${firm}','${member}','${today}','${today}','leave');
insert into gewerkora_erp.hr_decisions values(1,'${firm}','approved')`)
await assert.rejects(rpc('plan',task),/absent/)
await raw(`update gewerkora_erp.team26 set cfg=cfg||'{"deputy":"${second}","start":"${today}","end":"${today}"}' where uid='${member}'`)
const ref=await rpc('plan',{...task,person:second})
await raw('set role anon')
await assert.rejects(rpc('roster'),/permission denied/)
await raw('reset role')
await role(second)
await raw('set role authenticated')
await assert.rejects(raw('select * from gewerkora_erp.work580'),/permission denied/)
for(const op of ['firms','audit','special','plan','cancel','timeline','unknown'])await assert.rejects(rpc(op),/owner/)
assert.equal((await rpc('roster')).people.length,1)
assert.equal((await rpc('roster')).tasks.length,1)
await raw("reset role;update gewerkora_erp.team26 set released=false")
assert.equal((await rpc('roster')).tasks.length,0)
await assert.rejects(rpc('complete',ref),/rights/)
await raw("update gewerkora_erp.team26 set released=true")
await role(member)
await assert.rejects(rpc('complete',ref),/rights/)
await role(second)
await rpc('complete',ref)
await assert.rejects(rpc('complete',ref),/changed/)
await role(actor)
await raw("update gewerkora_erp.team26 set cfg=cfg||'{\"required\":\"Test\"}'")
assert.ok((await audit()).every(x=>x.effective==='none'))
await raw("update gewerkora_erp.team26 set cfg=cfg-'required';insert into gewerkora_erp.case_list_disposition values('"+job+"','archive')")
await assert.rejects(rpc('plan',task),/rights/)
await raw("delete from gewerkora_erp.case_list_disposition;create or replace function gewerkora_erp.is_pilot_case(uuid) returns boolean language sql as $$select true$$")
await assert.rejects(rpc('audit',{job,person:member}),/scope/)
assert.equal((await rpc('roster')).tasks.length,0)
await db.close()
console.log('PASS R580 ·',Object.keys(roles).length,'profiles × 35, access, delegation, conflicts, absence, isolation, timeline, pilot')
