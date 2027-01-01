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
for path in ('erp.html','r670-online.html','r660-online.html','r656-online.html','r650-online.html','pruefzentrale.html','zentrale.html','live.html','r520-online.html','r480-online.html','r430-online.html','r400-online.html','r390-online.html','workflows.html','r350-online.html','r280-online.html','r220-online.html','r190-online.html','r170-online.html','r161-online.html','r141-online.html','r140-online.html','r90-online.html'):
 p.goto('http://localhost/'+path)
 assert p.locator('[data-form=login]').count()==1,path
 assert not p.locator('#gw-sidebar,#board140,#auto350,#ops390,#vault430,#hub480,#live520,#occ656,[data-start520],[data-start480],[data-center390],[data-open350]').count()
p.goto('http://localhost/erp.html#beleg=11111111-1111-4111-8111-111111111111')
assert ev("()=>!location.hash&&requested430==='11111111-1111-4111-8111-111111111111'&&document.querySelectorAll('#vault430').length===0")
p.goto('http://localhost/r430-online.html')
def confirm_owner():
 # Intercept identity and all API responses locally. Exercise real application routing.
 ev("""async()=>{
  const id='00000000-0000-4000-8000-000000000001'
  window.fetch=async url=>{
  const key=url.split('/').pop()
  const mock={gw_erp_manual_case_contacts:[],gw_owner_security_status:{mode:'staging_security',real_approvals_enabled:false,legacy_enforcement:false,totp_enrolled:true,aal2:true,fresh_totp:true},
  user:{factors:[{id,status:'verified',factor_type:'totp'}]},challenge:{id},verify:{access_token:'local.'+btoa(JSON.stringify({exp:Math.floor(Date.now()/1000)+3600}))+'.test'},
  gw_owner_session_touch:{unlocked:true},gw_erp_workspace_read:{data:[]},
  gw_ops390:{people:[],jobs:[],rules:[]},
  gw_auto350:{test_only:true,rules:[],items:[],templates:[],history:[],switch:{stopped:false},scheduler:true},
  gw_owner_actions_unlock:{unlocked:true},gw_cockpit:{hub:{cases:[]},members:[],tasks:[],records:[],offers:[],partners:[]}}
  return new Response(JSON.stringify(mock[key]||{}))
  }
  profile={owner:true};token='local-only';ownerSessionReady=false
  await render()
 }""")
 assert not p.locator('#gw-sidebar,#board140,#auto350,#ops390,[data-center390],[data-open350]').count()
 p.locator('[data-form=owner_mfa_verify] [name=code]').fill('123456')
 p.locator('[data-form=owner_mfa_verify] button').first.click()
 p.locator('#board140 h1').wait_for()
confirm_owner()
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
# Workflow bookmark and navigation. All network responses are local.
def check_workflows():
 p.locator('#auto350 [data-wid="home"][aria-current="page"]').wait_for()
 assert p.locator('#auto350').count()==1
 p.locator('#auto350 [data-wf=exit]').click()
 p.locator('#auto350').wait_for(state='detached')
p.goto('http://localhost/workflows.html')
confirm_owner()
check_workflows()
ev('()=>gwSidebarSync()')
assert not p.locator('#auto350').count()
for w,h in [(1366,720),(1024,650),(768,780),(390,760),(320,620)]:
 p.set_viewport_size(dict(width=w,height=h))
 top=p.locator('#board140 .b140-top [data-open350]')
 assert top.evaluate("""e=>{const b=e.getBoundingClientRect(),r=e.nextElementSibling.getBoundingClientRect()
 return b.right<=innerWidth+1&&b.top>=0&&b.bottom<=innerHeight&&(b.right<r.left||b.bottom<r.top)}"""),w
 top.click()
 check_workflows()
 if w<=760:
  menu=p.locator('[data-g90-bar] button').first
  assert menu.bounding_box()['height']>=44
  menu.tap()
 link=p.locator('#gw-sidebar .gw-side-list > [data-open350]')
 assert link.evaluate("""e=>{const b=e.getBoundingClientRect(),r=e.parentElement.getBoundingClientRect()
 return b.top>=r.top&&b.bottom<=r.bottom&&b.left>=0&&b.right<=innerWidth+1}"""),w
 link.tap()
 check_workflows()
 assert not ev('gwSidebarMobileOpen')
p.set_viewport_size(dict(width=1366,height=720))
for term in ('Workflow','Workflows','Workflow-Zentrale','Automatisierung'):
 p.locator('summary[title="Apps suchen"]').click()
 search=p.locator('#gw-sidebar details[open] .f120-panel input')
 search.fill(term)
 assert p.locator('#gw-sidebar details[open] [data-open350]').count()==1
 search.press('Enter')
 check_workflows()
ev("""async()=>{erpOpenApp('erp_home');await render()}""")
p.locator('.g90-heading [data-open350]').click()
check_workflows()
p.locator('[data-form=erp_app_search] input').fill('Workflow')
p.locator('[data-form=erp_app_search] input').press('Enter')
p.locator('#app [data-open350]').first.click()
check_workflows()
assert 'Keine passende App' not in p.locator('#app').inner_text()
assert ev("""async()=>{erpSearchQuery='Workflows';const html=await erpSearchPanel();return html.includes('data-open350')&&!html.includes('Keine passenden Treffer')}""")
p.goto('http://localhost/pruefzentrale.html')
confirm_owner()
p.locator('#ops390 main [data-do390=app]').wait_for()
p.locator('#ops390 [data-do390=exit]').click()
p.goto('http://localhost/workflows.html')
ev("""()=>{profile={owner:false,staff_role:'staff'};token='local-only';view='staff';gwSidebarSync();start350()}""")
p.locator('summary[title="Apps suchen"]').click()
p.locator('#gw-sidebar details[open] .f120-panel input').fill('Workflow')
assert not p.locator('#auto350,#ops390,[data-center390]:not([data-center390=inbox]),[data-open350],[data-launch350]').count()
assert p.locator('#gw-sidebar [data-center390=inbox]').count()>=1
assert not errors,errors
print('PASS R350 · protected bookmark, sidebar, dashboard, app and global search, five sizes, staff isolation')
print('PASS · login, owner confirmation, twelve areas and five utilities, eight views, owner navigation')
b.close();pw.stop()
