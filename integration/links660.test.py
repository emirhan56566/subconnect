"""Entry-point and export assertions with intercepted client APIs and local PostgreSQL."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('hub480',"p.locator('#board140 [data-start480=home]').click()")
try:
 for key,expected in [('market','Anzeigen und Ertrag'),('lots','Lose und Rücklauf')]:
  ev("k=>document.querySelector('[data-start480='+k+']').click()",key)
  wait()
  assert expected in q('main').inner_text(),(key,q('output').inner_text())
  if key=='market':
   q('[data-do480=exit]').click()
   p.locator('#hub480').wait_for(state='detached')
 form=q('[data-form480=decision]')
 form.locator('[name=amount]').fill('121,90')
 form.locator('[name=note]').fill('Testnachtrag 660')
 form.locator('[name=confirmed]').check()
 submit('decision')
 assert ev("()=>log480.some(([k,d])=>k==='gw_hub480'&&d.op==='addendum'&&d.p.amount===12190&&d.p.lot==='lot'&&d.p.partner==='p')"),q('output').inner_text()
 click('lv')
 q('[name=source]').fill('Fassade 80 m² 35,00 €')
 click('extract')
 click('validate')
 for phase in ('x83','x84'):
  with p.expect_download(timeout=6000) as item:click(phase)
  xml=Path(item.value.path()).read_text()
  assert item.value.suggested_filename.endswith('.'+phase)
  row=ev("data=>readLV480(data)[0]",xml)
  assert row['name']=='Fassade' and float(row['qty'])==80,row
 click('add')
 assert q('[name=name1]').count()==1
 q('[data-do480=remove]').last.click()
 wait()
 assert not q('[name=name1]').count()
 click('rank')
 q('[name=partners]').check()
 q('[name=confirmed]').check()
 submit('draft')
 assert ev("""()=>log480.filter(([k,d])=>k==='gw_tender55'&&d.p_op==='publish'&&d.p_data.job==='j'&&d.p_data.lines[0].name==='Fassade').length===1"""),q('output').inner_text()
 assert not errors,errors
 print('PASS 555 557 638 308 309 280 301 305 628 · two destinations, addendum, line edits, XML and publish request')
finally:
 b.close();pw.stop()

for suite,first,tabs in [('studio600','docs',['lv','lots']),('control620','finance',['mail']),('growth640','sales',['rules'])]:
 fixture(suite,"p.locator('[data-start600="+first+"]').first.click()")
 try:
  for key in tabs:
   # Reuse the production link factory if its host (e.g. Hub) is outside the SQL fixture.
   ev("""k=>{
    if(!document.querySelector('[data-start600='+k+']'))document.body.insertAdjacentHTML('beforeend',link600(k))
    document.querySelector('[data-start600='+k+']').click()
   }""",key)
   ready()
   assert loc('[data-do600=tab].strong600').get_attribute('data-v',timeout=4500)==key,key
   assert not errors,errors
   loc('[data-do600=close]').click()
   p.locator('#studio600').wait_for(state='detached')
   print('PASS direct route',key)
 finally:
  db.terminate();db.wait()
  b.close();pw.stop()
