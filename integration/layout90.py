"""Run from the repository root after building staging. Playwright Chromium, intercepted requests only."""
import os
from playwright.sync_api import sync_playwright
from pathlib import Path
from urllib.parse import urlparse
root=Path("staging-public")
pw=sync_playwright().start()
b=pw.chromium.launch(executable_path=os.getenv('GW_CHROMIUM'),args=['--disable-gpu','--disable-dev-shm-usage'])
p=b.new_page(viewport={'width':1366,'height':920})
p.set_default_timeout(2200)
failures=[]
errors=[]
p.on("pageerror",lambda e: errors.append(str(e)))
def serve(r):
 u=urlparse(r.request.url)
 file=root/(u.path.strip('/') or 'index.html')
 if u.hostname=="localhost" and file.is_file():r.fulfill(path=file)
 else:r.fulfill(status=404,body="{}")
p.route("**/*",serve)
p.goto("http://localhost/")
ev=p.evaluate
ev("""()=>{profile={owner:true};token='test';ownerSessionReady=true;ownerLastActivity=ownerSessionStarted=Date.now();view='operations';opsTab='erp_home';nav();gwSidebarSync();window.show=(html)=>{let f=document.createElement('section');f.innerHTML=html;gwReplace(document.getElementById('app'),f)};show(opTabs()+erpHome())}""")
def check(n):
 for width in [1366,1024,768,390,320]:
  p.set_viewport_size(dict(width=width,height=820))
  p.wait_for_timeout(100)
  size,issues=ev("""()=>[document.documentElement.scrollWidth,[...document.querySelectorAll('button,summary,select,h1,h2,input')].filter(e=>e.getClientRects().length&&e.checkVisibility()&&e.clientWidth&&(e.scrollWidth>e.clientWidth+3||e.getBoundingClientRect().right>innerWidth+2)).map(e=>[e.className,e.textContent.slice(0,22),e.scrollWidth,e.clientWidth]).slice(0,4)]""")
  print(n,width,size,issues,errors)
  if size>width or issues:failures.append((n,width,issues))
check('home')
p.locator('[data-r90=menu]').first.click()
assert ev("document.querySelector('#gw-sidebar').getBoundingClientRect().x") == 0
ev("""async()=>{opsTab='erp_dashboard';gwSidebarMobileOpen=false;gwSidebarSync();rpc29=async()=>({hub:{cases:[{created_at:berlinDate(),ord:1}],bills:[{issued:berlinDate(),gross:12345,paid:0}],cash:[],records:[]},cash:[],records:[],members:[],tasks:[],marketing:{ads:[],costs:[],leads:[]}});erpCommissionPanel=erpPilotIntakePanel=async()=>'';show(await r90Dashboard({traffic_counts:{red:1}}, {tasks:3,due:2}, {people:{}},'', ''))}""")
check('dash')
assert '123,45' in p.locator('.g90-stats').inner_text()
ev("""()=>{opsCase='1';erpCaseTab='overview';opsTab='orders';gwSidebarSync();show('<div class="gw-case-window">'+erpCaseNav(1)+'<div data-erp-case-section="overview"><button>Abschlussnachweis erstellen und prüfen</button></div><div hidden data-erp-case-section="documents">'+gwDocMenu('1',[{title:'ÜberlangerDateiname'.repeat(8),kind:'Vertrag',revision:1}],[],[])+'</div></div>')}""")
p.get_by_text('Abwicklung',exact=True).last.click()
p.locator('[data-erp-case-tab=documents]').click()
check('docs')
p.locator('.g90-files input').fill('überlanger')
assert p.locator('.g90-files button').first.is_visible()
p.locator('.g90-files input').fill('keine')
assert not p.locator('.g90-files button').first.is_visible()
ev("""()=>{erpCaseTab='process';const steps=Array.from({length:10},(_,i)=>({phase_no:i+1,key:i===7?'proof':'request',phase_title:'Prüfung der Unterlagen und Rückmeldung',title:'Abschlussnachweis erstellen und prüfen',guide:'Nachweis prüfen',done:i<7}));gwProcessCurrent={job_id:'1',steps,next:steps[7],documents:[]};show('<div class="gw-case-window"><div class="gw-quick-bar">'+gwQuickToolbar({id:'1',process:gwProcessCurrent,disposition:'active'})+'</div>'+erpCaseNav(1)+erpSection('process',gwProcessPanel(gwProcessCurrent))+erpSection('finance','<div id="gw-invoice-generate">'+gwTrialBox83('1')+'</div>')+'</div>')}""")
check('process')
p.locator('.gw-phase-row').nth(8).click()
assert ev('gwProcessSelectedPhase')==9
p.locator('.g90-tabs summary').filter(has_text='Finanzen').click()
p.locator('[data-r90=invoice]').click()
assert p.locator('#gw-invoice-generate').is_visible()
check('invoice')
ev("""()=>{opsCase=null;profile={staff_role:'researcher'};gwSidebarSync();show(erpStaffNav([{state:'assigned',brief:'Prüfung des Abschlussnachweises',due_on:berlinDate()}]))}""")
check('team')
ev("""async()=>{profile={owner:true};opsTab='approval_review';gwSidebarSync()
const ownerActionRpc=async name=>name==='gw_owner_actions_overview'?{unlocked:true,test_invoices:[{id:'one',gross_cents:'50000',document_number:'GW-TEST-2026-000001'},{id:'two',gross_cents:'90000',document_number:'GW-TEST-2026-000002'}]}:name==='gw_invoice_mail_status'?[{document_id:'two',provider_accepted:true,id:'abc',send_status:'accepted'}]:['one','two'].map(id=>({id,status:'Testentwurf'})),erpFactorOptions=async()=>({})
const panel=eval('('+ownerApprovalPanel.toString()+')');show(await panel())}""")
for width in [1366,1024,768,390,320]:
 p.set_viewport_size(dict(width=width,height=920))
 p.wait_for_timeout(110)
 for action in ['owner_mail_preview','owner_mail_status']:
  btn=p.locator('[data-action='+action+']')
  info=btn.evaluate("""b=>{const a=b.closest('article'),r=x=>x.getBoundingClientRect(),boxes=[...a.querySelectorAll('button,:scope > div > strong,summary')].filter(x=>x.offsetWidth&&(!x.closest('details')||x.tagName==='SUMMARY')).map(r)
  return [r(a.querySelector(':scope > div > strong')).top-r(b).bottom,boxes.every((v,i)=>boxes.slice(i+1).every(w=>Math.max(v.left-w.right,w.left-v.right,v.top-w.bottom,w.top-v.bottom)>=10)),a.scrollWidth<=a.clientWidth+1]}""")
  print(width,action,info)
  if info[0]<10 or not all(info[1:]):failures.append((width,action))
