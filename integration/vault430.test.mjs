// Standalone PostgreSQL + real renderer + isolated object service. Never uses network or a user JWT.
import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {createHash} from 'node:crypto'
import {createRequire} from 'node:module'
import {layout430} from './layout430.js'
const read=p=>fs.readFileSync('integration/'+p,'utf8')
const fixture=read('money280.test.mjs').split("const money=async(")[0]
const db=new PGlite()
const load=new Function('db','fs','return (async()=>{'+fixture.slice(fixture.indexOf('const base='))+'})()')
await load(db,fs)
const once=async(sql,v=[])=>(await db.query(sql,v)).rows[0]
const setup=read('ops390.sql')
await db.exec(`
create function gewerkora_erp.owner350() returns uuid language sql as $$select user_id from gewerkora_v2.owner_identity where exists(select from gewerkora_billing.issuer_profile where not issuance_enabled)$$;
create schema storage;
create table storage.buckets(id text primary key, public boolean);
create table storage.objects(bucket_id text,name text,metadata jsonb,unique(bucket_id,name));
create table gewerkora_erp.case_file_archive(id uuid primary key default gen_random_uuid(),job_id uuid,actor_id uuid,bytes bytea,filename text,mime text,created_at timestamptz default now());
`+setup.slice(setup.indexOf('create function gewerkora_erp.bill390()'),setup.indexOf('create function public.gw_ops390('))+read('billing400.sql'))
try{await db.exec(read('vault430.sql'))}catch(e){console.error(e.message,e.where,e.position,read('vault430.sql').slice(e.position-32,+e.position+32));process.exit(1)}
const actor=(await once('select auth.uid() id')).id
const vault=async(op,p={})=>(await once('select public.gw_vault430($1,$2) r',[op,p])).r
const bill=async(op,b=null,v=null,p={})=>(await once('select public.gw_finance100(auth.uid(),$1,$2,$3,$4) r',[op,b,v,{...p,confirm:'yes'}])).r
const status=async id=>(await bill('read',id)).bill
const action=async(op,id,p)=>bill(op,id,(await status(id)).rev,p)
const get=async()=>(await vault('list')).rows
const mustFail=async(q,pattern)=>assert.rejects(q,pattern)
const hash=v=>createHash('sha256').update(v).digest('hex')
const blobs=new Map()
const require=createRequire(new URL('./scan390/package.json',import.meta.url))
const renderer=read('vault430.edge.js')
const handler=new Function('pdf','fonts','layout430',renderer.slice(renderer.indexOf('pdf.addVirtual')).split('if(import.meta.main)')[0].replace('export async','async')+';return handle430')(
 require('pdfmake/build/pdfmake.js'),require('pdfmake/build/vfs_fonts.js'),layout430)
