import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const db=new PGlite(),id=n=>'00000000-0000-4000-8000-00000000000'+n,j=id(4)
await db.exec(`
create role anon;create role authenticated;create role service_role;
create schema auth;create schema gewerkora_erp;create schema gewerkora_v2;create schema gewerkora_admin_security;
create function auth.uid() returns uuid language sql as $$select nullif(current_setting('app.who',true),'')::uuid$$;
create function gewerkora_admin_security.require_lease() returns void language sql as $$select 1$$;
create table auth.users(id uuid,email_confirmed_at timestamptz);
create table gewerkora_v2.settings(singleton boolean,staging_enabled boolean);
insert into gewerkora_v2.settings values(true,true);
create table gewerkora_v2.staff_members(user_id uuid);
create table gewerkora_v2.owner_identity(user_id uuid);
insert into gewerkora_v2.owner_identity values('${id(1)}');
create table gewerkora_v2.cloud_testers(user_id uuid);
create table gewerkora_v2.jobs(id uuid primary key, sector text,region text,kind text,status text);
insert into gewerkora_v2.jobs values('${j}','Maler','Koblenz','sos','active');
create table gewerkora_erp.directory55(partner uuid primary key,account uuid,trade text,region text,slots int,verified boolean,blocked boolean,valid date);
create function gewerkora_erp.hold55(uuid) returns boolean language sql as $$select false$$;
create function public.gw_v2_cloud_allowed(uuid) returns boolean language sql as $$select true$$;
create function gewerkora_erp.tender55(uuid,text,jsonb) returns jsonb language sql as $$select '{"enabled":true}'::jsonb$$;
`)
await db.exec(fs.readFileSync('integration/flow161.sql','utf8'))
const as=async n=>db.exec(n?'set app.who=\''+id(n)+'\'':"set app.who=''")
const call=async(op,p={})=>(await db.query('select public.gw_flow161($1,$2) x',[op,p])).rows[0].x
await db.exec('set role anon')
assert.deepEqual(await call('profiles'),[])
await assert.rejects(call('pool'))
await db.exec('reset role')
for(const n of [2,3]){
 await as(n);await db.exec("insert into auth.users values(auth.uid(),now());insert into gewerkora_v2.cloud_testers values(auth.uid());insert into gewerkora_erp.directory55 values(auth.uid(),auth.uid(),'Maler','Koblenz',2,true,false,current_date+45)")
 await call('capacity',{alias:'Team '+n,listed:n===2,alerts:true,until_day:new Date(Date.now()+86400000).toISOString().slice(0,10),capacity:1})
 await assert.rejects(call('read',{job:j}))
}
assert.equal((await call('profiles')).length,1)
await as(1)
await assert.rejects(call('dispatch',{job:j,rev:0}))
await call('qualify',{job:j,rev:0,answers:{contact:true,scope:true,release:true}})
await assert.rejects(call('dispatch',{job:j,rev:0}))
await call('dispatch',{job:j,rev:1})
await as(3);assert.equal((await call('feed')).calls.length,0);await assert.rejects(call('take',{job:j}))
await db.exec("update gewerkora_erp.flow161 set started=now()-interval '6 minutes'")
assert.equal((await call('feed')).calls.length,1)
await call('take',{job:j});await assert.rejects(call('take',{job:j}))
await as(2);await assert.rejects(call('take',{job:j}))
await as(1);await call('rate',{job:j,rev:3,rating:5,done:'yes'})
await call('sign',{job:j,rev:4,confirm:'yes',name:'Test',hash:'a'.repeat(64)})
assert.equal((await call('read',{job:j})).history.length,5)
assert.equal((await call('pool')).length,2)
console.log('PASS 161 access, opt-in, revision, dispatch timeout, single winner, review, test signature')
await db.close()
