import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {createInterface} from 'node:readline'
const db=new PGlite(),read=p=>fs.readFileSync(p,'utf8')
const fixture=read('integration/hub480.test.mjs').split('\nconst call=')[0]
await new Function('db','fs','read','return (async()=>{'+fixture.slice(fixture.indexOf('const fixture='))+'})()')(db,fs,read)
const once=async(sql,v=[])=>(await db.query(sql,v)).rows[0]
const id=(await once('select auth.uid() id')).id,other='22222222-2222-4222-8222-222222222222'
await db.exec(`
set search_path=gewerkora_erp,public;
create table gewerkora_v2.case_work(job_id uuid);
create table gewerkora_v2.customer_messages(job_id uuid);
create table call_sessions(job_id uuid);
create table process_contact_records(job_id uuid);
create table process_work_notes(job_id uuid);
create table process_schedules(job_id uuid);
create table project_control_events(job_id uuid);
create table case_entries(job_id uuid);
create table case_mail_drafts(job_id uuid);
create table case_cost_versions(job_id uuid);
create table customer_budget_versions(job_id uuid);
create table lv_received_offer_reviews(job_id uuid);
create table candidate_case_events(job_id uuid);
create table quality_records(job_id uuid);
create table order_closure_reviews(job_id uuid);
create table log540(job uuid);
create schema gw_intake530;
update invoice_trials83 set pdf=null;
create table gw_intake530.files(job uuid,slot smallint,kind text,content bytea);
create table case_invoices(document_id uuid,job_id uuid,actor_id uuid);
create table gewerkora_billing.test_documents(id uuid,document_number text);
create table gewerkora_billing.test_artifacts(document_id uuid,format text,created_at timestamp,content bytea,sha256_hex text);
alter table gewerkora_v2.jobs add region text,add sector text,add public_description text;
update gewerkora_v2.jobs set title='Musterakte',region='Bonn',sector='Elektro',public_description='Kabel 2 m';
create table gewerkora_v2.test_request_details(job_id uuid,trade text);
alter table gewerkora_v2.request_contacts add contact_name text, add contact_phone text;
alter table gewerkora_v2.case_tasks add job_id uuid,add created_at timestamp;
create table gewerkora_v2.case_notes(job_id uuid,created_at timestamp);
create table gewerkora_v2.case_candidates(job_id uuid,created_at timestamp);
create table received_offers(job_id uuid,created_at timestamp);
create table process_events(job_id uuid,id bigint);
create table lv_versions(job_id uuid,id bigint,payload jsonb);
create or replace function case_number_info(uuid) returns jsonb language sql as $$select '{"inquiry_number":"ANF-123"}'::jsonb$$;
create table order_doc_versions(document_id uuid,id bigint,job_id uuid,kind text,title text,body text,state text,created_at timestamp);
create table scans390(file_id uuid,rev int,job uuid,category text,title text,body text,at_time timestamp,image bytea,actor uuid);
alter table case_file_archive add job_id uuid,add category text,add filename text,add source_note text,add created_at timestamp,add mime text,add sha256 text,add bytes bytea;
create table case_file_events(file_id uuid,id bigint,kind text);
create table documents(id uuid,job_id uuid,category text,title text,filename text,created_at timestamp,sha256_hex text,content bytea,previous_id uuid,actor_id uuid);
delete from vault430;
alter table vault430 add kind text,add title text,add created timestamp,add mime text,add digest text,add size_bytes int;
update invites55 set state='Angebot',total=200;
update lots55 set lines='[{"name":"Kabel","qty":2,"unit":"m"}]';
grant usage on schema gewerkora_erp to authenticated;
`)
await db.exec(read('integration/studio600.sql'))
const rpc=async(op,p={})=>(await once('select public.gw_studio600($1,$2) r',[op,p])).r
if(process.argv.includes('--browser-fixture')){
 for await(const line of createInterface({input:process.stdin})){
  try{const {op,p}=JSON.parse(line);console.log(JSON.stringify(await rpc(op,p)))}catch(e){console.log(JSON.stringify({error:e.message}))}
 }
 process.exit()
}
const job=id,confirm='yes'
assert.equal((await rpc('index')).jobs[0].title,'Musterakte')
assert.equal((await rpc('source',{job})).text,'Kabel 2 m')
await assert.rejects(rpc('search',{job:other}),/scope/)
const docData={confirm,job,kind:'document',rev:0,title:'Kopie',category:'Angebot',body:'Mustertext'}
const saved=await rpc('save',docData)
assert.equal((await rpc('search',{q:'stert'})).rows.length,1)
const doc=saved.doc
await assert.rejects(rpc('save',{...docData,doc}),/changed/)
const review={confirm,job,doc,rev:1,note:'Prüfung'}
await assert.rejects(rpc('approve',review),/review/)
await rpc('submit',review)
await assert.rejects(rpc('save',{...docData,doc,rev:2}),/input/)
await rpc('return',{...review,rev:2})
await rpc('save',{...docData,doc,rev:3,body:'Neu'})
await rpc('submit',{...review,rev:4})
await rpc('approve',{...review,rev:5})
assert.equal((await rpc('read',{job,doc,rev:1,src:'studio'})).body,'Mustertext')
const lot=async()=>(await rpc('lots',{job})).lots[0]
async function payload(){
 const t=await lot()
 return {job,lot:id,partner:id,confirm,bids:t.bids,audit:t.trail.at(-1)?.id||'0',noteRev:t.notes.at(-1)?.id||'0',rev:t.rounds.length,note:'Testfall',weights:[50,20,20,10],marks:{[id]:[8,9,10]}}
}
const first=await payload()
await assert.rejects(rpc('matrix',{...first,weights:[1,1,1,1]}),/weights/)
await assert.rejects(rpc('matrix',{...first,marks:{}}),/marks/)
await rpc('negotiate',{...first,amount:180})
await assert.rejects(rpc('matrix',first),/changed/)
await rpc('offer',{...await payload(),amount:190})
await rpc('addendum',{...await payload(),amount:-10})
await rpc('shortlist',await payload())
await assert.rejects(rpc('recommend',await payload()),/matrix/)
await rpc('matrix',await payload())
const win=(await lot()).rounds.at(-1).data.ranking[0]
assert.equal(win.value,180)
assert.equal(win.points,94)
await rpc('recommend',await payload())
await assert.rejects(rpc('award',{...await payload(),marks:{[id]:[9,9,9]}}),/matrix/)
await rpc('award',await payload())
await assert.rejects(rpc('award',await payload()),/locked/)
const packet=await rpc('packet',{job})
assert.equal(packet.documents.length,7)
assert.equal(packet.documents.find(x=>x.category==='Vergabeprotokoll').meta.extra.lot.notes.at(-1).action,'award')
await db.exec('set role authenticated')
await assert.rejects(db.exec('select * from editions600'),/permission/)
await db.exec('reset role;update gewerkora_v2.owner_identity set user_id=gen_random_uuid()')
await assert.rejects(rpc('index'),/session/)
console.log('R600 · revisions, decisions, rankings, scope, archive passed')
