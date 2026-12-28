const fs=require('node:fs'),vm=require('node:vm'),assert=require('node:assert/strict')
const ctx={}
vm.runInNewContext(['plan.js','reports.js'].map(x=>fs.readFileSync(x,'utf8')).join('\n;'),ctx)
function simulate(size){
 const d={hub:{cases:[],bills:[]},ads:[],marketing:{ads:[],leads:[],costs:[]},metrics:{fees:[]},records:[],tasks:[],offers:[]}
 for(let i=0;i<50;i++)d.marketing.ads.push({id:i,name:'Test '+i})
 for(let i=0;i<size;i++){
 const job='job-'+i,ad=i%50
 d.hub.cases.push({id:job,ord:i%2?'order':null,stage:'open'})
 if(i%2)d.ads.push({job,ad});else d.marketing.leads.push({job,ad})
 d.hub.bills.push({job,gross:1000,paid:500,due:'2026-12-15',issued:'2026-12-01'})
 d.marketing.costs.push({ad,amount:1,date:'2026-12-12'})
 d.offers.push({job,amount:2000,valid_until:'2027-01-02'})
 d.metrics.fees.push({job,cents:1000})
 }
 const start=performance.now(),ads=ctx.gwCampaigns(d)
 assert.equal(ads.reduce((s,x)=>s+x.count,0),size)
 assert.equal(ads.reduce((s,x)=>s+x.wins,0),size/2)
 assert.equal(ads.reduce((s,x)=>s+x.net,0),size*400)
 assert.equal(ctx.gwQuality40(d,'2026-12-21').length,size)
 assert.equal(ctx.gwFinance40(d,'2026-12-21').gap,size*500)
 assert.equal(ctx.gwOutlook(d,'2026-12-21',50).expected,0)
 console.log(size+' synthetic cases · 4 local calculations in '+Math.round(performance.now()-start)+' ms')
}
simulate(10000)
simulate(100000)
