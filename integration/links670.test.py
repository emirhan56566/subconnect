"""Check the destination forms and mail hand-off without external services."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('network580',"ev(\"()=>{window.empty580=true;start580='firms';landing580()}\")")
try:
 ev("""()=>{
 const fn=window.fetch
 window.fetch=async (url,opt)=>url.endsWith('gw_ops390')?new Response(JSON.stringify({people:[],jobs:[],rules:[],rows:[]})):fn(url,opt)
 }""")
 p.locator('#board140 [data-network580=firms]').click()
 ready()
 loc('[data-do580=manage]').first.click()
 p.locator('#ops390 form[data-op=partner400] [name=name]').wait_for()
 assert 'Noch keine Einträge im Betriebsverzeichnis' in p.locator('#ops390').inner_text() and not errors,errors
 print('PASS 323')
finally:
 db.terminate();db.wait();b.close();pw.stop()

fixture('control620',"p.locator('[data-start600=finance]').first.click()")
try:
 ev("""()=>{
 const fn=window.fetch
 window.fetch=async(url,opt)=>{
 const r=await fn(url,opt)
 if(url.endsWith('gw_control620')&&JSON.parse(opt.body).op==='compose'){
  const d=await r.json()
  d.templates=[{title:'Test',body:'Ort {{Ort}} · {{Projekt}}'}]
  return new Response(JSON.stringify(d))
 }
 return r
 }
 }""")
 p.locator('[data-start600=finance]').first.click()
 ready()
 click('c-detail')
 click('c-compose')
 fld('template').select_option(index=1)
 click('c-use')
 assert fld('text').input_value()=='Ort Bonn · Musterakte',fld('text').input_value()
 print('PASS 353')
 click('tab','mail')
 src=Path('integration/hub480.test.py').read_text()
 exec(src[src.index('ev("""()=>{'):src.index('q=lambda sel:')])
 loc('[data-do600=c-intake]').first.click(timeout=6500)
 p.locator('#hub480 [data-do480=message]').first.wait_for(timeout=6500)
 assert 'Anfrage AN-1' in p.locator('#hub480 main').inner_text() and not errors,errors
 print('PASS 342')
finally:
 db.terminate();db.wait();b.close();pw.stop()
