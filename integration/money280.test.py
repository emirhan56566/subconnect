# Local simulated sign-in, intercepted APIs and fake company. No remote writes.
from pathlib import Path
exec(Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0])
p.on('dialog',lambda d:d.accept())
p.set_default_timeout(4500)
ev("""()=>{
 ownerSessionCheck=async()=>{}
 const d={test_only:true,today:'2026-12-24',rate:19,policy:{opening:10000},logs:[],receipts:[],plans:[{job:'J',gross:11900,actual_net_cents:10000,recommended_net_cents:9500}],
 bills:[{id:1,job:'J',num:'GW-TEST-1',rev:6,state:'sent',delivery280:'delivered',gross:11900,credit:0,paid:1900,due:'2026-12-01',level:0,
 doc:{date:'2026-11-25',order:'A-1',customer:'Test',issuer:'Muster & Co',trade:'Gewerk',destination:'Teststraße 1',address:'Musterstraße 2',taxId:'TEST',lines:[{title:'Provision & Pauschale',price:'100',qty:'1',unit:'Stück',tax:'19'}]}}],
 events:[{id:2,op:'pay',bill:1,amount:'1900',day:'2026-12-01',at:'2026-12-01'},{id:1,op:'approve',bill:1,day:'2026-11-25',at:'2026-11-25'}]}
 window.fake280=d
 window.fetch=async(url,o)=>{
 const {op,p}=JSON.parse(o.body)
 if(op==='read')return new Response(JSON.stringify(d))
 if(op==='expense')d.logs.unshift({action:op,payload:p,ref:'expense:a|1',id:1,created:d.today,day:d.today})
 if(op==='accept')d.logs.unshift({action:op,payload:p,ref:p.ref,id:2,created:d.today,day:d.today})
 return new Response(JSON.stringify({test_only:true,saved:op}))
 }
}""")
assert ev("()=>f100Actions({bill:{state:'approved',delivery280:'queued'}}).includes('dispatch280')")
assert ev("()=>!f100Actions({bill:{state:'sent',delivery280:'sent'}}).includes('pay')")
assert ev("()=>model280(fake280).forecast[0].total")==21900
assert ev("()=>instalments280(fake280.bills[0],{mode:'rates',start:'2027-01-31',count:3,balance:11900})[1].day")=='2027-02-28'
assert ev("()=>model280(fake280).journal.at(-1).vat")==1900
assert ev("()=>invoice220(xml280(fake280.bills[0])).seller")=='Muster & Co'
assert ev("()=>document.querySelectorAll('#gw-sidebar button').length>0")
p.locator('[data-gw-group="Finanzwesen"] summary').hover()
p.locator('[data-gw-group="Finanzwesen"] button').filter(has_text='Finanzübersicht').click()
def do(name):p.locator('#money280 [data-do="'+name+'"]').first.click()
def goto(key):p.locator('#money280 nav [data-index='+key+']').click()
p.locator('#money280 main article').first.wait_for()
for page in ('overview','bills','plans','due','costs','journal','audit','policy'):
 goto(page)
 for w in [320,390,768,1024,1440]:
  p.set_viewport_size(dict(width=w,height=820))
  assert ev("""()=>{const x=document.querySelector('#money280'),r=Array.from(x.querySelectorAll('button')).filter(b=>b.offsetWidth).map(b=>b.getBoundingClientRect());return x.scrollWidth<=x.clientWidth+1&&r.every((a,i)=>r.slice(i+1).every(b=>a.right<=b.left+1||b.right<=a.left+1||a.bottom<=b.top+1||b.bottom<=a.top+1))}"""),(page,w)
goto('bills')
with p.expect_download() as dl:do('xml')
assert 'GW-TEST-1' in dl.value.path().read_text()
goto('costs')
for k,v in dict(seller='A',number='1',gross='11,90',vat='1,90',category='Material',account='1000',center='Test').items():
 p.locator('#money280 [name='+k+']').fill(v)
p.locator('#money280 [data-op=expense] button').click()
do('accept')
p.locator('#money280 [data-do=payable]').wait_for()
assert ev("()=>model280(fake280).forecast[0].total")==20710
goto('journal')
with p.expect_download() as dl:do('xlsx')
assert dl.value.path().read_bytes().startswith(b'PK')
goto('overview')
ev("()=>ownerClearSession()")
assert p.locator('#money280').count()==0
ev("()=>start280()")
assert p.locator('#money280').count()==0
assert not errors,errors
print('PASS R280 · 8 pages x 5 widths, XML, instalments, costs, journal, forecast, XLSX, logout')
b.close();pw.stop()
