"""Hosted UI with simulated identities and an isolated PostgreSQL instance."""
from pathlib import Path
import subprocess,json
src=Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0]
exec(src.replace("('erp.html',","('vertrieb.html','regelwerk.html','r640-online.html','erp.html',").replace("#gw-sidebar,#board140","#studio600,[data-start600],#gw-sidebar,#board140"))
db=subprocess.Popen(['node','integration/growth640.test.mjs','--browser-fixture'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
def bridge(data):
 db.stdin.write(json.dumps(data)+'\n');db.stdin.flush()
 ans=json.loads(db.stdout.readline())
 if 'error' in ans: print(ans['error'])
 return ans
p.expose_function('bridge600',bridge)
p.on('dialog',lambda d:d.accept())
p.set_default_timeout(65000)
ev("""()=>{
 const upstream=window.fetch
 window.fetch=async (url,opt)=>{
 if(!['gw_studio600','gw_growth640'].some(n=>url.endsWith(n)))return upstream(url,opt)
 const res=await bridge600({name:url.split('/').pop(),...JSON.parse(opt.body),staff:!!profile.staff_role})
 return new Response(JSON.stringify(res.error?{message:res.error}:res),{status:res.error?400:200})
 }
}""")
def loc(s):return p.locator('#studio600 '+s)
def ready():
 p.wait_for_function("()=>document.querySelector('#studio600')&&!document.querySelector('#studio600[aria-busy]')")
def click(k,v=None):
 s='[data-do600="'+k+'"]'+('[data-v="'+v+'"]' if v!=None else '')
 loc(s).first.click(timeout=6500)
 ready()
 print(k,loc('[role=status]').inner_text(),flush=True)
def fld(k):return loc('[name="'+k+'"]')
def widths():
 for w in [320,375,430,768,1024,1366]:
  p.set_viewport_size(dict(width=w,height=900))
  assert ev("()=>{const d=document.querySelector('#studio600');return d.scrollWidth<=d.clientWidth+2}"),w
def download(k):
 with p.expect_download(timeout=25000) as item: click(k)
 return Path(item.value.path()).read_bytes()
p.locator('[data-start600=sales]').first.click()
ready()
widths()
assert 'Musterakte' in loc('.lanes640').inner_text()
click('g-page','ads')
click('g-campaign')
fld('title640').fill('Testkampagne')
click('g-saveAd')
fld('budget640').fill('400')
fld('part0').fill('320')
click('g-budget')
fld('cost640').fill('25,40')
fld('bill640').fill('BELEG-01')
click('g-cost')
assert '25,40' in loc('.work600').inner_text()
click('g-page','pipeline')
click('g-lead','')
fld('title640').fill('Anfrage zur Renovierung')
fld('email640').fill('lead@example.org')
fld('stage640').select_option('Verloren')
fld('loss640').fill('Termin unpassend')
fld('recover640').select_option('Hoch')
fld('ad640').select_option(index=1)
click('g-saveLead')
assert 'Renovierung' in loc('.lanes640').inner_text()
assert b'Renovierung' in download('g-csv')
click('g-page','review')
widths()
assert 'Termin unpassend' in loc('.work600').inner_text()
assert 'Basis fehlt' in loc('.work600').inner_text()
assert b'25,40' in download('g-report')
click('g-recover')
assert fld('email640').input_value()=='lead@example.org'
fld('stage640').select_option('Rückgewinnung')
from datetime import date,timedelta
fld('follow640').fill(str(date.today()+timedelta(days=10)))
click('g-saveLead')
assert 'Rückgewinnung · 1' in loc('.lanes640').inner_text()
click('tab','rules')
click('g-preset','task')
click('g-group')
click('g-term','2')
fld('key2-1').select_option('region')
fld('value2-1').fill('Bonn')
fld('mode2').select_option('any')
widths()
click('g-simulate')
assert '1 Treffer' in loc('#simulation640').inner_text()
fld('rule640').fill('Zweiter Versuch')
click('g-enable')
assert 'neu simulieren' in loc('[role=status]').inner_text()
click('g-simulate')
click('g-enable')
click('g-run')
assert '1 ausgeführt' in loc('[role=status]').inner_text()
click('g-run')
assert '0 ausgeführt' in loc('[role=status]').inner_text()
widths()
fld('memo0').fill('Geprüft')
click('g-resolve')
click('g-page','log')
events=json.loads(download('g-logFile'))
assert sum(x['event']=='applied' for x in events)==1
assert ev("""()=>{
 const b={ads:[{id:'a'}],config:[],budgets:{'2027-01':{budget:10000,reserve:0,parts:{a:10000}}},costs:[{date:'2026-12-01',ad:'a',amount:200}]}
 const leads=Array.from({length:20},(_,i)=>({phase:i<4?'Gewonnen':'Verloren',info:{ad:'a',date:'2026-12-01'}}))
 const r=()=>report640({board:b,day:'2027-01-02',leads},'2027-01').rows[0]
 if(r().forecast.count!==10||r().forecast.wins!==2)return false
 leads.pop()
 return r().forecast===null
}""")
ev("()=>{token='';profile=null;gwSidebarSync()}")
p.locator('#studio600').wait_for(state='detached')
assert not errors,errors
db.terminate()
b.close();pw.stop()
print('PASS R640 · six widths, campaigns, costs, winback, forecast threshold, nested logic, stale activation, rerun, audit export, logout')
