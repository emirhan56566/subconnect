const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict')
const code=['reports.js','plan.js','cockpit.js'].map(x=>fs.readFileSync(x,'utf8')).join('\n;')
const classes={},ctx={HTMLElement:class{},customElements:{define:(k,c)=>classes[k]=c},document:{createElement:()=>({}),head:{append(){}}},esc:x=>String(x).replaceAll('<','&lt;'),berlinDate:()=> '2026-12-20',opButton:()=>'',console}
vm.runInNewContext(code+'\n;globalThis.plan=planGW',ctx)
let p=ctx.plan.flatMap(g=>g.items)
assert.equal(p.length,new Set(p.map(x=>x.key)).size)
assert.equal(ctx.plan.find(g=>g.version==='41').items.reduce((s,x)=>s+parseInt(x.name),0),100)
assert.equal(ctx.gwPeriod('2026-01-03','Woche',true).join(),'2025-12-22,2025-12-29')
assert.equal(ctx.gwPeriod('2024-03-31','Monat',true).join(),'2024-02-01,2024-03-01')
assert.equal(ctx.gwPeriod('2026-12-31','Jahr',false).join(),'2026-01-01,2027-01-01')
assert.ok(ctx.gwCSV([[' =TEST']]).includes("' =TEST"))
let rating={slots:2,trades:'Maler, Elektro',verified:'Ja',expires:'2027-01-01',region:'Koblenz',price:5,reliability:5,satisfaction:5}
assert.equal(ctx.gwMatch({rating,uses:10},'Koblenz','Maler','2026-01-01').score,100)
assert.equal(ctx.gwMatch({rating,uses:10},'Koblenz','Maler','2028-01-01').ok,false)
let bills=[{num:'A',job:'j',gross:500,paid:50,due:'2026-11-01',issued:'2026-12-01'}],bank={data:{cents:450,reference:'A'}}
assert.equal(ctx.gwReconcile([bank],bills)[0],bills[0]);assert.equal(ctx.gwReconcile([bank,bank],bills)[0],null)
const c=new classes['gw-cockpit'](),j={id:'j',title:'<test>',created_at:'2026-12-19T23:10:00Z'}
c.goals=new Map();c.records=[];c.q='';c.jobs=[j];c.unit='Tag'
c.d={hub:{cases:[j],bills},records:[],cash:[],system:{bytes:300,backups:[]},contacts:[],tasks:[],post:[],docs:[],sources:[],partners:[],offers:[],members:[]}
assert.equal(ctx.gwMetrics(c.d,'2026-12-20','Tag').requests,1)
for(let page of ['road','overview','crm','cases','team','partners','market','docs','money','risk'])assert.ok(!c[page]().includes('<test>'),page)
console.log(p.length,'Abnahmepunkte, 10 Ansichten, Vergleichszeiträume, Zuordnung und Matching OK')
const data={...c.d,marketing:{ads:[{id:1},{id:2}],leads:[{job:'j',ad:2},{job:'j',ad:1}],costs:[{amount:2.55,ad:1}]},ads:[]}
assert.equal(ctx.gwCampaigns(data).reduce((s,a)=>s+a.count,0),0)
data.ads.push({job:'j',ad:1})
assert.equal(ctx.gwCampaigns(data).find(x=>x.id===1).net,-205)
assert.equal(ctx.gwRisks({released:true,active:true},{required:'Ausweis',verified:false,mail:'true'}).length,2)
assert.ok(ctx.gwAdvice(c.d,'Zahlungen','2026-12-20').length===1)
let csv='Datum;Referenz;Betrag\n2026-12-20;A;4,5'
assert.equal(ctx.gwCashFile(csv,bills)[0].result,'Eindeutiger Vorschlag')
assert.equal(ctx.gwCashFile(csv+'\n2026-12-20;A;0.12',bills)[0].result,'Referenz mehrfach erfasst')
assert.equal(ctx.gwCashFile(csv.replace('4,5','0,04'),bills)[0].result,'Mögliche Teilzahlung')
assert.equal(ctx.gwCashFile(csv.replace('4,5','9'),bills)[0].result,'Überzahlung prüfen')
assert.throws(()=>ctx.gwCashFile(csv.replace('12-20','02-30'),bills))
assert.throws(()=>ctx.gwCashFile(csv.replace(';A;',';=A;'),bills))
let alerts=ctx.gwDeadlines({...c.d,records:[{data:{due:'2026-12-19',state:'Erledigt'}},{data:{due:'2026-12-18',state:'Prüfen'}}]},'2026-12-20')
assert.equal(alerts.length,1);assert.equal(alerts[0].days,-2)
