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
for path in ('erp.html','r350-online.html','r280-online.html','r220-online.html','r190-online.html','r170-online.html','r161-online.html','r141-online.html','r140-online.html','r90-online.html'):
 p.goto('http://localhost/'+path)
 assert p.locator('[data-form=login]').count()==1,path
 assert not p.locator('#gw-sidebar,#board140').count()
# Intercept identity and all API responses locally. Exercise real application routing.
ev("""async()=>{
 const id='00000000-0000-4000-8000-000000000001'
 window.fetch=async url=>{
 const key=url.split('/').pop()
 const mock={gw_erp_manual_case_contacts:[],gw_owner_security_status:{mode:'staging_security',real_approvals_enabled:false,legacy_enforcement:false,totp_enrolled:true,aal2:true,fresh_totp:true},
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
assert p.locator('#gw-sidebar [data-gw-group] summary').all_text_contents()==['Meine Zentrale','Auftragssteuerung','Stammdaten','Kunden & Vertrieb','Partnernetzwerk','Ausschreibung & Vergabe','Finanzwesen','Dokumente & Verträge','Marketing & Wachstum','Team & Organisation','Analyse & Controlling','Automatisierung','Gewerkora Assist','Wissenszentrum','Hilfe & Support','Systemverwaltung','Mein Konto']
assert p.locator('#gw-sidebar [data-gw-group] summary svg').count()==17
assert p.locator('#board140 h1').inner_text()=='Unternehmenscockpit'
assert ev("""()=>r90All().flatMap(g=>g[1]).every(([id])=>document.querySelector('#gw-sidebar [data-id="'+id+'"]'))""")
p.locator('[data-gw-group="Auftragssteuerung"] summary').hover()
p.locator('[data-gw-group="Auftragssteuerung"] .f120-panel').wait_for()
assert p.locator('[data-gw-group="Auftragssteuerung"] [data-id=orders]').is_visible()
p.keyboard.press('Escape')
ev("""async()=>{ownerSessionCheck=async()=>{};erpOpenApp('erp_home');await render()}""")
p.locator('#nav [data-action=owner_erp_nav]').last.evaluate('b=>b.click()')
p.locator('#board140 h1').wait_for()
for kind,title in [('order','Neuen Auftrag anlegen'),('inquiry','Neue Anfrage anlegen')]:
 p.locator('[data-gw-group="Auftragssteuerung"] summary').click()
 p.locator('.quick141 [data-id="'+kind+'"]').click()
 p.locator('#gw-manual-case').wait_for()
 assert title in p.locator('#gw-manual-case').inner_text()
assert ev("""()=>{const el=document.createElement("section");el.innerHTML="<div data-g90-bar></div>";tabs141.set("a","Akte A").set("b","Akte B");renderTabs141(el,"b");const ok=el.querySelector("[data-action=ops_case]").dataset.id==="a" && el.querySelector("[aria-current]").textContent==="Akte B";el.querySelector("button[aria-label*=entfernen]").click();tabs141.clear();return ok && el.querySelectorAll(".tabs141>div").length===1}""")
assert not errors,errors
print('PASS · login, owner confirmation, twelve areas and five utilities, eight views, owner navigation')
b.close();pw.stop()