const json=(data,status=200)=>Response.json(data,{status})
const service=async(url,o)=>{
 const path=new URL(url).pathname
 const data=typeof o.body==='string'?JSON.parse(o.body):null
 if(path.endsWith('gw_vault430')){
  assert.equal(o.headers.Authorization,'Bearer user')
  return json(await vault(data.op,data.p))
 }
 assert.equal(o.headers.Authorization,'Bearer service')
 if(path.endsWith('gw_store430')){
  const {a,f,j,k,label,m,h,n}=data
  return json((await once('select public.gw_store430($1,$2,$3,$4,$5,$6,$7,$8) r',[a,f,j,k,label,m,h,n])).r)
 }
 if(path.endsWith('/bucket/gw-vault430'))return blobs.size?json({public:false}):json({},404)
 if(path.endsWith('/bucket')){
  assert.equal(data.public,false)
  await db.exec("insert into storage.buckets values ('gw-vault430',false)")
  blobs.set('bucket',true);return json({})
 }
 const h=path.split('/').pop()
 if(o.method==='POST'){
  assert.equal(hash(o.body),h)
  if(blobs.has(h))return json({},409)
  blobs.set(h,o.body)
  await db.query("insert into storage.objects values ('gw-vault430',$1,$2)",[actor+'/'+h,{size:o.body.length}])
  return json({})
 }
 assert(blobs.has(h))
 return new Response(blobs.get(h))
}
const worker=async(op,id,file,custom=service)=>{
 const params=file?{op,job:actor,kind:'proof',title:'Test.pdf'}:{op,id}
 const res=await handler(new Request('https://localhost/?'+new URLSearchParams(params),{method:'POST',headers:{Authorization:'Bearer user','Content-Type':'application/pdf'},body:file}),
  k=>({SUPABASE_URL:'https://mock',SUPABASE_ANON_KEY:'anon',SUPABASE_SERVICE_ROLE_KEY:'service'})[k],custom)
 if(!res.ok)throw Error((await res.json()).error)
 return ['fetch','backup'].includes(op)?Buffer.from(await res.arrayBuffer()):res.json()
}
const demo=(await get())[0]
assert.equal(demo.source,'legacy')
assert.equal((await worker('fetch',demo.id)).toString(),'x')
const check=await once("select has_function_privilege('authenticated','public.gw_store430(uuid,uuid,uuid,text,text,text,text,integer)','execute') a,has_table_privilege('authenticated','gewerkora_erp.vault430','select') b,has_function_privilege('anon','public.gw_vault430(text,jsonb)','execute') c")
assert.deepEqual(check,{a:false,b:false,c:false})
await mustFail(vault('correct',{job:actor,bill:demo.bill,rev:1,reason:'Fehler',confirm:'yes'}),/refund/)
await action('cancel',demo.bill,{reason:'Fehler'})
await action('refund',demo.bill,{amount:29750,reason:'Test'})
const id=(await action('replace',demo.bill)).id
const today=(await bill('read',id)).today
const doc={recipient190:'custom',issuer:'Muster',address:'B',customer:'Yılmaz Übung',destination:'Straße 1',taxId:'TEST',iban:'test',date:today,due:today,period:'Test',project:'P',email:'a@example.org',lines:[{qty:'1',price:'250',tax:'19',title:'V'}]}
await db.query("select public.gw_master190('save',auth.uid(),$1)",[{kind:'company',rev:0,data:{issuer:'Muster',buyer:'KD',supplier:'FB',regime:'regular',tax:'19'}}])
await action('submit',id,{doc})
await action('approve',id,{seen:'yes'})
const mail={to:doc.email,subject:'Test',body:'Test'}
await mustFail(action('send',id,mail),/R430 pending/)
const fresh=(await get()).find(x=>x.bill===id)
assert(!fresh.digest)
assert((await vault('pending')).ids.includes(fresh.id))
const seal=await worker('seal',fresh.id)
const original=await worker('fetch',fresh.id)
assert.equal(hash(original),seal.digest)
assert(!(await vault('pending')).ids.includes(fresh.id))
assert.equal(original.subarray(0,5).toString(),'%PDF-')
assert(original.length<100000)
await action('send',id,mail)
await action('dispatch280',id)
await action('deliver280',id)
await vault('resend',{id:fresh.id,confirm:'yes'})
const before=await status(id)
const correction={job:actor,bill:id,rev:before.rev,confirm:'yes',reason:'Falsche Anschrift'}
await mustFail(vault('correct',{...correction,reason:''}),/reason/)
assert.equal((await status(id)).state,'sent')
const fix=await vault('correct',correction)
await mustFail(vault('correct',correction),/Version/)
await mustFail(vault('resend',{id:fresh.id,confirm:'yes'}),/resend/)
assert.equal((await status(fix.id)).replaces,before.num)
await action('submit',fix.id,{doc:{...doc,destination:'Testweg 4'}})
await action('approve',fix.id,{seen:'yes'})
for(const x of await get())if(!x.digest)await worker('seal',x.id)
const rows=await get()
const reverse=rows.find(x=>x.kind==='cancel'&&x.bill===id),replacement=rows.find(x=>x.bill===fix.id)
assert.equal(reverse.cents,-29750)
assert.equal(replacement.replaces,fresh.num)
assert.equal(rows.reduce((n,x)=>n+x.cents,0),29750)
assert.equal(new Set(rows.map(x=>x.digest)).size,5)
assert.equal((await status(id)).state,'cancelled')
await mustFail(db.exec("update gewerkora_erp.bills100 set gross=gross+1 where id="+id),/locked/)
await mustFail(db.exec("delete from gewerkora_erp.vault430"),/immutable/)
await mustFail(db.exec("delete from gewerkora_erp.log430"),/immutable/)
await vault('policy',{id:fresh.id,note:'Prüfung',review:today,hold:true})
assert((await get()).find(x=>x.id===fresh.id).hold)
const n=blobs.size
for(let i=0;i<8;i++){
 await vault('qr',{id:fresh.id})
 assert.deepEqual(await worker('fetch',fresh.id),original)
}
assert.equal(blobs.size,n)
const file=Buffer.from('%PDF-1.4\nTest')
assert(!(await worker('upload',null,file)).duplicate)
assert((await worker('upload',null,file)).duplicate)
assert.equal(blobs.size,n+1)
const xml='\ufeff<Invoice>Test original</Invoice>\r\n'
await db.query("insert into gewerkora_erp.audit220(actor,section,ref,action,payload) values(auth.uid(),'finance','Test','receive',$1)",[{number:'XML01',xml}])
assert.deepEqual(await worker('fetch',(await get()).find(x=>x.kind==='xml').id),Buffer.from(xml))
await mustFail(db.exec("delete from gewerkora_erp.audit220 where action='receive'"),/immutable/)
const backup=new Map()
for(const x of await get())backup.set(x.digest,await worker('backup',x.id))
blobs.set(seal.digest,Buffer.from('bad'))
await mustFail(worker('fetch',fresh.id),/integrity/)
for(const [k,v] of backup)if(blobs.has(k))blobs.set(k,v)
assert.deepEqual(await worker('fetch',fresh.id),original)
if(process.argv.includes('--browser')){
 const readline=await import('node:readline')
 console.log(JSON.stringify({actor,doc,id,reverse,original:original.toString('base64'),fresh}))
 for await(const line of readline.createInterface({input:process.stdin})){
  const {op,p,task}=JSON.parse(line)
  try{console.log(JSON.stringify(task==='bill'?await bill(op,p.id):await vault(op,p)))}catch(e){console.log(JSON.stringify({err:e.message}))}
 }
}
// Two test jobs share a file, with two references and one object.
const other='21111111-1111-4111-8111-111111111111'
await db.query("insert into gewerkora_v2.jobs(id,title,kind) values($1,'Zweitakte','request')",[other])
const shared=(await once("select public.gw_store430(auth.uid(),null,$1,'proof','Zweitakte','application/pdf',$2,$3) r",[other,hash(file),file.length])).r
assert(shared.duplicate)
assert.equal((await vault('list')).stats.avoided,file.length)
assert.equal(blobs.size,n+1)
await db.exec('update gewerkora_billing.issuer_profile set issuance_enabled=true')
await mustFail(vault('list'),/access/)
await db.exec("update gewerkora_billing.issuer_profile set issuance_enabled=false;create or replace function auth.uid() returns uuid language sql as 'select gen_random_uuid()'")
await mustFail(vault('fetch',{id:fresh.id}),/access/)
console.log('PASS R430 · protected storage, duplicate checks, linked correction, QR, locked original, XML, restore. PDF bytes',original.length)
await db.close()
