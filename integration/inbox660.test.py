"""Owner and staff views with a controlled mailbox, plus a real X84 round trip."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('hub480',"p.locator('#board140 [data-start480=home]').click()")
try:
 ev("()=>start480('mail')")
 wait()
 assert 'Anfrage AN-1' in q('main').inner_text()
 click('page','lots')
 click('lv')
 q('[name=source]').fill('Fassade 80 m² 35,00 €')
 click('extract')
 with p.expect_download(timeout=6000) as item:click('x84')
 q('[name=name0]').fill('Zu ersetzen')
 q('[name=file]').set_input_files({'name':'test.x84','mimeType':'text/xml','buffer':Path(item.value.path()).read_bytes()})
 click('read')
 assert q('[name=name0]').input_value()=='Fassade' and float(q('[name=qty0]').input_value())==80
 click('validate')
 assert 'formal vollständig' in q('output').inner_text(),q('output').inner_text()
 print('PASS 299 305 · X84 loaded and validated')
 q('[data-do480=exit]').click()
 p.locator('#hub480').wait_for(state='detached')
 ev("""()=>{
 const original=window.fetch
 window.fetch=async (url,opt)=>{
  if(url.endsWith('gw_hub480')&&JSON.parse(opt.body).op==='mine')
   return new Response(JSON.stringify({test_only:true,rows:[{job:'AU-660',subject:'Rückfrage',note:'Bitte prüfen'}]}))
  return original(url,opt)
 }
 profile={owner:false,staff_role:'staff'};token='local-only';view='staff';gwSidebarSync()
 document.querySelector('[data-start480=mine]').click()
 }""")
 wait()
 assert all(s in q('main').inner_text() for s in ['AU-660','Rückfrage','Bitte prüfen'])
 assert not q('[data-do480=page]').count()
 assert not errors,errors
 print('PASS 558 · staff sees assigned note without owner navigation')
finally:
 b.close();pw.stop()
