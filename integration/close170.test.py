"""Local frontend with fixture responses only. Run after staging build."""
from pathlib import Path
from playwright.sync_api import sync_playwright
from urllib.parse import urlparse
import os
with sync_playwright() as pw:
 b=pw.chromium.launch(executable_path=os.getenv('GW_CHROMIUM'),args=['--disable-gpu','--disable-dev-shm-usage'])
 p=b.new_page(viewport={'width':390,'height':844})
 errors=[]
 p.on('pageerror',lambda e:errors.append(str(e)))
 def serve(r):
  u=urlparse(r.request.url)
  file=Path('staging-public')/(u.path.strip('/') or 'index.html')
  if u.hostname=='localhost' and file.is_file():r.fulfill(path=file)
  else:r.fulfill(status=404,body='{}')
 p.route('**/*',serve)
 p.set_default_timeout(12000)
 p.goto('http://localhost/')
 ev=p.evaluate
 p.on('dialog',lambda dialog:dialog.accept())
 ev("""()=>{
 profile={owner:true};token='fixture';ownerSessionReady=true;view='operations';opsTab='orders';opsCase=''
 const id='00000000-0000-4000-8000-000000000001'
 const steps=Array.from({length:26},(_,i)=>({phase_no:i%8+1,key:'s'+i,title:'Aufgabe '+i,done:true}))
 for(const key of ['invoice','approval','sent','paid','commission','tasks','report','internal_stage','closed'])
 steps.push({phase_no:steps.length<31?9:10,key,done:['tasks','report'].includes(key),title:key})
 const ledger170={job:id,checked:true,settled:true,ready:true,staged:true,finished:true,bill:{num:'TEST',state:'sent',gross:29750,paid:29750,credit:0,id:2,rev:4}}
 const process={job_id:id,steps,ledger170,fee_gross_cents:'29750',selected_amount_cents:100000}
 const x={id,title:'Malerarbeiten',stage:'new',disposition:'active',closed:true,workflow_status:'done',numbers:{order_number:'TEST'},process}
 gwListRows={[id]:x}
 prepare170({items:[x]})
 window.fixture170=x
 document.querySelector('#app').innerHTML=gwListCard(x,'TEST')
 }""")
 assert ev("pct170(fixture170.process)")==100
 assert ev("fixture170.process.step_done")==36
 for func in ['gwListKanban','gwListTable']:
  assert ev(func+"([fixture170],{}).includes('100 %')")
 for w in (320,390,768,1024,1440):
  p.set_viewport_size({'width':w,'height':840})
  a=p.locator('[data-progress170]').first
  assert 'Testauftrag abgeschlossen' in a.inner_text()
  assert a.evaluate("x=>x.scrollWidth<=x.clientWidth+1")
  a.click()
  dlg=p.locator('#protocol170')
  assert dlg.evaluate("x=>x.scrollWidth<=x.clientWidth+1")
  if w==390:
   with p.expect_download() as dl: dlg.locator('[data-pdf]').click()
   assert dl.value.path().read_bytes().startswith(b'%PDF')
  dlg.locator('[data-exit]').click()
 assert ev("""()=>{let d=fixture170.process;d.ledger170.finished=d.ledger170.staged=false;f100Project(d,d.ledger170);return pct170(d)}""")==94
 assert ev("fixture170.process.next.key")=='internal_stage'
 assert ev("pct170({steps:[],closed:true})")==0
 assert not errors,errors
 print('R170 progress, cards, table, Kanban, dialog, PDF and 5 widths OK')
 b.close()
