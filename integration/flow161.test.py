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
 ev("""()=>{window.fetch=async (url,options)=>{
 const {op}=JSON.parse(options.body)
 const responses={profiles:[{display:'Test',free:1,trade:'Bau',region:'Koblenz'}],read:{flow:{},kind:'sos',history:[]},feed:{calls:[],slots:3},capacity:true,qualify:{rev:1}}
 return new Response(JSON.stringify(responses[op]||{}))
 }}""")
 p.locator('gw-profiles161 button').click()
 p.get_by_text('Geprüft',exact=False).first.wait_for()
 ev("""()=>{projectDraft={trade:'Trockenbau'};projectStep=1;requestKind='request';restoredRequest()}""")
 p.locator('gw-assist161 summary').click()
 p.locator('textarea[name=description]').fill('Trockenbau für Wohnzimmer')
 p.locator('[data-a161=ask]').click()
 assert 'Mögliches Gewerk · Trockenbau' in p.locator('gw-assist161').inner_text()
 p.locator('gw-assist161 input').first.fill('100 m²')
 p.locator('[data-a161=add]').click()
 assert '100 m²' in p.locator('textarea[name=description]').input_value()
 ev("""()=>{profile={owner:true};token='fixture';ownerSessionReady=true;view='operations';opsCase='a';
 document.querySelector('#app').innerHTML='<gw-case161 job="a"></gw-case161><gw-partner161></gw-partner161>'}""")
 p.locator('[data-a161=read]').click()
 p.locator('[data-v=contact]').check()
 p.locator('[data-v=scope]').check()
 assert '30 / 100' in p.locator('[data-score]').inner_text()
 p.locator('[data-a161=qualify]').click()
 p.locator('gw-case161 [data-info161]').filter(has_text='Gespeichert').wait_for()
 p.locator('gw-partner161 summary').click()
 p.locator('[data-v=alias]').fill('Testfirma')
 p.locator('[data-v=until_day]').fill('2027-01-01')
 p.locator('[data-a161=capacity]').click()
 p.locator('gw-partner161 [data-info161]').filter(has_text='Gespeichert').wait_for()
 for w in [320,390,768,1024,1366]:
  p.set_viewport_size(dict(width=w,height=880))
  assert ev("()=>[...document.querySelectorAll('.gw161')].every(x=>x.scrollWidth<=x.clientWidth+1)"),w
 ev("""()=>{api190=async()=>({company:{tax:'19',regime:'regular'}});gwCommissionRead=async()=>({id:1,anchors:[[1000000,60000]]}); f100Show({job:'a',bill:{state:'draft',doc:{},rev:1,gross:0,credit:0,paid:0},today:'2026-12-23',plan:71400,eligible:true,history:[]})}""")
 p.locator('#finance100 details').filter(has_text='Grundgebühr').locator('summary').click()
 p.locator('[data-field=base]').fill('10000')
 p.locator('[data-f100=tariff]').click()
 assert p.locator('[data-field=price]').input_value()=='600.00'
 assert p.locator('#finance100 [role=status]').first.inner_text().startswith('Bruttobetrag')
 ev("""()=>{f100Close()
 const day=berlinDate()
 const bids=[1,2,3].map(n=>({partner:String(n),name:'Betrieb '+n,state:'Angebot',answered:day,valid:day,prices:[100*n],total:100*n}))
 const data={jobs:[],partners:[],requests:[],masters:[],lots:[{id:'one',title:'Test LV',trade:'Trockenbau',region:'Koblenz',deadline:day,lines:[{name:'Boden',qty:1,unit:'m²'}],bids}]}
 window.fetch=async (url,options)=>new Response(JSON.stringify(url.includes('gw_flow161')?[{pid:'1',stars:5}]:url.includes('erp-api')?{ok:{Vorschläge:[{Gewerk:'Trockenbau'}],Positionen:[{name:'Testwand',qty:25,unit:'m²'}],Rückfragen:[]}}:data))
 document.querySelector('#app').innerHTML='<gw-tenders55></gw-tenders55>'}""")
 p.locator('gw-tenders55 .t-tabs [data-id=lots]').click()
 assert 'Gesamt / 100' in p.locator('gw-tenders55').inner_text()
 p.locator('gw-tenders55 .t-tabs [data-id=prices]').click()
 p.locator('[data-qty161]').fill('5')
 p.locator('[data-act=calc161]').click()
 assert '10,00' in p.locator('gw-tenders55').inner_text()
 p.locator('gw-tenders55 .t-tabs [data-id=draft]').click()
 p.locator('gw-tenders55 select[name=trade]').select_option('Trockenbau')
 p.locator('gw-tenders55 textarea[name=notes]').fill('25 m² Trockenbau')
 p.locator('[data-act=server161]').click()
 p.locator('gw-tenders55 [data-lines] input[name=name]').wait_for()
 assert p.locator('gw-tenders55 [data-lines] input[name=name]').input_value()=='Testwand'
 assert not errors,errors
 print('PASS public profile, customer assistant, scoring, capacity, 5 widths, tariff and tax')
 b.close()
