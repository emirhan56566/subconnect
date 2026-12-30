// Pass only synthetic rows from cases650.py into disposable PostgreSQL.
// The upstream process projection is a fixture. The lifecycle RPC and close rules are real.
import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
const rows=JSON.parse(fs.readFileSync(0,'utf8'))
assert.equal(rows.length,100)
const read=f=>fs.readFileSync('integration/'+f,'utf8')
const db=new PGlite()
const base=read('finance100.test.mjs').split('let b=null')[0]
await new Function('db','fs','return (async()=>{'+base.slice(base.indexOf('await db.exec'))+'})()')(db,fs)
const legacy=read('close170.test.mjs').split('const fixture=`')[1].split('`')[0]
await db.exec(legacy)
await db.exec(read('close170.sql'))
await db.exec(`
create table public.orders650(id uuid primary key,code text unique,gross bigint,ref text unique);
create or replace function gewerkora_erp.process_state(uuid) returns jsonb language sql as $$
 select jsonb_build_object('job_id',$1,'pilot',false,'closed',false,'accepted',true,'process_hash',o.code,'fee_gross_cents',o.gross,'steps',
 (select jsonb_agg(jsonb_build_object('phase_no',case when i<=26 then 8 else 10 end,'key',case i when 26 then 'success' when 27 then 'tasks' when 28 then 'report' end,'hash',o.ref,'done',true)) from generate_series(1,28)i))
 from public.orders650 o where o.id=$1$$;`)
let order=0
for(const row of rows){
 const j='65000000-0000-4000-8000-'+String(++order).padStart(12,'0')
 assert.equal(row.id,j)
 await db.query('insert into public.orders650 values($1,$2,$3,$4)',[j,row.job,row.gross,row.invoice])
 await db.query("insert into gewerkora_erp.case_numbers values($1,'order')",[j])
 let b=null,rev=null
 const req=async(op,p={})=>(await db.query('select public.gw_finance100($1,$2,$3,$4,$5) r',[j,op,b,rev,{...p,confirm:'yes'}])).rows[0].r
 const run=async(op,p)=>{
  const result=await req(op,p)
  assert.equal(result.saved,op)
  b=result.id
  const state=await req('read')
  assert.equal(state.job,j)
  rev=state.bill.rev
  return state
 }
 const doc={issuer:'G',address:'B',customer:row.job,destination:'Neuwied',iban:'test',date:'2026-12-01',due:'2026-12-15',period:'Dezember',project:row.trade,email:row.email,lines:[{qty:'1',price:String(row.net),tax:'19',title:row.invoice}]}
 await run('new')
 await run('submit',{doc})
 if(order%5===0){await run('reject',{reason:'Testkorrektur'});await run('submit',{doc})}
 await run('approve',{seen:'yes'})
 await run('send',{to:row.email,subject:'Test',body:row.job})
 if(order%2){await run('pay',{amount:10000});await assert.rejects(req('commission'),/Version changed/)}
 assert.equal((await run('pay',{amount:row.gross-(order%2?10000:0)})).bill.paid,row.gross)
 for(const op of ['commission','settle','stage','finish'])await run(op)
 if(order%10===0){
  assert.equal((await run('reopen170',{reason:'Kontrolle'})).finished,false)
  await run('stage');await run('finish')
 }
 assert((await req('read')).finished)
 const check=await db.query("select gewerkora_erp.status170($1,gewerkora_erp.process_state($1),auth.uid())->>'label170' label",[j])
 assert.equal(check.rows[0].label,'done')
}
assert.equal((await db.query("select count(distinct o.code)::int n from public.orders650 o join gewerkora_erp.bills100 b on b.job=o.id where b.paid=o.gross and b.finished=o.code and b.doc->>'customer'=o.code")).rows[0].n,100)
await db.close()
console.log('PASS 100/100 status170 done, including 50 split payments, 20 corrections and 10 reopens')
