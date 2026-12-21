const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict')
const ctx={HTMLElement:class{},customElements:{define(){}},document:{createElement:()=>({}),head:{append(){}}},esc:x=>String(x).replaceAll('<','&lt;'),berlinDate:()=> '2026-12-21',homeTradeInfo:[['Malerarbeiten','Anstrich, Maler']],trades27:[['Farbton?']]}
vm.runInNewContext(fs.readFileSync('tenders.js','utf8').replace('document.head.append(style55)','globalThis.test={import55,csvHead55,available55,local55,needs55,lines55,rank55,parsePrice55,sum55,prices55,estimate55,matrix55,stats55,comparison55,bidderCard55}'),ctx)
const a=ctx.test,day='2026-12-21'
const raw=a.csvHead55+'\nTest;https://www.gw.invalid;Maler;Ort;Test;2;2027-01-01\nWeitere;https://gw.invalid;Maler;Ort;Test;2;2027-01-01'
assert.equal(a.import55(raw)[1].duplicate,true);assert.throws(()=>a.import55(raw.replace('2027-01-01','2027-02-31')))
const p={name:'Test',trade:'Maler',region:'Ort',account:true,verified:true,valid:day,slots:1}
assert.equal(a.rank55([p],'Maler','Ort',day)[0].reasons.length,0)
for(const v of [{slots:0},{valid:'2020-01-01'},{hold:true},{blocked:true},{account:false},{verified:false},{trade:'Dach'}])assert.ok(a.rank55([{...p,...v}],'Maler','Ort',day)[0].reasons.length)
assert.equal(a.needs55('Malerarbeiten 180 m²',0).amounts[0],'180 m²')
const lines=a.lines55([{name:'Anstrich',qty:'1,5',unit:'m²'}])
assert.throws(()=>a.lines55([...lines,...lines]));assert.throws(()=>a.lines55([{...lines[0],qty:0}]))
assert.equal(a.sum55(lines,[2501]),3752);assert.throws(()=>a.parsePrice55('10.333'))
const t={trade:'Maler',region:'Ort',lines,bids:[100,300,200].map((n,i)=>({name:'Firma '+i,partner:String(i),answered:day,state:'Angebot',prices:[n],total:n*1.5,valid:day}))}
const g=a.prices55([t,t],day)
assert.equal(g[0].n,3);assert.equal(g[0].median,200);assert.equal(a.estimate55(lines,'Maler','Ort',g)[0][1],3)
assert.equal(a.prices55([{...t,bids:t.bids.slice(0,2)}],day)[0].median,null)
assert.equal(a.matrix55(t,day)[1].join(),'1,Anstrich,1.5,m²,1,2,3')
assert.equal(a.stats55({lots:[t,t],partners:[p]})[5][1],3)
assert.equal(a.comparison55.length,15)
assert.ok(!a.bidderCard55({...t,title:'<script>',state:'Offen'}).includes('<script>'))
;(async()=>{
 assert.equal(await a.available55(),false)
 let closed=0
 ctx.LanguageModel={availability:async()=>'available',create:async()=>({prompt:async()=>'{"questions":[],"lines":[{"name":"Anstrich","unit":"m²","qty":100}]}',destroy:()=>closed++})}
 assert.equal((await a.local55('Test','Maler')).lines[0].qty,'');assert.equal(closed,1)
 console.log('R43–55 · import, isolation UI, local model mock, LV, eligibility, rounding, comparison, medians, KPIs OK')
})()
