import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const db=new PGlite()
const base=fs.readFileSync('integration/finance100.test.mjs','utf8')
for(const m of base.split('let b=null')[0].matchAll(/await db.exec\(`([\s\S]*?)`\)/g))await db.exec(m[1])
for(const name of ['progress91','finance100'])await db.exec(fs.readFileSync('integration/'+name+'.sql','utf8'))
const fixture=fs.readFileSync('integration/close170.test.mjs','utf8').split('const fixture=`')[1].split('`')[0].replace('/* coalesce(w.stage', "/* case when paid>gross-credit then 'refund' coalesce(w.stage")
await db.exec(fixture)
await db.exec(fs.readFileSync('integration/close170.sql','utf8'))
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
await db.exec(`
create table gewerkora_erp.lots55(id uuid);
create table gewerkora_erp.invites55(lot uuid);
alter table gewerkora_erp.fee_plans add actor_id uuid,add gross_cents bigint,add created_at timestamptz,add success_condition text,add due_condition text;
create table gewerkora_erp.commission_plan_snapshots(plan_id bigint,tariff_id bigint,order_net_cents bigint,actual_net_cents bigint,recommended_net_cents bigint);
`)
for(const name of ['desk220','money280'])await db.exec(fs.readFileSync('integration/'+name+'.sql','utf8'))
const money=async(op='read',p={})=>(await db.query('select public.gw_money280($1,$2) r',[op,{...p,confirm:'yes'}])).rows[0].r
const bank=async(op,p={})=>(await db.query('select public.gw_desk220($1,$2) r',[op,{section:'finance',...p,confirm:'yes'}])).rows[0].r
const {today,rate}=await money()
const yesterday=(await db.query("select ($1::date-1)::text y",[today])).rows[0].y
const staff='bbbbbbbb-bbbb-4000-8000-000000000001'
await db.exec("insert into gewerkora_erp.team26 values('"+staff+"','{\"finance28\":true}');insert into gewerkora_v2.staff_members values('"+staff+"','Test',true)")
assert.equal((await money()).reviewers.length,1)
await money('limit',{user:staff,cap:10000,reason:'Test',rev:0})
assert.equal(rate,null)
let b=null,v=null
const req=async(op,p={})=>(await db.query('select public.gw_finance100(auth.uid(),$1,$2,$3,$4) r',[op,b,v,{...p,confirm:'yes'}])).rows[0].r
async function read(){const t=(await req('read')).bill;b=t.id;v=t.rev;return t}
await read()
await req('cancel',{reason:'Korrektur'});await read()
await assert.rejects(req('replace'),/refund/)
await req('refund',{amount:29750,reason:'Korrektur'});await read()
b=(await req('replace')).id;await read()
const doc={recipient190:'custom',issuer:'Muster',address:'B',customer:'C',destination:'D',taxId:'TEST',iban:'test',date:today,due:today,period:'Test',project:'P',email:'a@example.org',lines:[{qty:'1',price:'250',tax:'19',title:'V'}]}
await assert.rejects(req('submit',{doc}),/R280 tax/)
await call('save',{kind:'company',rev:0,data:{issuer:'Muster',buyer:'KD',supplier:'FB',regime:'regular',tax:'19'}})
assert.equal((await money()).rate,19)
const policy={locked:yesterday,opening:9000,threshold:29750,days:[1,7,14,30],reason:'Test',rev:0}
await assert.rejects(money('policy',{...policy,days:[3,2,2,2]}),/policy/)
const revision=await money('policy',policy)
await assert.rejects(req('submit',{doc}),/peer/)
await assert.rejects(req('submit',{doc:{...doc,reviewer:staff}}),/R280 cap/)
await assert.rejects(req('submit',{doc:{...doc,date:yesterday}}),/R280 locked/)
await assert.rejects(money('policy',policy),/Version/)
await money('policy',{...policy,threshold:0,rev:revision.id})
await req('submit',{doc});await read()
await req('approve',{seen:'yes'});await read()
const mail={to:doc.email,subject:'Test',body:'Test'}
await req('send',mail);assert.equal((await read()).delivery280,'queued')
await req('fail280',{reason:'Test'});await read()
await req('send',mail);await read()
await req('dispatch280');await read()
await assert.rejects(req('pay',{amount:50}),/delivery/)
await req('deliver280');await read()
await money('rates',{id:b,rev:v,count:3,start:today,reason:'Test'})
await assert.rejects(money('resume',{id:b,rev:v,reason:'Test'}),/Version/)
await read()
assert.equal((await req('read')).rules280.hold,'rates')
await assert.rejects(req('remind',{reason:'Test'}),/R280 hold/)
await money('resume',{id:b,rev:v,reason:'Test'});await read()
await req('pay',{amount:9700});const invoice=await read()
await assert.rejects(req('pay',{amount:20051}),/excess/)
const tx={ref:'TESTBANK-280',date:today,amount:20100,items:[{bill:b,num:invoice.num,rev:v,cents:20100}]}
await assert.rejects(bank('reconcile',tx),/Conflict220/)
await bank('reconcile',{...tx,excess:'yes'})
assert.equal((await read()).paid,29800)
await assert.rejects(bank('reconcile',{...tx,excess:'yes'}),/Duplicate220/)
await assert.rejects(req('commission'))
await req('refund',{amount:50,reason:'Excess'});await read()
for(const op of ['commission','settle','stage','finish']){await req(op);await read()}
assert((await req('read')).finished)
await assert.rejects(req('refund',{amount:50,reason:'Test'}),/finished/)
await req('reopen170',{reason:'Test'});await read()
const expense={seller:'Test',number:'A1',date:today,due:today,gross:11900,vat:1900,category:'Material',center:'Test',account:'1234'}
const ref='expense:test|a1'
let rev=(await money('expense',expense)).id
await assert.rejects(money('expense',expense),/Duplicate280/)
await assert.rejects(money('payable',{ref,rev}),/Version/)
for(const op of ['accept','payable','undo','reverse'])rev=(await money(op,{ref,rev,reason:'Test'})).id
assert.equal((await money()).logs[0].action,'reverse')
await assert.rejects(money('expense',{...expense,number:'A2',date:yesterday}),/locked/)
const xml={ref:'Test|AX',number:'AX',seller:'Test',date:today,cents:11900,credit:false,format:'Invoice',xml:'<Invoice><ID>AX</ID><Test/></Invoice>'}
await bank('receive',xml)
const imported={...expense,number:'AX',source:'test|ax'}
await assert.rejects(money('expense',imported),/receipt/)
await bank('reviewed',{ref:'test|ax',note:'Test'})
await assert.rejects(money('expense',{...imported,gross:10000}),/receipt/)
await money('expense',imported)
await db.exec('update gewerkora_billing.issuer_profile set issuance_enabled=true')
await assert.rejects(money(),/Owner staging/)
await db.exec('update gewerkora_billing.issuer_profile set issuance_enabled=false;delete from gewerkora_v2.owner_identity')
await assert.rejects(money(),/Owner staging/)
console.log('PASS R280 · tax, controls, cancellation, delivery, instalments, overpayment, close, expenses and guards')
await db.close()
