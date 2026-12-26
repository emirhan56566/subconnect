import fs from 'node:fs'
import assert from 'node:assert/strict'
import {PGlite} from '@electric-sql/pglite'
const db=new PGlite(),txt=path=>fs.readFileSync(path,'utf8')
const sql=async s=>db.exec(s)
const one=async(s,params=[])=>(await db.query(s,params)).rows[0]
const job='20000000-0000-4000-8000-000000000001'
const kinds=[...txt('integration/regen400.sql').matchAll(/when '([a-z_]+)' then label/gi)].map(m=>m[1]).concat(['scope_description','scope_request','scope_schedule','scope_changes'])
assert.equal(kinds.length,21)
try{
await sql(`
create role anon;create role authenticated;create role service_role;
create schema gewerkora_erp;create schema gewerkora_v2;create schema gewerkora_admin_security;create schema auth;
create function auth.uid() returns uuid language sql as $$select '${job}'::uuid$$;
create function gewerkora_admin_security.require_lease() returns uuid language sql as $$select auth.uid()$$;
create table gewerkora_v2.jobs(id uuid,kind text,company_id uuid,title text,region text,sector text,public_description text,budget_cents bigint);
insert into gewerkora_v2.jobs values(auth.uid(),'request',null,'Dach','NR','Bau','Dach erneuern',1580);
create table gewerkora_v2.request_contacts(job_id uuid,contact_name text,contact_email text);
create table gewerkora_v2.companies(id uuid,name text);
create table gewerkora_v2.company_contacts(company_id uuid,email text);
set search_path=gewerkora_erp,public;
create function owner350() returns uuid language sql as $$select '${job}'::uuid$$;
create function is_pilot_case(uuid) returns boolean language sql as $$select false$$;
create table case_list_disposition(job_id uuid,state text);
create function case_number_info(uuid) returns jsonb language sql as $$select '{"order_number":"T1","inquiry_number":"A"}'::jsonb$$;
create function context190(uuid) returns jsonb language sql as $$select '{"company":{"issuer":"Muster","contact":"Test"},"buyer":{"name":"K1","address":"A1","email":"a@example.invalid"}}'::jsonb$$;
create function process_state(uuid) returns jsonb language sql as $$select '{"lv":{"approved":true},"internal_selection":{"name":"Betrieb"}}'::jsonb$$;
create table fee_plans(id bigint,job_id uuid,gross_cents bigint,payer_side text,scope text,success_condition text,due_condition text);
insert into fee_plans values(1,auth.uid(),51200,'buyer','Test','X','Y');
create table lv_versions(id bigint,job_id uuid,payload jsonb);
insert into lv_versions values(1,auth.uid(),'{"description":"Alt","positions":[]}'),(2,auth.uid(),'{"description":"Neu","positions":[{"title":"Ziegel","quantity":"2","unit":"Stk"}]}');
create table customer_budget_versions(id bigint,job_id uuid,payload jsonb);
insert into customer_budget_versions values(1,auth.uid(),'{"timing":"fixed","start":"2026-01-01"}');
create table order_doc_versions(id bigint generated always as identity primary key,document_id uuid,job_id uuid,kind text,title text,body text,state text,actor_id uuid,created_at timestamptz default now());
create table order_doc_previews(version_id bigint,actor_id uuid,session_id uuid,unique(version_id,actor_id,session_id));
insert into order_doc_versions(document_id,job_id,kind,title,body,state,actor_id) values(auth.uid(),auth.uid(),'offer','Alt','Altbestand','draft',auth.uid());
create function run26(uuid,text,jsonb) returns text language sql as $$select body from order_doc_versions limit 1$$;
create function public.gw_insights(text,jsonb) returns text language sql as $$select body from order_doc_versions limit 1$$;
create function files390() returns text language sql as $$select body from order_doc_versions limit 1$$;
create function portal_docs_customer_record(uuid,uuid) returns text language sql as $$select body from gewerkora_erp.order_doc_versions limit 1$$;
reset search_path;
`)
await sql(txt('integration/regen400.sql'))
if(process.argv[2])for(const f of ['budget_timing_text','lv_doc_template','order_doc_template'])await sql(txt(process.argv[2]+'/'+f+'.sql'))
else await sql("create function gewerkora_erp.order_doc_template(uuid,text) returns jsonb language sql as $$select gewerkora_erp.render400($1,$2,gewerkora_erp.source400($1,$2))$$")
await sql('set search_path=gewerkora_erp,public')
const count=async()=>Number((await one('select count(*) n from order_doc_versions')).n)
const direct=async()=>(await one('select public.gw_output400(auth.uid(),$1::text[]) r',[kinds])).r.rows
const generate=async k=>(await one("select order_doc_record(auth.uid(),gen_random_uuid(),0,'generate',$1,auth.uid(),auth.uid()) r",[{kind:k}])).r
const open=async x=>(await one("select order_doc_open(auth.uid(),$1,$2) r",[x.document_id,x.revision])).r
const update=async(x,action,data={})=>(await one('select order_doc_record(auth.uid(),$1,$2,$3,$4,auth.uid(),auth.uid()) r',[x.document_id,x.revision,action,data])).r
const batch=await direct()
assert.deepEqual(await direct(),batch);assert.equal(await count(),1)
assert.equal((await one("select has_function_privilege('anon','public.gw_output400(uuid,text[],uuid,bigint)','execute') b")).b,false)
const docs=[]
for(const [i,k] of kinds.entries()){
 const comp=await one('select render400(auth.uid(),$1,source400(auth.uid(),$1)) r',[k])
 assert.equal(comp.r.body,batch[i].body,k+' • '+JSON.stringify([comp.r.body,batch[i].body]))
 const record=await generate(k)
 const t=await open(record)
 assert.equal(t.body,batch[i].body,k)
 assert.equal((await generate(k)).revision,record.revision)
 docs.push(record)
}
assert.equal(await count(),22)
assert.equal(Number((await one("select count(*) n from order_doc_versions where body='@R400' and not (source400 ? 'body')")).n),21)
await sql("update gewerkora_v2.jobs set title='NEU';insert into lv_versions values(3,auth.uid(),'{\"description\":\"Neu 3\",\"positions\":[]}');insert into customer_budget_versions values(2,auth.uid(),'{}');create or replace function context190(uuid) returns jsonb language sql as $$select '{}'::jsonb$$")
assert.notEqual((await direct())[0].body,batch[0].body)
for(const [i,x] of docs.entries())assert.equal((await open(x)).body,batch[i].body)
await assert.rejects(sql("delete from lv_versions where id=2"),/R400 source/)
const changed='Änderung\n'+batch[0].body+'\nZeile ✉\n'
const edit=await update(docs[0],'edit',{title:'Fassung',body:changed})
assert.equal((await open(edit)).body,changed)
await assert.rejects(open(docs[0]),/changed/)
const reviewed=await update(edit,'review')
assert.equal((await open(reviewed)).body,changed)
assert.equal((await one("select public.gw_output400(auth.uid(),null,$1,$2) r",[reviewed.document_id,reviewed.revision])).r.rows[0].body,changed)
assert.ok((await one('select order_doc_packet(auth.uid()) p')).p.rows.some(v=>v.body===changed))
assert.equal((await open({document_id:job,revision:1})).body,'Altbestand')
const alt=await update({document_id:job,revision:1},'edit',{title:'Alt',body:'Neu\nAltbestand'})
assert.equal((await open(alt)).body,'Neu\nAltbestand')
await update(alt,'delete')
await assert.rejects(open(alt),/removed/)
await sql('create or replace function auth.uid() returns uuid language sql as $$select null::uuid$$')
await assert.rejects(direct(),/session/)
console.log('PASS 21 templates, no writes on output, repeat generation, frozen inputs, edits, checks, review, legacy, access')
}catch(e){console.error(e.message,e.where,e.internalQuery?.slice(-170),e.position,e.stack.split('\n').slice(-2));process.exitCode=1}
finally{await db.close()}
