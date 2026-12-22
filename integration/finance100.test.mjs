// Run with Node and @electric-sql/pglite in an isolated local database.
import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const db =new PGlite()
await db.exec(`
create role anon;create role authenticated;create role service_role;
create schema gewerkora_erp;create schema auth;
create function auth.uid() returns uuid language sql as $$select '11111111-1111-4111-8111-111111111111'::uuid$$;
create table gewerkora_erp.invoice_trials83(id bigint,job uuid,actor uuid,retired timestamp,paid timestamp,gross bigint);
insert into gewerkora_erp.invoice_trials83 values(1,auth.uid(),auth.uid(),null,now(),29750);
create table gewerkora_erp.support_tickets(id int,job_id uuid);
create table gewerkora_erp.support_events(id int,ticket_id int,state text);
create function gewerkora_erp.trial83(uuid,text,bigint,bigint,date,boolean) returns jsonb language sql as $$select '{"id":1,"plan":29750}'::jsonb$$;
create table fixture(ok boolean);insert into fixture values(false);
create function gewerkora_erp.process_state(uuid) returns jsonb language sql as $$
 select jsonb_build_object('job_id',$1,'pilot',true,'closed',false,'accepted',true,'process_hash','revision','fee_gross_cents','29750','steps',
 (select jsonb_agg(jsonb_build_object('phase_no',case when i<=26 then 8 else 10 end,'key',case i when 26 then 'success' when 27 then 'tasks' when 28 then 'report' end,'hash','abc','done',i<=26 or ok)) from generate_series(1,28)i,public.fixture))$$;
`)
await db.exec(`create schema gewerkora_admin_security;create schema gewerkora_billing;create schema gewerkora_v2;
create table gewerkora_v2.owner_identity(user_id uuid);create table gewerkora_erp.fee_plans(job_id uuid,id bigint,payer_side text);
insert into gewerkora_v2.owner_identity values(auth.uid());create table gewerkora_erp.team26(uid uuid,cfg jsonb);create table gewerkora_v2.staff_members(user_id uuid,display_name text,active boolean);create table gewerkora_erp.case_list_disposition(job_id uuid,state text);create function gewerkora_erp.is_pilot_case(uuid) returns boolean language sql as 'select false';create function gewerkora_erp.access26(uuid,uuid,int,int) returns text language sql as 'select ''direct''::text';
create function gewerkora_admin_security.require_lease() returns uuid language sql as $$select auth.uid()$$;
create table gewerkora_v2.settings(singleton boolean, staging_enabled boolean);insert into gewerkora_v2.settings values(true,true);
create table gewerkora_billing.issuer_profile(singleton boolean,issuance_enabled boolean);insert into gewerkora_billing.issuer_profile values(true,false);
alter table gewerkora_erp.invoice_trials83 add column issued date default now(),add column due_on date default now(),add column approved timestamp,add column dispatched timestamp,add column pdf bytea default 'x';
update fixture set ok=true;`)
await db.exec(fs.readFileSync('integration/progress91.sql','utf8'))
await db.exec(fs.readFileSync('integration/finance100.sql','utf8'))
let b=null,v=null
const req=async(op,p={})=>(await db.query('select public.gw_finance100(auth.uid(),$1,$2,$3,$4) r',[op,b,v,{...p,confirm:'yes'}])).rows[0].r
const read=async()=>{let r=await req('read');b=r.bill?.id;v=r.bill?.rev;return r}
const act=async(op,p)=>{const a=await req(op,p); b=a.id;return read()}
await read()
for(let op of ['commission','settle','stage','finish'])await act(op)
assert((await read()).finished)
await assert.rejects(req('refund',{amount:29751,reason:'test'}),/R100 amount/)
await act('cancel',{reason:'Fehler'})
assert(!(await read()).finished)
await act('refund',{amount:29750,reason:'Fehler'})
await act('replace')
let doc={issuer:'G',address:'B',customer:'C',destination:'D',iban:'test',date:'2025-01-01',due:'2025-01-02',period:'Januar',project:'P',email:'a@b.de',lines:[{qty:'1',price:'250',tax:'19',title:'V'}]}
await act('save',{doc})
await assert.rejects(req('approve'),/Version changed/)
await act('submit',{doc})
await act('reject',{reason:'test'})
await act('submit',{doc})
await act('approve',{seen:'yes'})
await act('send',{to:doc.email,subject:'Test',body:'test'})
await act('remind',{reason:'Erinnerung'})
await act('pay',{amount:100})
await act('pay',{amount:29700})
await act('refund',{amount:50,reason:'test'})
assert((await act('commission')).checked)
await act('credit',{amount:50,reason:'Test'})
assert(!(await read()).checked)
await act('cancel',{reason:'Test'})
assert.equal((await req('list')).rows.length,2)
await act('replace')
const peer='22222222-2222-4222-8222-222222222222'
await db.exec("insert into gewerkora_erp.team26 values('"+peer+"',jsonb_build_object('finance28',true)); insert into gewerkora_v2.staff_members values('"+peer+"','Test',true)")
await act('submit',{doc:{...doc,reviewer:peer}})
await assert.rejects(req('approve',{seen:'yes'}),/R100 peer/)
await db.exec("create or replace function auth.uid() returns uuid language sql as $$select '"+peer+"'::uuid$$")
const peerReq=async op=>(await db.query("select public.gw_finance100('11111111-1111-4111-8111-111111111111',$1,$2,$3,$4) r",[op,b,v,{confirm:'yes',seen:'yes'}])).rows[0].r
assert.equal((await peerReq('list')).rows.length,1)
await assert.rejects(peerReq('pay'),/Owner session required/)
assert.equal((await peerReq('approve')).saved,'approve')
assert.equal((await peerReq('list')).rows.length,0)
await db.exec("update gewerkora_billing.issuer_profile set issuance_enabled=true")
await assert.rejects(req('list'),/Test-only guard/)
console.log('PASS')
await db.close()
