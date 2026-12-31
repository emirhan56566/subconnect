"""Pointer tests for switching between visible sections and removing a real test logo."""
from pathlib import Path
import base64
exec(Path('integration/fixture655.py').read_text())
fixture('master190',"p.locator('#master190 input[name=issuer]')")
try:
 root=p.locator('#master190')
 root.locator('summary').filter(has_text='Dokumente und Leistungen').click()
 png=base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=')
 root.locator('input[type=file]').set_input_files({'name':'test.png','mimeType':'image/png','buffer':png})
 root.locator('[data-logo190]').filter(has_text='Logo hinterlegt').wait_for(timeout=4000)
 root.locator('[data-clear]').click()
 assert 'Kein Logo' in root.locator('[data-logo190]').inner_text()
 root.locator('input[name=issuer]').fill('Testfirma 660')
 root.locator('button[type=submit]').click()
 root.locator('output').filter(has_text='Gespeichert').wait_for(timeout=4000)
 assert ev("()=>model.company.issuer==='Testfirma 660'&&!model.company.logo")
 assert not errors,errors
 print('PASS 258 620 · upload, clear, submit, read back')
finally:
 b.close();pw.stop()

fixture('orders540',"p.locator('#board140 [data-order540]').click()")
try:
 ev("""()=>{
 const fn=window.fetch
 window.fetch=(url,o)=>url.endsWith('gw_erp_case_numbers')?Promise.resolve(new Response(JSON.stringify({[JSON.parse(o.body).p_ids[0]]:{order_number:'AU-660'}}))):fn(url,o)
 const show=render
 window.calls660=[]
 render=async(...a)=>{calls660.push([opsCase,opsTab,erpCaseTab]);return show(...a)}
 }""")
 case='11111111-1111-4111-8111-111111111111'
 for op,value,expected in [('ops_case',case,'overview'),('case_quick_tab','finance','finance')]:
  ev("""([op,id,job])=>{
    calls660.length=0;opsCase=op==='ops_case'?'':job;opsTab='orders';erpNextCaseTab='all'
    const b=document.createElement('button');b.dataset.action=op;b.dataset.id=id
    document.querySelector('#app').append(b);b.click()
  }""",[op,value,case])
  p.wait_for_function('()=>!busy&&calls660.length')
  assert ev('()=>calls660[0]')==[case,'orders',expected]
 ev("""id=>{opsCase=id
 document.querySelector('#app').innerHTML=['budget','documents'].map(k=>'<button data-erp-case-tab="'+k+'">'+k+'</button><section data-erp-case-section="'+k+'">'+k+'</section>').join('')}""",case)
 for key in ['budget','documents']:
  p.locator('[data-erp-case-tab='+key+']').click()
  assert ev("""k=>erpCaseTab===k&&document.querySelector('[data-erp-case-tab="'+k+'"]').ariaPressed==='true'&&
    [...document.querySelectorAll('[data-erp-case-section]')].every(x=>x.hidden===(x.dataset.erpCaseSection!==k))""",key)
 assert not errors,errors
 print('PASS 224 243 458 459 · annotated control dispatch, record, finance, budget and documents')
finally:
 b.close();pw.stop()
