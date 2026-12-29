import {PGlite} from '@electric-sql/pglite'
import fs from 'node:fs'
import assert from 'node:assert/strict'
import {createInterface} from 'node:readline'
const db=new PGlite(),read=p=>fs.readFileSync(p,'utf8')
const fixture=read('integration/studio600.test.mjs').split('\nconst rpc=')[0]
await new Function('db','fs','read','return (async()=>{'+fixture.slice(fixture.indexOf('const fixture='))+'})()')(db,fs,read)
const once=async(sql,v=[])=>(await db.query(sql,v)).rows[0]
const job=(await once('select auth.uid() id')).id,other='22222222-2222-4222-8222-222222222222'
await db.exec(`
alter table bills100 add delivery280 text;
update bills100 set num='GW-123',doc='{"customer":"Muster","email":"test@example.org"}',paid=0,finished=null,legacy=null,state='sent',due=current_date-12;
alter table gewerkora_v2.case_tasks add created_by uuid,add title text,alter column id set default gen_random_uuid();
insert into post29(id,job,kind,address,subject,body,actor) values(auth.uid(),auth.uid(),'in','test@example.org','ANF-123 Termin','Bitte Termin bestätigen',auth.uid());
insert into trail29(msg,state,note,actor) values(auth.uid(),'Eingang','Prüfen',auth.uid());
`)
await db.exec(read('integration/control620.sql'))
const rpc=async(op,p={},name='gw_control620')=>{
 assert(['gw_control620','gw_studio600','gw_hub480'].includes(name))
 return (await once('select public.'+name+'($1,$2) r',[op,p])).r
}
if(process.argv.includes('--browser-fixture')){
 for await(const line of createInterface({input:process.stdin})){
  try{const {op,p,name}=JSON.parse(line);console.log(JSON.stringify(await rpc(op,p,name)))}catch(e){console.log(JSON.stringify({error:e.message}))}
 }
 process.exit()
}
const confirm='yes',finance=()=>rpc('finance'),mail=()=>rpc('mail')
const {today,rows}=await finance(),b=rows[0]
assert.equal(b.num,'GW-123')
await assert.rejects(rpc('finance',{job:other}),/scope/)
const track={confirm,job,bill:b.id,billRev:b.rev,rev:0,flag:'Wichtig',note:'Rückfrage',due:today}
await rpc('track',track)
await assert.rejects(rpc('track',track),/changed/)
const draft={job,confirm,request:job,address:'test@example.org',subject:'Prüfung',body:'Interne Antwort',parent:job,due:today}
await assert.rejects(rpc('draft',{...draft,address:'x@example.org'}),/contact/)
const {id}=await rpc('draft',draft)
await assert.rejects(rpc('draft',draft),/duplicate/)
const next=async(msg,state)=>{
 const z=(await mail()).rows.find(x=>x.id===msg)
 return rpc('state',{job,confirm,msg,rev:z.history[0].id,state,note:'Testlauf'})
}
await assert.rejects(next(id,'Testversand'),/Status/)
for(const s of ['Intern geprüft','Testversand','Testzustellung'])await next(id,s)
const billDraft=await rpc('draft',{...draft,request:other,parent:null,bill:b.id,billRev:b.rev})
const item={bill:b.id,rev:b.rev,num:b.num,date:today,ref:'TX001',amount:b.gross}
const batch=(...items)=>rpc('batch',{confirm,items})
await assert.rejects(batch(item,item),/duplicate/)
await assert.rejects(batch({...item,amount:1}),/changed/)
await assert.rejects(batch(item,{...item,bill:'999999',ref:'missing'}))
assert.equal((await finance()).rows[0].paid,0)
assert.equal((await batch(item)).applied,1)
assert.equal((await finance()).rows[0].paid,b.gross)
await assert.rejects(batch(item),/changed/)
await assert.rejects(next(billDraft.id,'Intern geprüft'),/changed/)
const packet=await rpc('packet',{job})
assert.equal(packet.Poststatus.length,6)
assert.equal(packet.Finanzverlauf.at(-1).op,'pay')
assert.equal(packet.Bearbeitungsverlauf.length,3)
await db.exec('update gewerkora_v2.owner_identity set user_id=gen_random_uuid()')
await assert.rejects(mail(),/session/)
console.log('PASS R620 · tracking, revisions, rollback, exact matches, duplicates, draft links, gate, test delivery, stale bill, owner')
