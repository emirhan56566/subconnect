// Parameterized unit and integration cases. No statistics on readiness are inferred from these numbers.
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
const L=Function(readFileSync('integration/logic480.js','utf8')+'\nreturn logic480')()
const day='2026-12-26',range=L.period(day,'month'),counts={},tests=new Set()
function run(area,title,fn){
 const key=area+' '+title
 assert(!tests.has(key))
 try{fn()}catch(e){console.error(key);throw e}
 counts[area]=(counts[area]||0)+1;tests.add(key)
}
const state={config:[{budget:500}],channels:[{id:'g',name:'Google Ads'},{id:'m',name:'Instagram'}],
 ads:[{id:'a',channel:'g',external:'001',name:'Google',plan:'p',variant:'A'},{id:'b',channel:'m',external:'002',name:'Meta'}],costs:[],leads:[]}
for(const [provider,key] of [['Google','001'],['Meta','002']]){
 for(const [delim,cost,date] of [[';','12,99','26.12.2026'],[',','12.99',day],['\t','12,99',day],[';','12.99 €',day]]){
  run('Marketing',provider+delim+date+cost,()=>{
   const head=['Day','Ad ID',provider==='Meta'?'Amount spent (EUR)':'Cost','Currency','Ad name']
   const raw=[head,[date,key,cost,'EUR','"Demo, ""Quote""; Feld"']].map(r=>r.join(delim)).join('\r\n')
   const c=L.costs(raw,state,provider)
   assert.equal(c.added[0].amount,12.99)
   assert.equal(c.added[0].date,day)
   assert.equal(L.costs(raw,{...state,costs:c.added},provider).skipped,1)
  })
 }
 for(const [d,code,value,curr] of [['2026-02-29',key,'12','EUR'],[day,'999','1','EUR'],[day,key,'9','USD'],[day,key,'-1','EUR'],[day,key,'1.999','EUR'],[day,key,'9e9','EUR'],[day,key,'','EUR'],[day,key==='001'?'002':'001','1','EUR']]){
  run('Marketing',provider+[d,code,value,curr].join('/'),()=>assert.throws(()=>L.costs('Tag;Anzeigen-ID;Kosten;Währung\n'+[d,code,value,curr].join(';'),state,provider)))
 }
}
for(const [d,mode,from,to] of [
 ['2026-01-01','prevmonth','2025-12-01','2025-12-31'],['2024-03-03','prevmonth','2024-02-01','2024-02-29'],
 ['2026-12-26','week','2026-12-21',day],['2026-12-27','week','2026-12-21','2026-12-27'],
 ['2026-12-28','week','2026-12-28','2026-12-28'],[day,'prevweek','2026-12-14','2026-12-20'],
 ['2026-01-01','prevweek','2025-12-22','2025-12-28'],[day,'month','2026-12-01',day]
])run('Marketing',d+mode,()=>assert.deepEqual(L.period(d,mode),{from,to}))
for(const [amount,warning] of [[0,false],[.01,false],[300,false],[399.99,false],[400,true],[499.99,true],[500,true],[500.01,true]])
 run('Marketing','Budget '+amount,()=>{
  const r=L.report({...state,costs:[{ad:'a',date:day,amount}]},[],[],range,day)
  assert.equal(!!r.alerts.length,warning);assert.equal(r.spent,Math.round(amount*100))
 })
