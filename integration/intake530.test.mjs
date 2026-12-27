import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const db=new PGlite()
const job='11111111-1111-4111-8111-111111111111',owner='22222222-2222-4222-8222-222222222222',code='a'.repeat(64)
const other='33333333-3333-4333-8333-333333333333'
await db.exec(`
create role anon;create role authenticated;create role service_role;
create schema gewerkora_v2;create schema auth;create schema gewerkora_erp;
create schema gewerkora_billing;create schema gewerkora_admin_security;
create function auth.uid() returns uuid language sql as $$select nullif(current_setting('fixture.uid',true),'')::uuid$$;
create function gewerkora_erp.owner350() returns uuid language sql as $$select '${owner}'::uuid$$;
create function gewerkora_admin_security.owner_session() returns uuid language sql as $$select '${owner}'::uuid$$;
create function gewerkora_admin_security.mfa_state(uuid) returns jsonb language sql as $$select '{"aal2":true}'::jsonb$$;
create table gewerkora_admin_security.action_leases(session_id uuid,actor_id uuid,last_activity timestamptz,opened_at timestamptz);
create function gewerkora_erp.is_pilot_case(uuid) returns boolean language sql as $$select false$$;
create function public.gw_v2_cloud_allowed(uuid) returns boolean language sql as $$select true$$;
create table gewerkora_v2.settings(singleton boolean,staging_enabled boolean);
insert into gewerkora_v2.settings values(true,true);
create table gewerkora_billing.compliance_profile(singleton boolean,legal_release_enabled boolean);
insert into gewerkora_billing.compliance_profile values(true,false);
create table gewerkora_billing.issuer_profile(singleton boolean,issuance_enabled boolean);
insert into gewerkora_billing.issuer_profile values(true,false);
create table gewerkora_v2.jobs(id uuid primary key,status text,kind text,created_at timestamptz,published_at timestamptz);
insert into gewerkora_v2.jobs values('${job}','pending','sos',now(),null);
create table gewerkora_v2.test_request_details(job_id uuid,actor uuid,postal_code text,trade text,created_at timestamptz);
insert into gewerkora_v2.test_request_details values('${job}',null,'56566','Elektro',now()),('${other}',null,'56566','Elektro',now()-interval '10 minutes');
create table gewerkora_v2.request_contacts(job_id uuid,contact_email text);
insert into gewerkora_v2.request_contacts values('${job}','test@example.invalid'),('${other}','TEST@example.invalid');
create table gewerkora_v2.guest_test_codes(job_id uuid,purpose text,code_hash bytea,used_at timestamptz,revoked_at timestamptz,expires_at timestamptz);
insert into gewerkora_v2.guest_test_codes values('${job}','request',sha256(convert_to('${code}','UTF8')),now(),null,now()+interval '1 day');
`)
await db.exec(fs.readFileSync('integration/intake530.sql','utf8'))
const pdf={type:'pdf',data:Buffer.from('%PDF-1.6 test').toString('base64')}
const jpg={type:'jpeg',data:Buffer.from('ffd8ff0123456789abcdef','hex').toString('base64')}
const send=async(files=[pdf,jpg],key=code)=>(await db.query('select public.gw_attach530($1,$2,$3) r',[job,key,JSON.stringify(files)])).rows[0].r
const check=async(slot=0)=>(await db.query('select public.gw_inbox530($1,$2) r',[job,slot])).rows[0].r
await db.exec('set role anon')
await assert.rejects(check(),/permission denied/)
await assert.rejects(db.exec('select * from gw_intake530.files'),/permission denied/)
await assert.rejects(send([pdf],'b'.repeat(64)),/access/)
await assert.rejects(send([pdf,pdf]),/limit/)
await assert.rejects(send([pdf,{...jpg,type:'png'}]),/format/)
await assert.rejects(send([pdf,jpg,pdf,jpg]),/limit/)
assert.equal((await send()).count,2)
assert.equal((await send()).count,2)
await assert.rejects(send([jpg,pdf]),/sealed/)
await db.exec(`reset role;set role authenticated;set fixture.uid='${owner}'`)
await assert.rejects(check(),/access/)
await db.exec(`reset role;insert into gewerkora_admin_security.action_leases values('${owner}','${owner}',now(),now());set role authenticated`)
assert.equal((await check()).duplicate,true)
assert.equal((await check()).files.length,2)
assert.equal((await check(1)).data,pdf.data)
await db.exec(`reset role;update gewerkora_v2.jobs set created_at=now()-interval '1 hour';set fixture.uid='';set role anon`)
await assert.rejects(send(),/access/)
await db.close()
console.log('R530 database OK: rights, file type and count, no partial write, replay, owner lease, duplicate, expiry')
