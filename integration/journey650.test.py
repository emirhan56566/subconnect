"""100 browser intakes to local ERP and finance tests. All network requests intercepted."""
from pathlib import Path
import json,subprocess,sys
exec(Path('integration/entry140.test.py').read_text().split('assert not p.locator("#gw-sidebar")')[0])
ev("""()=>{
 window.sent650=[]
 window.fetch=async (url,opt)=>{
  const {action,data}=JSON.parse(opt.body||'{}')
  const ok=r=>new Response(JSON.stringify(r))
  if(action==='pilot_intake_status')return ok({enabled:true,revision:'1',privacy_notice:'x'.repeat(101)})
  if(action==='guest_intake'&&data.op==='submit_guest'){
   const i=sent650.push(data.payload)
   return ok({id:'65000000-0000-4000-8000-'+String(i).padStart(12,'0'),test_only:true,guest:true,inquiry_number:'AN-2026-'+String(i).padStart(6,'0')})
  }
  return new Response('{}',{status:404})
 }
}""")
items=[]
for i in range(1,101):
 if i%10==1:p.set_viewport_size(dict(width=[320,375,430,768,1366][(i//10)%5],height=810))
 result=p.evaluate("""async i=>{
  const sos=i%5===0,trade=oldTrades()[(i-1)%18]
  const wait=async()=>{
    for(let n=0;busy&&n<500;n++)await new Promise(r=>setTimeout(r,10))
    if(busy||document.documentElement.scrollWidth>innerWidth+2)throw Error('Layout or busy '+i)
  }
  const submit=async fields=>{
    const f=document.querySelector('#intake530 form')
    if(!f)throw Error('Missing form '+i)
    for(const [k,v] of Object.entries(fields)){
     const x=f.elements.namedItem(k)
     if(!x)throw Error(k)
     if(x.type==='checkbox')x.checked=v
     else x.value=v
     x.dispatchEvent(new Event('input',{bubbles:true}))
     x.dispatchEvent(new Event('change',{bubbles:true}))
    }
    f.querySelector('[type=submit]').click()
    await wait()
    if(f.isConnected)throw Error(i+' '+f.innerText.slice(-390))
  }
  await run(async()=>{startProject(trade,'56566',sos?'sos':'request');return ''})
  await wait()
  if(sos)await submit({urgency:'Heute',impact530:'Kompletter Ausfall',deadline:'2099-01-01T10:00',description:'Testauftrag '+i})
  else{
   await submit({customer_type:'Privatperson'})
   await submit({title:'Testauftrag '+i,start:'Flexibel',description:'Testleistung '+trade+' '+i,scope530:String(i+5)+' Stunden'})
   await submit({})
  }
  await submit({name:'TEST-Kunde '+i,email:'test'+i+'@example.invalid',privacy:true,phone:'0000000000'})
  const saved=sent650[i-1]
  if(!saved||saved.trade!==trade||!document.querySelector('#issued-guest-code')||saved.code!==requestReceipt.trackingCode)throw Error('Receipt '+i)
  return {trade,email:saved.email,kind:saved.kind,name:saved.name,id:requestReceipt.id,number:requestReceipt.inquiry_number,zip:saved.zip}
 }""",i)
 items.append(result)
assert not errors,errors
assert len({r['trade'] for r in items})==18 and len({r['id'] for r in items})==100 and sum(r['kind']=='sos' for r in items)==20
print('PASS 100 browser intakes, 80 regular, 20 SOS, 18 trades, 5 widths, isolated receipts',flush=True)
b.close();pw.stop()
subprocess.run([sys.executable,'integration/cases650.py','--from-browser'],input=json.dumps(items),text=True,check=True)
