"""Public routes, offsite traffic blocked. Validate every generated alias and existing form keys."""
import re
from pathlib import Path
exec(Path('integration/entry140.test.py').read_text().split('assert not p.locator("#gw-sidebar")')[0])
html=(root/'index.html').read_text()
assert 'R670-ONLINE' in html
aliases=[f for f in root.glob('*.html') if not f.name.startswith('test-') and (f.name.startswith('erp-') or f.name.endswith('-online.html') or f.name in ['erp.html','kunden.html','auftraege.html','vertrieb.html','regelwerk.html','postfach.html','live.html','finanzcenter.html','vergabe.html','dokumente.html','fachbetriebe.html','personalplanung.html','prozessfristen.html','zentrale.html','pruefzentrale.html','workflows.html','index.html','marketplace-staging.html'])]
for f in aliases:assert f.read_text()==html,f
script=(root/'marketplace-staging.js').read_text()
assert (root/re.search('src="(marketplace-staging-[a-f0-9]{16}.js)"',html)[1]).read_text()==script
assert (root/re.search('href="(workspace-[a-f0-9]{16}.css)"',html)[1]).stat().st_size>10000
# Check all assembled user-facing release labels against the HTML declaration.
release=re.search(r'name="gw-release" content="[^"]*-(R[0-9]+)-ONLINE-',html)[1]
labels=re.findall(r'(?<![A-Za-z0-9])R[0-9]{3}(?= · (?:GESCHÜTZTER TESTBETRIEB|TESTBETRIEB|INTERNER TEST|\$\{step)|</small>|</span>| &nbsp; · &nbsp; TESTBETRIEB|</b>)',script)
assert labels.count(release)>=12 and not set(labels).intersection({'R650','R656','R660'}),labels
for key in ['form','action']:
 names=set(re.findall(r'data-'+key+'="([a-zA-Z0-9_:-]+)"',script))
 for name in names:
  stripped=script.replace('data-'+key+'="'+name+'"','')
  if name.startswith('ops:'):
   assert "action.startsWith('ops:')" in stripped
   name=name[4:]
  assert re.search("""['"]"""+re.escape(name)+"""['"]""",stripped),name
 print('Static references',key,len(names))
print('Same version',len(aliases),'entry files',flush=True)
for path in ['r670-online','r660-online','r656-online','r650-online','vertrieb','regelwerk','r640-online','r620-online','erp']:
 p.goto('http://localhost/'+path+'.html')
 assert p.locator('[data-form=login] button').inner_text()=='Anmelden'
 assert not p.locator('#gw-sidebar,#board140,#studio600').count()
 assert p.evaluate("()=>[...document.styleSheets].some(x=>x.href?.includes('workspace-')&&x.cssRules.length>10)")
p.locator('[data-form=login] button').click()
assert ev("()=>document.activeElement.name==='email'")
ev("""()=>{window.calls=0;window.fetch=async()=>{calls++;return new Response('{}',{status:400})}}""")
p.locator('[name=email]').fill('invalid')
p.locator('[name=password]').fill('fictional')
p.locator('[data-form=login] button').click()
assert ev("()=>!calls")
p.locator('[name=email]').fill('test@example.invalid')
p.locator('[data-form=login] button').click()
p.wait_for_function('()=>calls>0&&!busy')
assert not p.locator('#gw-sidebar,#board140').count()
p.goto('http://localhost/')
pages=ev("()=>[...new Set([...document.querySelectorAll('[data-page]')].map(e=>e.dataset.page))]")
for name in pages:
 if name=='home':continue
 ev("k=>document.querySelector('[data-page='+k+']').click()",name)
 p.wait_for_function('()=>!busy')
 assert ev("()=>document.querySelector('#app').textContent.trim().length>20"),name
 for w in [320,390,768,1024,1440]:
  p.set_viewport_size(dict(width=w,height=810))
  assert ev('()=>document.documentElement.scrollWidth<=innerWidth+2'),(name,w)
 p.wait_for_timeout(65)
 ev("()=>document.querySelector('[data-action=nav][data-id=home]').click()")
 p.wait_for_function("()=>!busy&&document.querySelector('#quickstart')")
for key in ev("()=>oldTrades()"):
 ev("k=>[...document.querySelectorAll('[data-trade]')].find(x=>x.dataset.trade===k).click()",key)
 p.wait_for_function("()=>!busy&&document.querySelector('#intake530')")
 assert p.locator('#intake530 [name=trade]').input_value()==key
 ev("()=>document.querySelector('[data-action=nav][data-id=home]').click()")
 p.wait_for_function("()=>!busy&&document.querySelector('#quickstart')")
assert not errors,errors
print('PASS public pages',len(pages),'trade shortcuts 18, nine login gates and invalid login')
b.close();pw.stop()
