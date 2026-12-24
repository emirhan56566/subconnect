// Reuse the isolated R100 finance fixture. Minimal legacy views stand in for the hosted ERP.
import fs from 'node:fs'
const base=fs.readFileSync('integration/finance100.test.mjs','utf8')
const fixture=`
create table gewerkora_erp.case_numbers(job_id uuid,kind text);
insert into gewerkora_erp.case_numbers values(auth.uid(),'order');
create table gewerkora_erp.case_invoices(job_id uuid);
create function gewerkora_erp.work110(text,jsonb) returns jsonb language sql as $$select '{}'::jsonb /* coalesce(w.stage,'new')<>'done' */$$;
create function gewerkora_erp.hub27(uuid,text,jsonb) returns jsonb language sql as $$select '{}'::jsonb /* b.created_at,w.stage,w.followup_on */$$;
create function gewerkora_erp.case_worklist_record(text,text,text,integer) returns jsonb language sql as $$
select '{}'::jsonb /* gewerkora_erp.process_state(j.id) process
coalesce((process->>'closed')::boolean,false)
coalesce((process->>'closed')::boolean,false)
coalesce((process->>'closed')::boolean,false)
p_filter='all' OR p_filter=traffic
'active',count(*) FILTER(WHERE workflow_status='active') */$$;
`
const checks=`
const projection=async()=> (await db.query("select gewerkora_erp.status170(auth.uid(),gewerkora_erp.process_state(auth.uid()),auth.uid()) s,gewerkora_erp.stage170(auth.uid(),'new') stage")).rows[0]
assert.equal((await projection()).stage,'done')
assert.equal((await projection()).s.trail170[0].snapshot.paid,29750)
await assert.rejects(req('reopen170',{reason:' '}))
const old=v
await act('reopen170',{reason:'Reklamation'})
assert.equal((await projection()).s.label170,'reopened')
assert.equal((await projection()).stage,'new')
assert.equal((await read()).bill.paid,29750)
v=old
await assert.rejects(req('stage'))
await read()
await act('stage')
await act('finish')
assert.equal((await projection()).s.trail170.length,3)
await db.exec("insert into gewerkora_erp.support_tickets values(1,auth.uid())")
assert.equal((await projection()).s.label170,'blocked')
await db.exec('delete from gewerkora_erp.support_tickets')
`
const suite=base.replace('let b=null,v=null',()=> 'await db.exec('+JSON.stringify(fixture)+');await db.exec(fs.readFileSync("integration/close170.sql","utf8"));let b=null,v=null').replace('assert((await read()).finished)',m=>m+checks)
assertSuite()
function assertSuite(){if(!suite.includes(checks)||!suite.includes('close170.sql'))throw Error('Missing fixture')}
await import('data:text/javascript;base64,'+Buffer.from(suite.replace("'@electric-sql/pglite'",JSON.stringify(import.meta.resolve('@electric-sql/pglite')))).toString('base64'))
console.log('R170 completion, reopen, conflict, ticket and re-close OK')
