import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const db=new PGlite()
const base=fs.readFileSync('integration/finance100.test.mjs','utf8')
for(const m of base.split('let b=null')[0].matchAll(/await db.exec\(`([\s\S]*?)`\)/g))await db.exec(m[1])
for(const name of ['progress91','finance100'])await db.exec(fs.readFileSync('integration/'+name+'.sql','utf8'))
await db.exec(`
create table gewerkora_v2.jobs(id uuid,kind text,title text);
create table gewerkora_v2.request_contacts(job_id uuid,contact_email text);
insert into gewerkora_v2.request_contacts values(auth.uid(),'test@example.org');
create table gewerkora_erp.case_numbers(job_id uuid,code text);
insert into gewerkora_erp.case_numbers values(auth.uid(),'ANF-123');
create table gewerkora_erp.master190(owner_id uuid,rev int,code text,data jsonb);
create table gewerkora_erp.links190(owner_id uuid,job uuid,code text);
create function public.gw_post29(uuid,text,jsonb) returns jsonb language sql as $$select $3$$;
insert into gewerkora_v2.jobs values(auth.uid(),'request');
create table gewerkora_v2.case_tasks(id uuid,due_on date,done_at timestamp);
create function gewerkora_erp.case_number_info(uuid) returns jsonb language sql as $$select '{}'::jsonb$$;
create table gewerkora_erp.post29(id uuid,job uuid,kind text,subject text,address text,body text,created timestamp,parent uuid,attachment uuid,task uuid);
create table gewerkora_erp.trail29(id bigint,msg uuid,state text);
insert into gewerkora_erp.post29 values(auth.uid(),auth.uid(),'in','Rückfrage','test@example.org','Termin',now());
insert into gewerkora_erp.trail29 values(1,auth.uid(),'Eingang');
create table gewerkora_erp.partner_master(id uuid,name text);
create table gewerkora_erp.lots55(id uuid,actor uuid,title text,trade text,region text,deadline date,job uuid,lines jsonb,cancelled timestamp,created timestamp);
create table gewerkora_erp.invites55(lot uuid,partner uuid,state text,valid date,prices jsonb,total bigint,seen timestamp);
insert into gewerkora_erp.lots55 values(auth.uid(),auth.uid(),'Los','Test','Ort',current_date+3,auth.uid(),'[{}]',null,now());
insert into gewerkora_erp.partner_master values(auth.uid(),'Firma');
insert into gewerkora_erp.invites55 values(auth.uid(),auth.uid(),'Angebot',current_date+20,'[100]',100);
`)
await db.exec(fs.readFileSync('integration/desk220.sql','utf8'))
const call=async(section,op='read',data={})=>(await db.query('select public.gw_desk220($1,$2) r',[op,{section,confirm:'yes',...data}])).rows[0].r
const id=(await db.query('select auth.uid() id')).rows[0].id
assert.equal((await call('mail')).rows.length,1)
assert.equal((await call('mail','read',{query:'kein Treffer'})).rows.length,0)
const incoming={address:'test@example.org',subject:'Betrifft ANF-123',job:id,body:'Rückfrage',ref:'ABC'}
assert.equal((await call('mail','suggest',incoming)).matches[0].exact,true)
assert.equal((await call('mail','incoming',incoming)).ref,'ABC')
await assert.rejects(call('mail','incoming',{...incoming,address:'other@example.org'}))
const lot=(await call('tender')).rows[0]
const t={ref:lot.id,partner:id,rev:0,note:'Testgrund'}
await assert.rejects(call('tender','recommend',t))
await call('tender','shortlist',t)
await assert.rejects(call('tender','shortlist',t))
const latest=async()=> (await call('tender')).rows[0].trail[0].id
await call('tender','recommend',{...t,rev:await latest()})
await assert.rejects(call('tender','question',{...t,rev:await latest()}))
await call('tender','withdraw',{...t,rev:await latest()})
const fin=(op,p)=>call('finance',op,p)
const bill=async()=> (await fin('read')).rows[0]
const x=await bill()
const tx={ref:'REF-1',amount:-1000,date:'2025-01-01',items:[{bill:x.id,num:x.num,rev:x.rev,cents:1000}]}
await assert.rejects(fin('reconcile',{...tx,amount:-1200}))
assert.equal((await bill()).paid,x.paid)
await fin('reconcile',tx)
const y=await bill()
assert.equal(y.paid,x.paid-1000)
tx.items[0].rev=y.rev
await assert.rejects(fin('reconcile',tx))
assert.equal((await bill()).paid,y.paid)
await fin('reconcile',{...tx,ref:'REF-2',amount:1000})
assert.equal((await bill()).paid,x.paid)
await db.exec("insert into gewerkora_erp.bills100(job,actor,num,state,gross) values(gen_random_uuid(),auth.uid(),'TEST-2','sent',1000),(gen_random_uuid(),auth.uid(),'TEST-3','sent',1000)")
const parts=(await fin('read')).rows.filter(v=>v.num.startsWith('TEST-')).sort((a,b)=>a.id-b.id).map(v=>({bill:v.id,num:v.num,rev:v.rev,cents:500}))
const split={ref:'REF-3',date:tx.date,amount:1000,items:parts}
await assert.rejects(fin('reconcile',{...split,items:[parts[0],{...parts[1],rev:42}]}))
const amounts=async()=> (await fin('read')).rows.filter(v=>v.num.startsWith('TEST-')).map(v=>v.paid)
assert.deepEqual(await amounts(),[0,0])
await fin('reconcile',split)
assert.deepEqual(await amounts(),[500,500])
const rec={ref:'test',seller:'Muster',number:'123',format:'Invoice',xml:'<Invoice><ID>123</ID></Invoice>',cents:100}
await fin('receive',rec)
await assert.rejects(fin('receive',rec))
const e=(await fin('read')).events[0]
assert.equal((await fin('original',{id:e.id})).xml,rec.xml)
await fin('reviewed',{ref:e.ref,note:'Test ok'})
await assert.rejects(fin('rejected',{ref:e.ref,note:'Test nein'}))
await db.exec('update gewerkora_billing.issuer_profile set issuance_enabled=true')
await assert.rejects(call('mail'))
await db.exec('update gewerkora_billing.issuer_profile set issuance_enabled=false;delete from gewerkora_v2.owner_identity')
await assert.rejects(call('finance'))
console.log('PASS R220 · rights, tender, mail, payment rollback, deduplication, credit, import, review')
await db.close()
