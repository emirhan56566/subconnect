"""Reopen, invoice refresh, process navigation. Local Playwright fixtures only."""
from pathlib import Path
from textwrap import dedent
assert __debug__
def local(name,marker):
 s=Path('integration/'+name+'.test.py').read_text()
 assert s.count(marker)==1
 header,body=s.split(marker)[0].split('with sync_playwright() as pw:\n')
 exec(header+'pw=sync_playwright().start()\n'+dedent(body),globals())
local('close170',' for w in (320,390')
try:
 p.set_default_timeout(5000)
 ev("""()=>{window.calls655=[];f100RPC=async(...args)=>{calls655.push(args);throw Error('local rejection')}}""")
 p.locator('[data-progress170]').first.click()
 dlg=p.locator('#protocol170')
 dlg.locator('summary').filter(has_text='Testauftrag wiedereröffnen').click()
 dlg.locator('[name=reason]').select_option('Sonstiges')
 dlg.locator('[name=note]').fill('   ')
 send=dlg.locator('form button')
 send.click()
 assert 'erläutern' in dlg.locator('[role=alert]').inner_text()
 assert ev('()=>!calls655.length')
 dlg.locator('[name=note]').fill('  Fehlender Nachweis  ')
 send.click()
 assert 'nicht bestätigt' in dlg.locator('[role=alert]').inner_text()
 assert send.is_enabled()
 args=ev('()=>calls655')
 assert args==[[ev('fixture170.id'),'reopen170',2,4,{'confirm':'yes','reason':'Sonstiges – Fehlender Nachweis'}]],args
 assert ev('pct170(fixture170.process)')==100 and not errors
 print('PASS reopen reason, revision, rejected write and retry state')
finally:
 b.close();pw.stop()

local('flow161'," assert p.locator('#finance100 [role=status]')")
try:
 p.set_default_timeout(5000)
 ev("""()=>{const fn=api190;window.refreshes=[];api190=async(...args)=>{refreshes.push(args);return fn(...args)}}""")
 p.locator('#finance100 [data-refresh]').click()
 assert ev("()=>refreshes.length===1&&refreshes[0][0]==='context'&&refreshes[0][1]==='a'")
 assert p.locator('[data-field=price]').input_value()=='600.00'
 assert not errors,errors
 print('PASS invoice refresh for same order and preserved line price')
finally:
 b.close();pw.stop()

exec(Path('integration/fixture655.py').read_text())
fixture('guide560',"assert ev(\"\"\"()=>testGuide.steps.length")
try:
 prompts=[]
 def cancel(dialog):
  prompts.append(dialog.message)
  dialog.dismiss()
 p.on('dialog',cancel)
 p.locator('[data-refresh560]').first.click()
 assert len(prompts)==1 and 'Nicht gespeicherte Eingaben' in prompts[0]
 assert p.locator('.guide560').count()
 ev("""()=>{const d=testGuide;d.steps.find(s=>s.key==='commission').done=true
 document.querySelector('#app').innerHTML='<div data-erp-case-section="process">'+gwProcessPanel(d)+'</div>'+gwWorkEditors(d)}""")
 p.locator('[data-filter560=all]').click()
 ev("""()=>{const fn=Element.prototype.scrollIntoView
 window.dest655=[]
 Element.prototype.scrollIntoView=function(...a){dest655.push(this.id);return fn.apply(this,a)}}""")
 p.locator('[data-go560=settle]').first.click()
 p.locator('#gw-work-step-settle').wait_for(state='attached',timeout=3000)
 assert ev("()=>gwProcessSelectedPhase===9||dest655.includes('gw-work-step-settle')")
 assert not errors,errors
 print('PASS refresh warning, cancellation and settlement destination')
finally:
 b.close();pw.stop()
