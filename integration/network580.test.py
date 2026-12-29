"""Hosted UI with simulated identities and an isolated PostgreSQL instance."""
from pathlib import Path
import subprocess,json
src=Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0]
exec(src.replace("('erp.html',","('fachbetriebe.html','personalplanung.html','r580-online.html','erp.html',").replace("#gw-sidebar,#board140","#network580,[data-network580],#gw-sidebar,#board140"))
db=subprocess.Popen(['node','integration/network580.test.mjs','--browser-fixture'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
def bridge(data):
 db.stdin.write(json.dumps(data)+'\n');db.stdin.flush()
 ans=json.loads(db.stdout.readline())
 if 'error' in ans: print(ans['error'])
 return ans
p.expose_function('bridge580',bridge)
p.on('dialog',lambda d:d.accept())
p.set_default_timeout(12000)
ev("""()=>{
 const upstream=window.fetch
 window.fetch=async (url,opt)=>{
 if(!url.endsWith('gw_network580'))return upstream(url,opt)
 if(window.empty580)return new Response(JSON.stringify({jobs:[],rows:[],people:[],tasks:[],owner:true,today:'2026-12-29'}))
 const res=await bridge580({...JSON.parse(opt.body),staff:!!profile.staff_role})
 return new Response(JSON.stringify(res.error?{message:res.error}:res),{status:res.error?400:200})
 }
}""")
def loc(s):return p.locator('#network580 '+s)
def ready():
 p.wait_for_function("()=>document.querySelector('#network580')&&!document.querySelector('#network580[aria-busy]')")
def click(k):
 loc('[data-do580="'+k+'"]').first.click()
 if k!='close':ready()
def field(k):return loc('[name="'+k+'"]')
def widths():
 for w in (320,375,430,768,1024,1440):
  p.set_viewport_size(dict(width=w,height=880))
  assert ev("""()=>[...document.querySelectorAll('#network580,#network580 main,#network580 article,#network580 .layout580,#network580 button:not(.pin580)')].filter(e=>e.clientWidth).every(e=>e.scrollWidth<=e.clientWidth+2)"""),w
job='20000000-0000-4000-8000-000000000002'
ev("()=>{window.empty580=true;start580='firms';landing580()}")
ready()
assert 'Keine Treffer' in loc('main').inner_text()
click('switch')
assert 'Keine Mitarbeiterakte' in loc('main').inner_text()
click('close')
ev("()=>{window.empty580=false}")
p.locator('#board140 [data-network580=firms]').click()
ready()
assert loc('.list580 [data-do580=firm]').count()==2,errors
field('job').select_option(job)
loc('summary').filter(has_text='Gewerke & Einsatzradius').click()
field('skills').fill('Schaltschrankbau')
field('lat').fill('50.4')
field('lon').fill('7.49')
loc('[data-edit580=special] button').click()
ready()
assert '1 Empfehlung' in loc('main').inner_text(),loc('output').inner_text()
assert loc('button.pin580.ok').count()==1
field('filter').select_option('fit')
assert loc('.list580 [data-do580=firm]').count()==1
click('history')
assert 'Muster LV' in loc('#file580').inner_text()
widths()
assert ev("""()=>{
 const base={verified:true,valid:'2031-01-01',lat:50,lon:7,km:50,trade:'Elektro',slots:2,skills:'PV'}
 const run=(x={})=>match580({...base,...x},{lat:50.1,lon:7},'Elektro','2030-01-01','PV')
 return run().eligible&&run().onTime===null&&
 [{blocked:true},{held:true},{lat:null},{km:1},{slots:0},{skills:''},{verified:false},{entries:[{kind:'capacity',data:{day:'2030-01-01',slots:0}}]},
 {certs:[{status:'verified',expires_on:'2029-12-31'}]},{certs:[{status:'withdrawn'}]}].every(x=>!run(x).eligible)
}""")
click('switch')
assert 'Einsatzleitung' in loc('main').inner_text()
field('auditJob').select_option(job)
click('audit')
assert loc('.rights580>div').count()==35,loc('output').inner_text()
loc('summary').filter(has_text='Planaufgabe verteilen').click()
field('step').select_option('4')
field('title').fill('Kontakt prüfen')
loc('[data-edit580=plan] button').click()
ready()
assert loc('.task580').count()==1,loc('output').inner_text()
widths()
click('close')
ev("""()=>{profile={owner:false,staff_role:'coordinator'};token='local-only';view='staff';gwSidebarSync();open580('mine')}""")
ready()
assert not loc('[data-do580=switch],[data-do580=audit],[data-edit580=plan]').count()
assert 'Team B' not in loc('main').inner_text()
assert 'Kontakt prüfen' in loc('main').inner_text()
click('complete')
assert 'Erledigt' in loc('.task580').inner_text()
widths()
ev("()=>{token='';profile=null;gwSidebarSync()}")
p.locator('#network580').wait_for(state='detached')
assert not errors,errors
db.terminate()
b.close();pw.stop()
print('PASS R580 · login, profiles, map, filters, timeline, ranking, rights, plan, staff, completion, logout, six widths')