ev("""async()=>{
 opsTab='orders';opsCase='11111111-1111-4111-8111-111111111111';erpCaseTab='process'
 const r={job:opsCase,today:'2026-12-23',test_only:true,eligible:true,plan:71400,history:[],bill:{gross:71400,credit:0,paid:71400,state:'sent',num:'GW-TEST-1',id:1,rev:1,doc:{}}}
 window.fetch=async (url,options)=>{
 const a=JSON.parse(options.body).op
 if(a==='commission')r.checked=true
 if(a==='settle')r.settled=true
 return new Response(JSON.stringify(a==='read'?r:{test_only:true,saved:a,id:1}))
 }
 ownerSessionCheck=async()=>{}
 render=async()=>{
 const keys=['invoice','approval','sent','paid','commission','tasks','report','internal_stage','closed']
 const steps=keys.map((key,i)=>({key,phase_no:i<5?9:10,phase_title:i<5?'Rechnung & Zahlung':'Endgültiger Abschluss',title:key,guide:'Prüfen',mode:'auto',pilot_block:i<5,done:false}))
 const d=gwProcessCurrent={job_id:opsCase,steps,next:steps[0],pilot:true,documents:[],quality:{},open_tasks:1}
 await f100Load(d,{id:opsCase},{},{})
 show('<div class="gw-case-window">'+erpCaseNav(1)+erpSection('process',gwProcessPanel(d))+'</div>')
 }
 await render()
}""")
assert '4 von 6' in p.locator('#gw-process-phase-detail').inner_text()
assert '714,00' in p.locator('#gw-process-phase-detail').inner_text()
assert 'Pilotübergabe' not in p.locator('#gw-process-phase-detail').inner_text()
p.locator('[data-f100=open]').first.click()
p.locator('[data-f100=commission]').click()
p.locator('[data-f100=settle]').click()
p.wait_for_timeout(350)
assert ev('gwProcessSelectedPhase===10&&gwProcessCurrent.next.key==="tasks"') and not errors
assert not errors,errors
assert not failures,failures
b.close()
pw.stop()
