import assert from "node:assert/strict"
// Run the entire R280 lifecycle with the exact additional R390 database trigger.
import {readFileSync} from 'node:fs'
const sql=readFileSync('integration/ops390.sql','utf8')
const change=sql.slice(sql.indexOf('create function gewerkora_erp.bill390()'),sql.indexOf('create function public.gw_ops390('))+readFileSync('integration/billing400.sql','utf8')
if(!change.includes('create trigger verify390'))throw Error('Missing bill trigger')
const baseline=readFileSync('integration/money280.test.mjs','utf8')
const start='const money=async('
if(!baseline.includes(start))throw Error('R280 fixture changed')
const test=baseline.replace(start,()=> 'await db.exec('+JSON.stringify('create function gewerkora_erp.owner350() returns uuid language sql as $$select user_id from gewerkora_v2.owner_identity$$;'+change)+');\n'+start)
const locked=`
const snapshot400=await read()
for(const patch of ["doc='{}'","num='NEU'","gross=gross+1","state='draft'","state='approved'","actor=gen_random_uuid()","job=gen_random_uuid()","legacy=999"]){
 await assert.rejects(db.query('update gewerkora_erp.bills100 set '+patch+' where id=$1',[b]),/R400 locked/)
}
await assert.rejects(db.query('delete from gewerkora_erp.bills100 where id=$1',[b]),/R400 locked/)
await assert.rejects(db.exec("update gewerkora_erp.events100 set payload='{}'"),/R400 locked/)
await assert.rejects(db.exec("update gewerkora_erp.invoice_trials83 set pdf=null"),/R400 legacy/)
await assert.rejects(db.exec("insert into gewerkora_erp.invoice_trials83(id) values(4901)"),/R400 legacy/)
await assert.rejects(req('save',{doc}))
assert.deepEqual((await read()).doc,snapshot400.doc)
`
const pre="await req('pay',{amount:9700});"
assert(test.includes(pre))
const retry="await req('dispatch280');await read()"
assert(test.includes(retry))
const instrumented=test.replace(retry,()=>retry+`
const beforeBounce=await read()
await req('fail280',{reason:'Simulation unzustellbar'})
assert.equal((await read()).delivery280,'failed')
await assert.rejects(req('save',{doc}))
await req('send',mail);await read()
await req('dispatch280');assert.deepEqual((await read()).doc,beforeBounce.doc)`).replace(pre,()=>locked+pre+"assert.deepEqual((await read()).doc,snapshot400.doc);")
await import('data:text/javascript;base64,'+Buffer.from(instrumented.replace("'@electric-sql/pglite'",JSON.stringify(import.meta.resolve('@electric-sql/pglite')))).toString('base64'))
console.log('PASS R400 · immutable invoice, original, events, legacy writes, credits and follow-up')
