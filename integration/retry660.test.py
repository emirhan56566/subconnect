"""Owner session, synthetic transport failure followed by a successful reload."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('entry140',"assert p.locator('#board140 nav button')")
try:
 ev("""()=>{
 const original=window.fetch
 window.fail660=true
 window.fetch=async (url,opt)=>{
  const key=url.split('/').pop()
  if(['gw_desk220','gw_auto350','gw_ops390'].includes(key)){
   if(fail660)return new Response('{}',{status:503})
   if(key==='gw_desk220')return new Response(JSON.stringify({test:true,rows:[],events:[],today:'2026-12-31'}))
  }
  return original(url,opt)
 }
 }""")
 for section,dialog,expected in [
   ("start220('mail')",'desk220','Interne Aktenpost'),
   ("start220('tender')",'desk220','Noch kein aktives Los'),
   ("start220('finance')",'desk220','Offene Posten'),
   ("start350()",'auto350','Nach Auslöser'),
   ("launch390()",'ops390','Mitarbeiter einrichten')]:
  ev('()=>{fail660=true;'+section+'}')
  dlg=p.locator('#'+dialog)
  def wait():p.locator('#'+dialog+':not([aria-busy])').wait_for(timeout=6000)
  wait()
  assert dlg.locator('output').first.inner_text().strip()
  assert 'geladen …' not in dlg.locator('main').inner_text(),section
  assert 'Aktualisieren' in dlg.locator('main').inner_text()
  ev('()=>{fail660=false}')
  dlg.get_by_role('button',name='Aktualisieren',exact=True).first.click()
  wait()
  assert expected in dlg.inner_text(),dlg.inner_text()[:500]
  assert not dlg.locator('[data-loading660]').count()
  dlg.get_by_role('button',name='Schließen',exact=True).first.click()
  dlg.wait_for(state='detached',timeout=4000)
  print('PASS 503, retry, close',section)
 assert not errors,errors
finally:
 b.close();pw.stop()
