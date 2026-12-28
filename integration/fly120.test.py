"""Run from the repository root after building staging. Playwright Chromium, intercepted requests only."""
import os
from playwright.sync_api import sync_playwright
from pathlib import Path
from urllib.parse import urlparse
root=Path("staging-public")
pw=sync_playwright().start()
b=pw.chromium.launch(executable_path=os.getenv('GW_CHROMIUM'),args=['--disable-gpu','--disable-dev-shm-usage'])
p=b.new_page(has_touch=True,viewport={'width':1366,'height':920})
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
assert not p.locator("#gw-sidebar").count()
# Keep the offline session valid during the 60-second lease check on slower machines.
ev("""()=>{
 const native=window.fetch
 window.fetch=(url,o)=>String(url).endsWith('/rest/v1/rpc/gw_owner_session_touch')?
  Promise.resolve(new Response(JSON.stringify({unlocked:true}))):native(url,o)
 profile={owner:true};token='local.'+btoa(JSON.stringify({exp:Math.floor(Date.now()/1000)+3600}))+'.test';ownerSessionReady=true;ownerLastActivity=ownerSessionStarted=Date.now();view='operations';opsTab='erp_home';nav();gwSidebarSync();window.show=(html)=>{let f=document.createElement('section');f.innerHTML=html;gwReplace(document.getElementById('app'),f)};show(opTabs()+erpHome())}""")
day=p.locator('[data-gw-group="Meine Zentrale"] summary')
panel=p.locator('#gw-sidebar details[open] .f120-panel')
day.hover()
panel.wait_for()
panel.hover()
p.wait_for_timeout(350)
assert panel.is_visible()
day.click()
p.mouse.move(1120,440)
p.wait_for_timeout(340)
assert panel.is_visible()
p.mouse.click(1150,770)
assert not panel.count()
p.locator('summary[title="Apps suchen"]').click()
f=panel.locator('input')
f.fill('Termine')
assert panel.locator('.gw-side-link[data-w110=dates]').count()==1
p.keyboard.press('Escape')
assert not panel.count()
p.keyboard.press('Control+b')
p.locator('body.gw-erp-compact').wait_for()
day.click()
assert p.locator('#gw-sidebar [data-gw-group] summary svg').count()==17
assert panel.locator('[data-id=tasks] .gw-side-label').is_visible()
p.keyboard.press('Escape')
p.keyboard.press('Control+b')
p.locator('body.gw-erp-compact').wait_for(state='detached')
for w in [1366,1024,768,390,320]:
 p.set_viewport_size(dict(width=w,height=650))
 ev("()=>{gwSidebarMobileOpen=innerWidth<=760;erpDark=innerWidth===768;gwSidebarSync()}")
 for s in p.locator('#gw-sidebar details[data-gw-group] summary').all():
  s.tap()
  assert panel.count()==1
  assert panel.evaluate("""e=>{let r=e.getBoundingClientRect();return r.left>=0&&r.right<=innerWidth+1&&r.top>=0&&r.bottom<=innerHeight+1&&e.scrollWidth<=e.clientWidth+1&&[...e.querySelectorAll('.g90-link')].every(a=>[...a.children].every((c,i)=>!i||c.getBoundingClientRect().left>=a.children[i-1].getBoundingClientRect().right-1))}"""),(w,s.text_content())
  panel.locator('.f120-head button').tap()
  assert not panel.count()
 print('OK',w)
p.set_viewport_size(dict(width=1200,height=800))
ev("()=>{opsTab='orders';gwSidebarMobileOpen=false;gwSidebarSync()}")
day.click()
panel.locator('[data-pin=tasks]').click()
p.locator('summary[title=Favoriten]').click()
assert panel.locator('[data-pin=tasks][aria-pressed=true]').count()>=1
# Intercept the network-backed runner at the dispatch boundary.
ev("()=>{run=async f=>{await f();gwSidebarSync()};erpOpenApp=id=>{window.openedApp=id}}")
panel.locator('[data-id=tasks]').first.click()
assert ev('window.openedApp')=='tasks'
ev("""()=>{profile={owner:false,staff_role:'staff'};view='staff';gwSidebarKey='';gwSidebarSync()}""")
assert not p.locator('#gw-sidebar [data-id=finance_review]').count()
p.keyboard.press('Control+k')
assert panel.locator('input').evaluate('e=>e===document.activeElement')
ev("()=>{profile=null;view='home';gwSidebarSync()}")
assert not p.locator('#gw-sidebar').count()
assert not errors,errors
print('PASS')
b.close();pw.stop()
