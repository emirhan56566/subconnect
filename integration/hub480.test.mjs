// Standalone PostgreSQL test. Load the real R29 ingress, R220, R480 and isolated fixture tables.
import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const db=new PGlite()
const read=p=>fs.readFileSync(p,'utf8')
const fixture=read('integration/desk220.test.mjs').split('const call=')[0]
await new Function('db','fs','return (async()=>{'+fixture.slice(fixture.indexOf('const base='))+'})()')(db,fs)
const once=async(sql,v=[])=>(await db.query(sql,v)).rows[0]
const id=(await once('select auth.uid() id')).id,other='22222222-2222-4222-8222-222222222222',uid='33333333-3333-4333-8333-333333333333'
await db.exec(`
drop table gewerkora_erp.trail29, gewerkora_erp.post29;
drop function public.gw_post29(uuid,text,jsonb);
alter table gewerkora_v2.jobs add primary key(id),add created_at timestamptz default now();
alter table gewerkora_erp.case_numbers add kind text default 'inquiry';
alter table gewerkora_erp.invites55 add primary key(lot,partner),add recipient uuid,add answered timestamptz;
update gewerkora_erp.invites55 set recipient='${other}',state='Offen';
update gewerkora_erp.lots55 set created=now()-interval '51 hours',deadline=current_date+1;
create table auth.users(id uuid,email text,email_confirmed_at timestamptz,deleted_at timestamptz);
insert into auth.users values('${other}','bid@example.org',now(),null);
create table gewerkora_erp.directory55(partner uuid,account uuid,verified boolean,blocked boolean,valid date);
insert into gewerkora_erp.directory55 values(auth.uid(),'${other}',true,false,current_date+30);
create table gewerkora_erp.vault430(id uuid,job uuid,actor uuid,sealed timestamp);
insert into gewerkora_erp.vault430 values(auth.uid(),auth.uid(),auth.uid(),now());
create table gewerkora_erp.marketing_sources(job uuid primary key,ad uuid);
create table gewerkora_erp.marketing_versions(rev int,snapshot jsonb);
create table gewerkora_erp.switch350(stopped boolean default false,last_tick timestamptz);
insert into gewerkora_erp.switch350 default values;
create table gewerkora_erp.case_file_archive(id uuid primary key);
create table gewerkora_erp.log26(actor uuid,op text,subject_id uuid,job uuid,detail text);
create function gewerkora_erp.owner350() returns uuid language sql as $$select user_id from gewerkora_v2.owner_identity where exists(select from gewerkora_billing.issuer_profile where not issuance_enabled)$$;
create function gewerkora_erp.allowed430(uuid,uuid) returns boolean language sql as $$select exists(select from gewerkora_v2.jobs where id=$2) and $1=gewerkora_erp.owner350()$$;
create function gewerkora_erp.hold55(uuid) returns boolean language sql as $$select false$$;
create function gewerkora_admin_security.require_fresh() returns uuid language sql as $$select auth.uid()$$;
create function gewerkora_erp.staff_actor() returns uuid language sql as $$select auth.uid()$$;
create function gewerkora_erp.ready390(uuid) returns boolean language sql as $$select exists(select from gewerkora_v2.staff_members where active and user_id=$1)$$;
create function gewerkora_erp.valid390(uuid,uuid,int) returns boolean language sql as $$select gewerkora_erp.ready390($1)$$;
insert into gewerkora_v2.staff_members values('${uid}','A',true);
`)
await db.exec(read('r29.sql').split('revoke all on function public.gw_post29')[0].split('end $$;')[0]+'end $$;')
await db.exec(read('integration/hub480.sql'))
const call=async(op,p={})=>(await once('select public.gw_hub480($1,$2) r',[op,{confirm:'yes',...p}])).r
const data=()=>call('read')
if(process.argv.includes('--bridge')){
 await db.exec(`
 alter table gewerkora_v2.jobs add region text default 'Berlin',add sector text default 'Bau';
 create function gewerkora_admin_security.owner_session() returns uuid language sql as $$select auth.uid()$$;
 create function gewerkora_admin_security.mfa_state(uuid) returns jsonb language sql as $$select jsonb_build_object('aal2',true)$$;
 insert into gewerkora_erp.marketing_versions values(1,jsonb_build_object(
 'ads',jsonb_build_array(jsonb_build_object('id',auth.uid(),'status','Entwurf','name','Kleinanzeigen Test','channel','k')),
 'channels',jsonb_build_array(jsonb_build_object('id','k','name','Kleinanzeigen')),
 'leads','[]'::jsonb,'config',jsonb_build_array(jsonb_build_object('budget',500)),
 'costs',jsonb_build_array(jsonb_build_object('ad',auth.uid(),'date',(now() at time zone 'Europe/Berlin')::date,'amount',20))));
 `)
 const sql=read('marketing.sql')
 await db.exec(sql.slice(sql.indexOf('create function public.gw_marketing_board'),sql.indexOf('create function public.gw_marketing_source')))

 const stdin=(await import('node:readline')).createInterface({input:process.stdin})
 console.log(JSON.stringify({id}))
 for await(const line of stdin){
  try{
   const {key,d}=JSON.parse(line)
   const result=key==='gw_hub480'?(await once('select public.gw_hub480($1,$2) r',[d.op,d.p])).r:
    key==='gw_marketing_board'?(await once('select public.gw_marketing_board() r')).r:
    key==='gw_finance100'?(await once("select public.gw_finance100(null,'list',null,null,'{}') r")).r:
    key==='gw_desk220'?(await once('select public.gw_desk220($1,$2) r',[d.op,d.p])).r:
    key==='gw_post29'?(await once('select public.gw_post29($1,$2,$3) r',[d.p_job,d.p_op,d.p_data])).r:null
   console.log(JSON.stringify(result))
  }catch(e){console.log(JSON.stringify({error:e.message}))}
 }
 await db.close();process.exit(0)
}
assert.equal(await call('provider'),true)
const input={ref:'eml480.1',address:'test@example.org',subject:'Rückfrage ANF-123',body:'Frage zum Termin',files:[]}
await db.exec("insert into gewerkora_erp.marketing_versions values(1,jsonb_build_object('ads',jsonb_build_array(jsonb_build_object('id',auth.uid(),'status','Entwurf')),'leads','[]'::jsonb))")
const source={job:id,ad:id,rev:1,note:'Testfall'}
await assert.rejects(call('source',{...source,ad:other}))
await assert.rejects(call('source',{...source,rev:0}))
await call('source',source)
await assert.rejects(call('source',source))
assert.equal((await once('select ad from gewerkora_erp.marketing_sources')).ad,id)
const msg=await call('receive',input)
assert.equal(msg.job,id)
assert.equal((await call('receive',input)).duplicate,true)
await assert.rejects(call('receive',{...input,body:'Änderung'}),/conflict/)
await assert.rejects(call('receive',{...input,ref:'bad',files:[{}]}),/input/)
assert.equal((await call('receive',{...input,address:'unknown@example.org',ref:'eml480.2'})).queued,true)
const missing=await call('receive',{...input,ref:'eml480.3',subject:'Frage'})
assert.equal(missing.queued,true)
assert.equal((await data()).queue.length,2)
await assert.rejects(call('route',{id:missing.id,job:other,note:'Test'}),/conflict/)
assert.equal((await call('route',{id:missing.id,job:id,note:'Test'})).job,id)
await assert.rejects(call('route',{id:missing.id,job:id,note:'Test'}))
assert.equal((await call('detail',{id:msg.msg})).body,input.body)
await call('signature',{note:'Gruß von Gewerkora'})
await call('note',{id:msg.msg,note:'Aktennotiz'})
await assert.rejects(call('attachment',{id:msg.msg,file:other}))
await call('attachment',{id:msg.msg,file:id})
await assert.rejects(call('attachment',{id:msg.msg,file:id}))
await call('assign',{id:msg.msg,note:'Bitte prüfen',person:uid,rev:0})
await assert.rejects(call('assign',{id:msg.msg,note:'Bitte prüfen',person:uid,rev:0}))
assert.equal((await call('detail',{id:msg.msg})).notes.length,3)
await db.exec("create or replace function auth.uid() returns uuid language sql as $$select '"+uid+"'::uuid$$")
await assert.rejects(data(),/access/)
await assert.rejects(call('provider'),/access/)
assert.equal((await call('mine')).rows.length,1)
await db.exec('update gewerkora_v2.staff_members set active=false')
await assert.rejects(call('mine'))
await db.exec("create or replace function auth.uid() returns uuid language sql as $$select '"+id+"'::uuid$$")
await assert.rejects(call('assign',{id:msg.msg,person:uid,note:'Test',rev:3}))
const tick=()=>db.exec('update gewerkora_erp.switch350 set last_tick=now()')
await tick();await tick()
assert.equal((await once('select count(*) n from gewerkora_erp.watch480')).n,2)
const bidder=await call('receive',{...input,ref:'eml480.4',address:'bid@example.org'})
assert.equal(bidder.job,id)
assert.equal((await data()).pending.length,2)
await call('response',{id:bidder.msg,note:'Eingang geprüft'})
assert.equal((await data()).pending.length,1)
await tick()
assert.equal((await once('select count(*) n from gewerkora_erp.watch480')).n,1)
await db.exec("update gewerkora_erp.switch350 set stopped=true")
assert.equal((await data()).pending.length,0)
await db.exec("update gewerkora_erp.switch350 set stopped=false; update gewerkora_erp.invites55 set state='Angebot'")
const award={lot:id,partner:id,rev:0,note:'Angebot vollständig',audit:null}
await assert.rejects(call('award',award))
await db.exec("insert into gewerkora_erp.audit220(actor,section,ref,action,payload) values(auth.uid(),'tender',auth.uid()::text,'recommend',jsonb_build_object('partner',auth.uid()))")
award.audit=1
const event=await call('award',award)
await assert.rejects(call('award',{...award,rev:event.revision}))
await call('addendum',{...award,rev:event.revision,amount:-2900})
assert.equal((await data()).pending.length,0)
assert.equal((await data()).signature,'Gruß von Gewerkora')
assert.equal((await once("select has_table_privilege('authenticated','gewerkora_erp.notes480','select') ok")).ok,false)
assert.equal((await once("select has_function_privilege('anon','public.gw_hub480(text,jsonb)','execute') ok")).ok,false)
await db.exec('update gewerkora_billing.issuer_profile set issuance_enabled=true')
await assert.rejects(data(),/access/)
console.log('PASS SQL R480 · routing, deduplication, staff revocation, reminders, state changes, awards, access')
await db.close()
