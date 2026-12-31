"""Success paths for handoffs that previously ended at the boundary of a test fixture."""
from pathlib import Path
import json
assert __debug__
exec(Path('integration/fixture655.py').read_text())
targets=json.loads(Path('integration/targets655.json').read_text())
fixture('guide560','assert ev("""()=>testGuide.steps.length')
try:
 ev("""()=>{
 const fn=window.fetch
 window.read660=[]
 window.fetch=async (url,opt)=>{
  if(!url.endsWith('gw_erp_call_read'))return fn(url,opt)
  const id=JSON.parse(opt.body).p_job
  read660.push(id)
  return new Response(JSON.stringify({internal_only:true,job_id:id,title:'Muster 660',active:true,
   session:{started_at:'2026-12-29T12:00:00Z',id:'local',revision:1,payload:{}},template:{id:'TEST',config:{opening:'Projekt [Projekt]',closing:'Danke',extras:{Allgemein:['Größe?']},prompts:{}}},
   history:[],contact:{revision:1,value:{name:'Muster'}},budget:{revision:1,payload:{}},schedule:{revision:1,value:{}},
   lv:{revision:1,value:{positions:[]}}}))
 }
 }""")
 p.locator('[data-filter560=all]').click()
 for i,_,key,_ in targets:
  if not 500<=i<=512:continue
  name=key.split('=')[1]
  selector='[data-gw-call-open="'+name+'"]'
  print('Testing',i,flush=True)
  if not p.locator(selector).count():
   ev("""s=>{for(const b of document.querySelectorAll('[data-line560] [data-go560]')){
    b.click();if(document.querySelector(s))return
   }}""",selector)
  assert p.locator(selector).count(),i
  ev("""s=>{const b=document.querySelector(s);for(let n=b;n;n=n.parentElement)if(n.tagName==='DETAILS')n.open=true;b.click()}""",selector)
  p.wait_for_function("()=>document.querySelector('#gw-call-form,#gw-call-dialog [role=alert]')",timeout=3500)
  assert p.locator('#gw-call-form').count(),(i,errors,p.locator('#gw-call-dialog').inner_text())
  assert ev('()=>gwCallCtx.key')==name,i
  assert p.locator('#gw-call-dialog [aria-pressed=true]').first.get_attribute('data-gw-call-section')==name.split(':')[0]
  if ':' in name:assert p.locator('#gw-call-form [name=review_kind]').input_value()==name.split(':')[1]
  ev('()=>gwCallRemove()')
 assert ev("()=>read660.length===13&&read660.every(x=>x===testGuide.job_id)")
 assert not errors,errors
 print('PASS 500–512 · 13 named call sections and original order ID')
finally:
 b.close();pw.stop()

fixture('master190',"p.locator('[data-gw-group=Stammdaten] summary').click()")
try:
 for i,_,key,_ in targets:
  if not 595<=i<=602:continue
  group=p.locator('[data-gw-group=Stammdaten]')
  group.locator('summary').hover()
  group.get_by_text(key,exact=True).first.click(timeout=4500)
  p.locator('#master190 form').wait_for(timeout=4000)
  if i in (596,601):
   assert key.split(' ',1)[1] in p.locator('#master190 h2').inner_text()
  else:
   assert key in p.locator('#master190 details[open] summary').first.inner_text(),i
  p.locator('#master190 header button').click()
  p.locator('#master190').wait_for(state='detached')
 assert not errors,errors
 print('PASS 595–602 · eight master data destinations')
finally:
 b.close();pw.stop()
