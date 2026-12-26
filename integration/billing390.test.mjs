// Run the entire R280 lifecycle with the exact additional R390 database trigger.
import {readFileSync} from 'node:fs'
const sql=readFileSync('integration/ops390.sql','utf8')
const change=sql.slice(sql.indexOf('create function gewerkora_erp.bill390()'),sql.indexOf('create function public.gw_ops390('))
if(!change.includes('create trigger verify390'))throw Error('Missing bill trigger')
const baseline=readFileSync('integration/money280.test.mjs','utf8')
const start='const money=async('
if(!baseline.includes(start))throw Error('R280 fixture changed')
const test=baseline.replace(start,()=> 'await db.exec('+JSON.stringify('create function gewerkora_erp.owner350() returns uuid language sql as $$select user_id from gewerkora_v2.owner_identity$$;'+change)+');\n'+start)
await import('data:text/javascript;base64,'+Buffer.from(test.replace("'@electric-sql/pglite'",JSON.stringify(import.meta.resolve('@electric-sql/pglite')))).toString('base64'))
console.log('PASS R390 · integrated lifecycle with the additional database trigger')
