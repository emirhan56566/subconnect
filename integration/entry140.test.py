"""Run from the repository root after building staging. Playwright Chromium, intercepted requests only."""
import os
from playwright.sync_api import sync_playwright
from pathlib import Path
from urllib.parse import urlparse
root=Path("staging-public")
pw=sync_playwright().start()
b=pw.chromium.launch(executable_path=os.getenv('GW_CHROMIUM'),args=['--disable-gpu','--disable-dev-shm-usage'])
p=b.new_page(has_touch=True,viewport={'width':1366,'height':920})
p.set_default_timeout(18000)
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
for path in ('erp.html','r140-online.html','r90-online.html'):
 p.goto('http://localhost/'+path)
 assert p.locator('[data-form=login]').count()==1,path
 assert not p.locator('#gw-sidebar,#board140').count()
# Intercept identity and all API responses locally. Exercise real application routing.
ev("""async()=>{
 const id='00000000-0000-4000-8000-000000000001'
 window.fetch=async url=>{
 const key=url.split('/').pop()
 const mock={gw_owner_security_status:{mode:'staging_security',real_approvals_enabled:false,legacy_enforcement:false,totp_enrolled:true,aal2:true,fresh_totp:true},
 user:{factors:[{id,status:'verified',factor_type:'totp'}]},challenge:{id},verify:{access_token:'local-only'},
 gw_owner_actions_unlock:{unlocked:true},gw_cockpit:{hub:{cases:[]},members:[],tasks:[],records:[],offers:[],partners:[]}}
 return new Response(JSON.stringify(mock[key]||{}))
 }
 profile={owner:true};token='local-only';ownerSessionReady=false
 await render()
}""")
assert not p.locator('#gw-sidebar,#board140').count()
p.locator('[data-form=owner_mfa_verify] [name=code]').fill('123456')
p.locator('[data-form=owner_mfa_verify] button').first.click()
p.locator('#board140 h1').wait_for()
assert p.locator('#board140 nav button').count()==8
assert p.locator('#gw-sidebar [data-gw-group] summary').all_text_contents()==['Mein Arbeitsplatz','Tagesgeschäft','Verwaltung','Auswertung','System']
assert ev("""()=>r90All().flatMap(g=>g[1]).every(([id])=>document.querySelector('#gw-sidebar [data-id="'+id+'"]'))""")
p.locator('[data-gw-group="Tagesgeschäft"] summary').hover()
p.locator('[data-gw-group="Tagesgeschäft"] .f120-panel').wait_for()
assert p.locator('[data-gw-group="Tagesgeschäft"] [data-id=orders]').is_visible()
p.keyboard.press('Escape')
ev("""async()=>{ownerSessionCheck=async()=>{};erpOpenApp('erp_home');await render()}""")
p.locator('#nav [data-action=owner_erp_nav]').last.evaluate('b=>b.click()')
p.locator('#board140 h1').wait_for()
assert not errors,errors
print('PASS · login, owner confirmation, five groups, eight views, owner navigation')
b.close();pw.stop()
