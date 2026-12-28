const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict')
const classes={},ctx={HTMLElement:class{},customElements:{define:(k,c)=>classes[k]=c},document:{createElement:()=>({}),head:{append(){}}},esc:x=>String(x).replaceAll('<','&lt;'),berlinDate:()=> '2026-12-21',opButton:()=>'',console}
const source=['reports.js','plan.js','cockpit.js'].map(x=>fs.readFileSync(x,'utf8')).join('\n;')
vm.runInNewContext(source.replace('class Supplement extends','globalThis.test40={list40,flows40,editor40,geo40,advisors40,compare40};class Supplement extends'),ctx)
const c=new classes['gw-cockpit'](),j={id:'j',title:'<test>',created_at:'2026-12-19T23:10:00Z'}
c.goals=new Map();c.records=[];c.q='';c.jobs=[j];c.unit='Tag'
let d=c.d={marketing:{},hub:{cases:[j],bills:[{num:'A',job:'j',gross:500,paid:50,due:'2026-12-20',issued:'2026-12-01'}]},records:c.records,cash:[],system:{bytes:300,backups:[]},contacts:[],tasks:[],post:[],docs:[],sources:[],partners:[],offers:[],members:[]}
const {list40,flows40,editor40,geo40,advisors40,compare40}=ctx.test40
assert.ok(!c.market().includes('undefined'));assert.ok(c.overview().includes('13 Bereiche'))
assert.ok(!geo40([{title:'<test>',lat:50,lon:7}]).includes('<test>'))
assert.equal(ctx.gwQuality40(d,'2026-12-21')[0].reason,'Zahlungsverzug')
assert.equal(ctx.gwFile40('vertrag.exe.pdf'),'Dateiendung prüfen')
assert.equal(ctx.gwFile40('Musterrechnung.pdf'),'Rechnung')
assert.equal(ctx.gwPrices40([{amount:20,name:'p',basis:'n'},{amount:30,name:'p',basis:'g'}]).length,0)
d.marketing={leads:[],ads:[{id:'a',name:'<test>',status:'Online'},{id:'b',name:'B'}],channels:[],config:[{budget:500,reserve:50}],costs:[{date:'2026-12-20',amount:100,ad:'a'}]}
const ids=Array.from({length:10},(_,i)=>'id'+i)
d.ads=ids.map(job=>({job,ad:'a'}))
d.hub.cases.push(...ids.map(id=>({...j,id,ord:'o'})))
d.hub.bills.push({num:'B',job:'id1',gross:20000,paid:20000,due:'2026-12-14',issued:'2026-12-01'})
let b=ctx.gwBudget40(d,'2026-12-21')
assert.equal(b.proposal,7000);assert.equal(b.best.id,'a')
assert.ok(!compare40(c,{adA:'a',adB:'b'}).includes('<test>'))
for(const [kind,[page]] of Object.entries(flows40)){
 c.page=page;c.records.push({item:kind,kind,job:'j',data:{title:'<test>',state:'Offen',due:'2026-12-20',note:'<test>',cents:250}})
 assert.ok(editor40(c,kind).includes('create40'),kind)
 assert.ok(!list40(c).includes('<test>'),kind)
}
assert.equal(ctx.gwFinance40(d,'2026-12-21').gap,200)
assert.ok(advisors40(c).includes('Finanzen'))
console.log('R31–40 · 12 Arbeitsabläufe, Finanzvorschau, Werbereserve, Qualität, leere Marketingdaten, Dateitypen und sichere Ausgabe OK')
