const assert=require('node:assert/strict'),vm=require('node:vm'),fs=require('node:fs')
const html=fs.readFileSync('Gewerkora-R80-Demo.html','utf8')
const items={},links=[]
const document={getElementById(id){assert(html.includes('id="'+id+'"'));return items[id]??={append(){},replaceChildren(){}}},querySelectorAll(){return ['pdf','xml','eml'].map(ext=>({dataset:{ext}}))},createElement(){return {click(){links.push(this)}}}}
const context={document}
vm.runInNewContext(html.split('<script>')[1].split('</script>')[0],context)
for(let i=0;i<3;i++)items.step.onclick()
assert(!items.payment.hidden && !items.files.hidden)
const pay=x=>{items.amount.value=x;items.payment.onsubmit({preventDefault(){}})}
pay('200,00');assert.equal(items.meter.value,20000)
pay('515');assert.equal(items.meter.value,20000);assert(items.error.textContent)
items.rest.onclick();assert.equal(items.amount.value,'514,00')
pay(items.amount.value);assert.equal(items.status.textContent,'Bezahlt')
items.reset.onclick();assert.equal(items.meter.value,0)
console.log('OK · Offline-Demo mit DOM-Testdouble · Ablauf, Teilzahlung, Überzahlung, Ausgleich, Reset')
