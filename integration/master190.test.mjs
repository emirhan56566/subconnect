import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const db=new PGlite()
const base=fs.readFileSync('integration/finance100.test.mjs','utf8')
for(const m of base.split('let b=null')[0].matchAll(/await db.exec\(`([\s\S]*?)`\)/g))await db.exec(m[1])
for(const name of ['progress91','finance100'])await db.exec(fs.readFileSync('integration/'+name+'.sql','utf8'))
await db.exec(`
create table gewerkora_v2.jobs(id uuid primary key, title text,kind text,company_id uuid);
insert into gewerkora_v2.jobs values(auth.uid(),'Projekt','request');
create table gewerkora_v2.request_contacts(job_id uuid,contact_name text,contact_email text,contact_phone text);
create table gewerkora_v2.companies(id uuid,name text);
create table gewerkora_v2.company_contacts(company_id uuid,email text,phone text);
create table gewerkora_admin_security.case_contact_history(id int,job_id uuid,recorded_at timestamp,company text,name text,address text,email text,phone text);
insert into gewerkora_admin_security.case_contact_history values(1,auth.uid(),now(),'','Test','Teststraße 2','test@example.org','123');
create function gewerkora_erp.case_number_info(uuid) returns jsonb language sql as $$select '{}'::jsonb$$;
create function gewerkora_erp.commission_plan_write(uuid,jsonb) returns integer language sql as $$select 1 /* gross:=(actual*119+50)/100; (oldp.gross_cents*100+59)/119=actual */$$;
create function gewerkora_erp.order_doc_template(p_job uuid,p_kind text) returns jsonb language plpgsql as $$
declare j gewerkora_v2.jobs%rowtype; prefix text; company_name text; r gewerkora_v2.request_contacts%rowtype;
begin /* head190 */ prefix:='Gewerkora – ENTWURF'||coalesce(r.contact_name,company_name,'[ergänzen]')||'Anschrift: [prüfen und ergänzen]';return to_jsonb(prefix);end $$;
`)
await db.exec(fs.readFileSync('integration/master190.sql','utf8'))
const call=async(op,p={})=>(await db.query('select public.gw_master190($1,auth.uid(),$2) r',[op,p])).rows[0].r
const company={kind:'company',rev:0,data:{issuer:'Muster',regime:'small',tax:'0',buyer:'KD',supplier:'FB'}}
await call('save',company)
await assert.rejects(call('save',company))
assert.equal((await call('context')).buyer.address,'Teststraße 2')
const customer={kind:'buyer',rev:0,data:{name:'Beispiel',address:'Musterstraße 1'}}
assert.equal((await call('save',customer)).code,'KD-000001')
assert.equal((await call('save',customer)).duplicates[0],'KD-000001')
assert.equal((await call('save',{...customer,kind:'supplier'})).code,'FB-000001')
assert.equal((await call('list')).rows.length,3)
assert.equal((await call('context')).supplier.code,'FB-000001')
assert.match((await db.query("select gewerkora_erp.order_doc_template(auth.uid(),'offer') t")).rows[0].t,/Musterstraße 1/)
assert.equal((await call('rate')).rate,0)
let b=null,v=null
const req=async(op,p={})=>(await db.query('select public.gw_finance100(auth.uid(),$1,$2,$3,$4) r',[op,b,v,{...p,confirm:'yes'}])).rows[0].r
async function read(){const t=(await req('read')).bill;b=t.id;v=t.rev;return t}
await read()
await req('cancel',{reason:'Korrektur'});await read()
await req('refund',{amount:29750,reason:'Korrektur'});await read()
b=(await req('replace')).id;await read()
const doc={recipient190:'buyer',number190:'KD-000001',issuer:'Muster',address:'B',customer:'C',destination:'D',taxId:'TEST',iban:'test',date:'2026-12-24',due:'2027-01-01',period:'Dezember',project:'P',email:'a@example.org',lines:[{qty:'1',price:'297.50',tax:'0',title:'V'}]}
await assert.rejects(req('submit',{doc}),/R190 check/)
doc.notice190='Steuerbefreiung für Kleinunternehmer gemäß § 19 UStG.'
await assert.rejects(req('submit',{doc:{...doc,number190:'FALSCH'}}),/R190 check/)
await req('submit',{doc});await read()
await req('approve',{seen:'yes'})
assert.match((await read()).num,/^GW-TEST-/)
await db.exec('delete from gewerkora_v2.owner_identity')
await assert.rejects(call('list'))
console.log('PASS · owner gate, concurrent changes, contacts, numbering, duplicates, links, documents')
