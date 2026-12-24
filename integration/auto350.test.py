"""Authenticated local ERP in Chromium, workflow RPCs backed by isolated PGlite. No remote writes."""
from pathlib import Path
import json,subprocess
exec(Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0])
db=subprocess.Popen(['node','integration/auto350.test.mjs','--browser-fixture'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
def bridge(data):
 db.stdin.write(json.dumps(data)+'\n')
 db.stdin.flush()
 return json.loads(db.stdout.readline())
p.expose_function('bridge350',bridge)
p.on('dialog',lambda dialog:dialog.accept('Testlauf') if dialog.type=='prompt' else dialog.accept())
p.set_default_timeout(12000)
ev("""()=>{
 ownerSessionCheck=async()=>{}
 window.fetch=async (url,o)=>{
 if(!url.endsWith('gw_auto350'))throw Error('unexpected network request')
 const value=await window.bridge350(JSON.parse(o.body))
 return new Response(JSON.stringify(value.ok?value.result:{message:value.message}),{status:value.ok?200:400})
 }
}""")
def wf(k,key=None):
 s='#auto350 [data-wf="'+k+'"]'
 if key!=None:s+='[data-wid="'+str(key)+'"]'
 p.locator(s).first.click()
 wait()
def wait():
 p.locator('#auto350:not([aria-busy])').wait_for()
def tab(k):wf('page',k)
def check_layout(page):
 for w in [320,390,768,1024,1440]:
  p.set_viewport_size(dict(width=w,height=810))
  result=ev("""()=>{const el=document.querySelector('#auto350'),r=Array.from(el.querySelectorAll('button,input,select,textarea')).filter(b=>b.offsetWidth).map(b=>b.getBoundingClientRect());return [el.scrollWidth-el.clientWidth,r.every((a,i)=>r.slice(i+1).every(b=>a.right<=b.left+1||b.right<=a.left+1||a.bottom<=b.top+1||b.bottom<=a.top+1))]}""")
  assert result[0]<=1 and result[1],(w,page,result)
try:
 p.locator('[data-gw-group="Automatisierung"] summary').hover()
 p.locator('[data-launch350="home"]').click()
 wait()
 wf('run')
 assert p.locator('#auto350 .signal350').count()>=5,p.locator('#auto350 output').inner_text()
 for k in ['home','inbox','rules','templates','edit','schedule','errors','log','archive']:
  tab(k)
  check_layout(k)
  if k=='inbox':
   ev("()=>document.querySelectorAll('#auto350 details').forEach(t=>t.open=true)")
   check_layout('expanded drafts')
 tab('templates')
 wf('create','reply')
 wf('preview')
 assert '1 jetzt fällig' in p.locator('#preview350').inner_text()
 p.locator('#auto350 [name=title]').fill('Eigene Wiedervorlage')
 p.locator('#auto350 [name=effect]').select_option('task')
 p.locator('#auto350 form button[type=submit]').click()
 wait()
 line=p.locator('#auto350 article').filter(has_text='Eigene Wiedervorlage')
 assert line.count()==1
 line.locator('[data-wf=toggle]').click()
 wait()
 tab('schedule')
 wf('run')
 assert '1 neu' in p.locator('#auto350 output').inner_text()
 wf('run')
 assert '0 neu' in p.locator('#auto350 output').inner_text()
 tab('inbox')
 lead=p.locator('#auto350 article').filter(has_text='Fachbetrieb nachverfolgen').first
 lead.locator('summary').click()
 lead.locator('textarea').fill('Neuer Text <b>mit Test</b>')
 lead.locator('form button').click()
 wait()
 assert 'Neuer Text <b>mit Test</b>' in lead.inner_text()
 lead.locator('[data-wf=approve]').click()
 wait()
 tab('archive')
 assert 'Intern geprüft' in p.locator('#auto350 main').inner_text()
 wf('power')
 assert 'Angehalten' in p.locator('#auto350 aside').first.inner_text()
 assert p.locator('#auto350 [data-wf=run]').count()==0
 wf('power')
 assert 'Zeitplan aktiv' in p.locator('#auto350 aside').first.inner_text()
 ev('()=>ownerClearSession()')
 assert p.locator('#auto350').count()==0
 ev('()=>start350()')
 assert p.locator('#auto350').count()==0
 assert not errors,errors
 print('PASS R350 · Chromium + PGlite · navigation, 9 × 5 layouts, preview, custom task, deduplication, draft, approval, stop, session')
finally:
 db.stdin.close()
 db.wait(timeout=10)
 b.close()
 pw.stop()