const line={name:'Anstrich',qty:'3.125',unit:'m²',price:'12.20'}
for(const [input,expected] of [['m²','m²'],['m2','m²'],['m³','m³'],['m3','m³'],['m','m'],['Stk','Stk'],['Stück','Stk'],['h','h'],['Std','h'],['psch','psch']]){
 for(const [start,end] of [['Anstrich ',''],['',' Anstrich']]){
  run('Vergabe',input+start+'|'+end,()=>{
   const [r]=L.extract(start+'3,125 '+input+end+' 12,20 €')
   assert.deepEqual(r,{...line,unit:expected})
   assert.equal(L.validate([r]).length,0)
  })
 }
}
for(const [k,values] of Object.entries({qty:['0','-1','3.0001','NaN','',null,'1000000'],name:['ab','','x'.repeat(151)],unit:['km','t',''],price:['-2','0.0000001','1e3','1.2.3']})){
 for(const v of values)run('Vergabe','Fehler '+k+':'+String(v),()=>assert.ok(L.validate([{...line,[k]:v}]).length))
}
const good={verified:true,account:true,valid:day,slots:1,trade:'Bau, Dach',region:'Köln'}
for(const [k,v] of Object.entries({verified:false,account:false,valid:'2026-12-25',slots:0,trade:'Ausbau',blocked:true,hold:true})){
 run('Vergabe','Sperre '+k,()=>assert.equal(L.score({...good,[k]:v},'Bau','Köln',day).eligible,false))
}
for(const [price,flag] of [[7499,true],[7500,false],[7501,false],[9999,false],[10000,false],[12499,false],[12500,false],[12501,true]]){
 run('Vergabe','Preisspiegel '+price,()=>{
  const bid=p=>({state:'Angebot',prices:[p],total:40000,valid:day})
  const lot={id:'a',trade:'Bau',region:'Köln',lines:[line],bids:[bid(price)]}
  const [r]=L.compare(lot,[{...lot,id:'b',bids:[bid(8000),bid(10000),bid(12000)]},{...lot,id:'c',region:'Bonn',bids:[bid(1)]}],day)
  assert.equal(r.ref,10000);assert.equal(r.prices[0].flag,flag)
 })
}
for(const [label,fn] of Object.entries({
 empty:()=>assert.ok(L.validate([]).length),duplicate:()=>assert.ok(L.validate([line,{...line,name:' ANSTRICH '}]).length),
 changed:()=>assert.ok(L.diff([line],[{...line,qty:4}]).length),missing:()=>assert.ok(L.diff([line],[]).length),
 new:()=>assert.ok(L.diff([],[line]).length),x83:()=>assert.ok(!L.write([line],'Titel').includes('<UP>')),
 x84:()=>assert.ok(L.write([line],'Titel','84').includes('<UP>12.20</UP>')),
 xml:()=>assert.ok(L.write([line],'<A&B>').includes('&lt;A&amp;B&gt;'))
}))run('Vergabe',label,fn)
const categories={Reklamation:['Storno','Reklamation','Beschwerde'],Rechnung:['Rechnung','Gutschrift'],Angebot:['Angebot','Leistungsverzeichnis','Preisspiegel'],Termin:['Termin','Besichtigung'],Rückfrage:['Frage','Rückfrage','Preis?'],Sonstiges:['Hallo','Danke']}
for(const [category,terms] of Object.entries(categories))for(const s of terms){
 for(const type of ['subject','body'])run('Post',type+' '+s,()=>assert.equal(L.classify(type==='subject'?s.toUpperCase():'',type==='body'?s:''),category))
}
for(const [stateOfMail,kind,open] of [['Eingang','in',true],['Geprüft','in',true],['Erledigt','in',false],['Testversand','out',false],['Testfehler','out',false],['Entwurf','out',false]]){
 for(const [filter,want] of [['offen',open],['ausgang',kind==='out'],['fehler',stateOfMail==='Testfehler']])
  run('Post',stateOfMail+' '+filter,()=>assert.equal(L.segment({state:stateOfMail,kind},filter,day),want))
}
for(const [category,words] of Object.entries(categories))for(const mode of ['reply','forward']){
 run('Post',category+' '+mode,()=>{
  const m={address:'unit@example.org',subject:words[0],body:'Inhalt der Nachricht'}
  const x=L.draft(m,mode,'Team Test')
  assert.equal(x.address,mode==='reply'?m.address:'')
  assert.equal(x.body.includes(m.body),mode==='forward');assert.ok(x.body.includes('Team Test'))
 })
}
const paid={state:'sent',gross:10000,paid:10000,credit:0,job:'job'}
for(const [name,variation,expected] of [['Zahlung',{},10000],['Storno',{state:'cancelled'},0],['Streit',{dispute:true},0],['Teilgutschrift',{credit:3000},7000],['Teilzahlung',{paid:100},100],['Rücküberweisung',{paid:0},0],['Überzahlung',{paid:30000},10000],['Entwurf',{state:'draft'},0],['Zustellung offen',{delivery280:'sent'},0],['Gutschrift',{credit:10000},0]]){
 for(const type of ['link','manual','conflict','unassigned']){
  run('Verlauf',name+' '+type,()=>{
   const c={id:'job',ord:'A-1',created:'2026-11-30T23:10:00Z',ad:type==='link'||type==='conflict'?'a':null}
   const manual={job:'job',ad:type==='manual'?'a':'b',date:day}
   const st={...state,costs:[{ad:'a',date:day,amount:20}],leads:['conflict','manual'].includes(type)?[manual,manual]:[]}
   const r=L.report(st,[c],[{...paid,...variation}],range,day)
   assert.equal(r.rows[0].income,type==='unassigned'?0:expected)
   assert.equal(r.rows[1].income,0)
   assert.equal(r.leads.length,1)
   assert.equal(r.missing.length,Number(type==='unassigned'))
   assert.equal(r.rows[0].balance,(type==='unassigned'?0:expected)-2000)
  })
 }
}
assert.deepEqual(counts,{Marketing:40,Vergabe:60,Post:60,Verlauf:40})
console.log('PASS',counts,tests.size,'parameterized cases')
