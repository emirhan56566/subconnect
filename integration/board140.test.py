"""Run from the repository root after building staging. Playwright Chromium, intercepted requests only."""
import os
from playwright.sync_api import sync_playwright
from pathlib import Path
from urllib.parse import urlparse
basepath=Path("staging-public")
pw=sync_playwright().start()
b=pw.chromium.launch(executable_path=os.getenv('GW_CHROMIUM'),args=['--disable-gpu','--disable-dev-shm-usage'])
p=b.new_page(viewport={'width':1366,'height':920})
p.set_default_timeout(8500)
failures=[]
errors=[]
p.on("pageerror",lambda e: errors.append(str(e)))
def serve(r):
 u=urlparse(r.request.url)
 file=basepath/(u.path.strip('/') or 'index.html')
 if u.hostname=="localhost" and file.is_file():r.fulfill(path=file)
 else:r.fulfill(status=404,body="{}")
p.route("**/*",serve)
p.goto("http://localhost/")
ev=p.evaluate
ev("""()=>{profile={owner:true};token='test';ownerSessionReady=true;ownerLastActivity=ownerSessionStarted=Date.now();view='operations';opsTab='erp_home';nav();gwSidebarSync();window.show=(html)=>{let f=document.createElement('section');f.innerHTML=html;gwReplace(document.getElementById('app'),f)};show(opTabs()+erpHome())}""")
ev("""async()=>{
 opsTab='erp_dashboard';gwSidebarSync()
 const day=berlinDate(),older=w110Day(day,-170),region='56566 Neuwied'
 const jobs=[{id:'a',title:'Musterauftrag',ref:'GW-01',region,kind:'request',sector:'Maler',ord:'A-1',firms:1,created_at:day,stage:'research'},
 {id:'b',title:'<img src=x onerror=alert(1)>',region:'Koblenz',kind:'sos',sector:'Tiefbau',created_at:day},
 ...Array.from({length:15},(_,i)=>({id:'j'+i,created_at:older,kind:'request',stage:'done',region,sector:'Maler'}))]
 const db={hub:{cases:jobs},members:[{uid:'u',name:'Testperson',assigned:1,active:true,released:true}],assigned:[{job:'a',person:'u'}],
 records:[{kind:'ledger',job:'a',data:{cents:1000,date:day}},{kind:'capacity',data:{slots:5,person:'u'}}],
 partners:[{name:'Firma',uses:1,expired:1,id:'p'}],tasks:[{job:'a',title:'Anrufen',due:w110Day(day,-1)}],
 offers:[{job:'a'}],ads:[{job:'a',ad:'k'}],marketing:{channels:[{id:'m',name:'Kleinanzeigen'}],ads:[{id:'k',channel:'m'}],leads:[],costs:[{ad:'k',amount:20,date:day}]}}
 const bill={job:'a',num:'GW-Test',id:1,state:'sent',gross:12500,credit:155,paid:345,due:w110Day(day,-3),doc:{date:day}}
 const ledger={cash:[{date:day,cents:345}],rows:[bill,{...bill,state:'cancelled'},{...bill,peer:true},{...bill,state:'draft'},
 ...Array.from({length:5},(_,i)=>({...bill,id:10+i,job:'j'+i,doc:{date:w110Day(older,12)},paid:12345}))]}
 window.ownerActionMock={test_only:true,data:{balances:[{account:'cash_test',balance:45000},{account:'income',balance:-55000},{account:'expense',balance:10000}],rows:[{reference:'A',booked_on:day,debit:'cash_test',credit:'income',cents:55000},{reference:'B',booked_on:day,credit:'cash_test',debit:'expense',cents:10000}]}}
 http=async path=>path.endsWith('lab_journal_read')?ownerActionMock:null
 rpc29=async()=>db;f100RPC=async()=>ledger;erpCommissionPanel=erpPilotIntakePanel=async()=>''
 show(opTabs()+await r90Dashboard({}, {},{},'',''))
}""")
root=p.locator('#board140')
def click(k):root.locator('[data-b140="'+k+'"]').first.click()
def choose(k,v):root.locator('[data-f140="'+k+'"]').select_option(v)
def labels():return root.locator('.b140-stat b').all_text_contents()
assert labels()[0:3]==['2','1','50 %'],labels()
assert '123,45' in labels()[3] and '120,00' in labels()[4] and labels()[5]=='1'
assert ev("b140Period('2024-02-29',{unit:'Quartal',compare:'Vorjahr'})")==['2024-01-01','2024-02-29','2023-01-01','2023-02-28']
assert ev("b140Period('2026-12-23',{unit:'Woche'})")==['2026-12-21','2026-12-23','2026-12-18','2026-12-20']
assert ev("b140Forecast([], [{age:0}],30)[0].amount")==None
assert '1/1' in root.inner_text()
root.locator('.b140-stat').first.click()
assert root.locator('.b140-list [data-action=ops_case]').count()==2
assert not root.locator('.b140-list img').count()
click('back')
root.locator('.b140-stat').nth(3).click()
assert root.locator('[data-f100=record]').get_attribute('data-ref')=='a|1'
click('back')
choose('region','Koblenz')
assert labels()[0]=='1' and labels()[1]=='0'
click('clear')
choose('person','u')
assert labels()[0]=='1'
click('clear')
root.locator('.b140-config summary').click()
root.locator('[data-show140="0-0"]').uncheck()
assert not root.locator('.b140-grid').get_by_text('Testbelege und Ausgaben',exact=True).count()
root.locator('[data-show140="0-0"]').check()
click('wide:0-0')
assert root.locator('.wide140').count()==1
click('wide:0-0')
click('down:0')
click('up:1')
root.locator('.b140-config summary').click()
for w in [1366,1024,768,390,320]:
 p.set_viewport_size(dict(width=w,height=810))
 ev("()=>{erpDark=innerWidth===768;gwSidebarSync()}")
 for i in range(8):
  click('tab:'+str(i))
  if i==1:assert '450,00' in root.inner_text() and '550,00' in root.inner_text()
  if i==2:assert 'Szenarien' in root.inner_text()
  if i==5:assert 'Kleinanzeigen' in root.inner_text()
  if i==6:assert 'PLZ 5' in root.inner_text()
  issues=root.evaluate("""e=>[...e.querySelectorAll('button,select,input,article,nav,h1,h2')].filter(x=>x.getClientRects().length&&x.checkVisibility()&&x.clientWidth&&(x.scrollWidth>x.clientWidth+3||x.getBoundingClientRect().right>innerWidth+2)).map(x=>[x.className,x.textContent.slice(0,40),x.clientWidth,x.scrollWidth])""")
  if issues:failures.append((w,i,issues[:2]))
 print('width',w)
assert not failures,failures
ev("()=>{show(b140Start(null,null))}")
assert 'Unternehmensdaten fehlen' in root.inner_text()
ev("()=>{profile={owner:false,staff_role:'staff'};view='staff';gwSidebarSync()}")
assert ev("b140===null")
assert ev("r90Dashboard({}, {},{},'','')")==''
assert not errors,errors
print('PASS')
b.close();pw.stop()
