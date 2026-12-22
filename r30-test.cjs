const vm=require('node:vm'),fs=require('node:fs'),assert=require('node:assert/strict')
let data={},ctx={sessionStorage:{getItem:k=>data[k]||null,setItem:(k,v)=>data[k]=v,removeItem:k=>delete data[k]}}
vm.runInNewContext(fs.readFileSync('plan.js','utf8'),ctx)
let d={hub:{cases:[{id:'a'},{id:'b'},{id:'c',stage:'done'}],bills:[{job:'b',issued:'2024-02-01',gross:100,paid:50},{job:'x',issued:'2024-02-25',gross:1000}]},metrics:{fees:['a','a','b','c'].map(job=>({job,cents:1000}))},contacts:[{job:'b',name:'Test',note:'secret'},{job:'a',email:'secret'}],records:[{job:'b',kind:'consent',data:{note:'secret',channel:'Post'}}]}
let r=ctx.gwOutlook(d,'2024-02-10',50)
assert.equal(r.month,290);assert.equal(r.expected,500);assert.equal(r.count,1)
assert.ok(!JSON.stringify(ctx.gwCustomerExtract(d,'b')).includes('secret'))
assert.equal(ctx.gwFunnel('start'),null)
for(let k of ['on','start','start','ready','ready','sent','sent'])ctx.gwFunnel(k)
for(let k of ['starts','ready','sent'])assert.equal(ctx.gwFunnel()[k],1)
ctx.gwFunnel('off');assert.deepEqual(data,{})
console.log('R30 Prognose, Auszug, lokale Zähler OK')
