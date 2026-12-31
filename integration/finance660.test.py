"""Cross-module confirmation of actual invoice ID, customer and missing tax details."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('master190',"field=lambda k:p.locator")
try:
 p.locator('#finance100').get_by_text('Nächstes fehlendes Feld anzeigen',exact=True).click()
 assert 'Steuern' in p.locator('#master190 details[open] summary').first.inner_text(timeout=5000)
 p.locator('#master190 header button').click()
 p.locator('#master190').wait_for(state='detached')
 p.locator('#finance100 [data-party]').click()
 assert 'Kunden' in p.locator('#master190 h2').inner_text(timeout=5000)
 assert not errors,errors
 print('PASS 128 540 · missing tax settings, customer from draft')
finally:
 b.close();pw.stop()

for suite,stop in [('money280',"for page in ('overview'"),('control620','fld(\'memo\').fill')]:
 fixture(suite,stop)
 try:
  ev("""()=>{
   const fn=window.fetch
   window.bills660=[]
   window.fetch=(url,o)=>{
    if(!url.endsWith('gw_finance100'))return fn(url,o)
    const v=JSON.parse(o.body);bills660.push(v)
    return Promise.resolve(new Response(JSON.stringify({test_only:true,job:v.j,today:'2026-12-24',plan:29750,payer:'buyer',
     bill:{id:v.b,rev:1,num:'TEST-660',gross:29750,paid:0,credit:0,state:'sent',doc:{issuer:'Muster 660',lines:[]}},history:[]})))
   }
  }""")
  if suite=='money280':
   goto('bills')
   do('bill')
  else:
   loc('[data-do600=c-invoice]').first.click()
  p.locator('#finance100').wait_for(timeout=5000)
  assert 'TEST-660' in p.locator('#finance100').inner_text()
  assert ev("j=>bills660.length===1&&bills660[0].j===j&&bills660[0].b===1&&bills660[0].op==='read'",'J' if suite=='money280' else '11111111-1111-4111-8111-111111111111')
  assert not errors,errors
  print('PASS invoice handoff',suite)
 finally:
  if suite=='control620':db.terminate();db.wait()
  b.close();pw.stop()
