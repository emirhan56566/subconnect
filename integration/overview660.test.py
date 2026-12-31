"""Partial overview responses must offer a working retry without leaking exceptions."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('orders540',"p.locator('#board140 [data-order540]').click()")
try:
 ev("""()=>{
 const fn=window.fetch
 window.broken660=true
 window.fetch=async(url,opt)=>{
 const key=url.split('/').pop()
 const models={gw_team_26:{people:[],owner:true},gw_tender55:{lots:[],jobs:[],partners:[],requests:[]},gw_flow161:[],gw_work27:[]}
 if(key in models)return new Response(JSON.stringify(broken660?{}:models[key]))
 return fn(url,opt)
 }
 }""")
 for page,selector,text in [
  ('r26_people','gw-team','Rollen vorab ansehen'),
  ('erp_tenders55','gw-tenders55','Neue Zugangsanträge')]:
  ev("async page=>{broken660=true;erpOpenApp(page);await render()}",page)
  target=p.locator('#app '+selector)
  retry=target.get_by_role('button',name='Neu laden',exact=True)
  retry.wait_for(timeout=6000)
  assert 'unvollständig' in target.inner_text() and 'undefined' not in target.inner_text()
  ev('()=>{broken660=false}')
  retry.click()
  target.get_by_text(text,exact=True).first.wait_for(timeout=6000)
  assert 'unvollständig' not in target.inner_text()
  print('PASS retry',page)
 assert not errors,errors
finally:
 b.close();pw.stop()
