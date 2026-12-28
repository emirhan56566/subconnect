"""Run from the repository root after building staging. Playwright Chromium, intercepted requests only."""
import os
from playwright.sync_api import sync_playwright
from pathlib import Path
from urllib.parse import urlparse
root=Path("staging-public")
pw=sync_playwright().start()
b=pw.chromium.launch(executable_path=os.getenv('GW_CHROMIUM'),args=['--disable-gpu','--disable-dev-shm-usage'])
p=b.new_page(viewport={'width':1366,'height':920})
p.set_default_timeout(8500)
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
ev("""async()=>{
 const rows=[
 {k:'cases',id:'1',title:'Kundenanfrage',flag:'new',mine:true},
 {k:'erp_sos',id:'1',title:'SOS',flag:'urgent',mine:true},
 {k:'tasks',id:'2',title:'Offer',day:'2026-12-20',mine:false},
 {k:'tasks',id:'3',title:'Check',day:'2026-12-23',mine:true},
 {k:'dates',id:'4',title:'Besprechung',day:'2026-12-23',state:'pending',rev:1,mine:true},
 {k:'approval_review',id:'5',title:'Rechnung',flag:'review',mine:true},
 {k:'erp_documents',id:'6',title:'Nachweis',mine:true},
 ...Array.from({length:105},(_,i)=>({k:'notifications',id:String(i),title:'Meldung',flag:'new',mine:true}))]
 window.fetch=async (url,opt)=>{
 const {p_op:op,p_data:v}=JSON.parse(opt.body)
 if(op==='create')rows.push({...v,k:'dates',id:'7',rev:1,state:'pending',mine:true})
 if(op==='done')rows.find(x=>x.id===v.id&&x.k==='dates').state='done'
 return new Response(JSON.stringify({owner:!!profile.owner,leader:false,team:[],today:'2026-12-23',rows:profile.owner?rows:[{k:'all',id:'8',title:'Eigene Aufgabe',day:'2026-12-22'}]}))
 }
 await w110Fetch()
}""")
p.wait_for_timeout(220)
def click(sel):p.locator(sel).first.click()
badge=lambda key:'#gw-sidebar .w110-badge[data-w110="'+key+'"]'
assert p.locator(badge('notifications')).first.text_content()=='99+'
assert p.locator(badge('tasks')).first.text_content()=='2'
assert ev("w110Rows('work').length") == 111
for w in [1366,1024,768,390,320]:
 p.set_viewport_size(dict(width=w,height=810))
 ev("()=>{gwSidebarMobileOpen=innerWidth<=760;gwSidebarSync();document.querySelector('#gw-sidebar [data-w110=dates]').closest('details').querySelector('summary').click()}")
 p.wait_for_timeout(160)
 assert not ev("""()=>[...document.querySelectorAll('#gw-sidebar .g90-link')].filter(el=>el.scrollWidth>el.clientWidth+2).map(el=>el.textContent).slice(0,4)"""),w
 click(badge('dates'))
 click('[data-w110="mode:month"]')
 assert p.locator('.w110-week button').count()==42
 assert ev("document.querySelector('#work110').scrollWidth<=document.querySelector('#work110').clientWidth+1")
 click('#work110 [data-w110=close]')
p.set_viewport_size(dict(width=1366,height=810))
click('#gw-sidebar [data-gw-group="Meine Zentrale"] summary')
click('#gw-sidebar .f120-add')
assert p.locator("#w110-create input[name=title]").is_visible()
click('#work110 [data-w110=close]')
click('#gw-sidebar [data-w110=work]')
p.locator('#work110 select').select_option('mine')
assert p.locator(badge('tasks')).first.text_content()=='1'
click('#work110 [data-w110=dates]')
click('[data-create110] summary')
p.locator('#w110-create [name=title]').fill('Termin Test')
click('#w110-create button')
p.wait_for_timeout(120)
assert p.locator(badge('dates')).text_content()=='2'
click('#work110 [data-w110^="done:"]')
p.wait_for_timeout(120)
assert p.locator(badge('dates')).text_content()=='1'
ev("""async()=>{profile={owner:false,staff_role:'staff'};view='staff';gwSidebarKey='';gwSidebarSync();await w110Fetch()}""")
p.wait_for_timeout(200)
assert p.locator(badge('tasks')).count()==0
assert p.locator(badge('all')).text_content()=='1'
assert p.locator('#work110').count()==0
assert not errors,errors
print('PASS')
b.close();pw.stop()
