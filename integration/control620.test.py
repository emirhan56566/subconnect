"""Hosted UI with simulated identities and an isolated PostgreSQL instance."""
from pathlib import Path
import subprocess,json
src=Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0]
exec(src.replace("('erp.html',","('finanzcenter.html','postfach.html','r620-online.html','erp.html',").replace("#gw-sidebar,#board140","#studio600,[data-start600],#gw-sidebar,#board140"))
db=subprocess.Popen(['node','integration/control620.test.mjs','--browser-fixture'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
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
 const firm={id:'f',partner:'f',name:'Testbetrieb',lat:50,lon:7,km:50,verified:true,account:true,trade:'Elektro',slots:2,valid:'2099-12-31'}
 if(url.endsWith('gw_network580'))return new Response(JSON.stringify({jobs:[{id:document.querySelector('#studio600 [name=job]').value,lat:50,lon:7}],rows:[firm,{...firm,id:'z',blocked:true}]}))
 if(url.endsWith('gw_tender55'))return new Response(JSON.stringify({partners:[firm]}))
 if(!['gw_studio600','gw_control620','gw_hub480'].some(n=>url.endsWith(n)))return upstream(url,opt)
 if(window.empty600)return new Response(JSON.stringify({jobs:[],rows:[],people:[],tasks:[],owner:true,today:'2026-12-29'}))
 const res=await bridge600({name:url.split('/').pop(),...JSON.parse(opt.body),staff:!!profile.staff_role})
 return new Response(JSON.stringify(res.error?{message:res.error}:res),{status:res.error?400:200})
 }
}""")
def loc(s):return p.locator('#studio600 '+s)
def ready():
 p.wait_for_function("()=>document.querySelector('#studio600')&&!document.querySelector('#studio600[aria-busy]')")
from reportlab.pdfgen.canvas import Canvas
from io import BytesIO
from zipfile import ZipFile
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
p.locator('[data-start600=finance]').first.click()
ready()
widths()
assert 'GW-123' in loc('.work600').inner_text()
assert b'GW-123' in download('c-csv')
click('c-detail')
fld('memo').fill('Kontrolle heute')
fld('flag').select_option('Wichtig')
click('c-track')
assert 'Kontrolle heute' in loc('.work600').inner_text()
click('c-compose')
click('c-preview')
assert '297,50' in loc('#preview620').inner_text()
click('c-draft')
widths()
assert 'Entwurf' in loc('.work600').inner_text()
click('tab','finance')
csv=b'ID;Datum;Betrag;Verwendungszweck\nTEST-001;2025-01-03;297,50;GW-123\nTEST-002;2025-01-03;1,20;Unbekannt\n'
def bank():
 fld('bankFile').set_input_files(dict(name='Test.csv',mimeType='text/csv',buffer=csv))
 click('c-import')
bank()
assert fld('match').count()==1
fld('match').check()
click('c-batch')
assert 'Bezahlt' in loc('.work600').inner_text()
bank()
assert fld('match').count()==0 and 'Bereits verbucht' in loc('#matches620').inner_text()
click('tab','mail')
widths()
fld('cq').fill('Bitte Termin')
click('c-filter')
click('c-detail')
click('c-compose')
assert 'Terminvorschlag' in fld('text').input_value()
click('c-draft')
for step in ['Intern geprüft','Testversand','Testzustellung']:
 fld('proof').fill('Testlauf')
 click('c-state',step)
assert 'Testzustellung' in loc('.work600').inner_text()
archive=json.loads(ZipFile(BytesIO(download('zip'))).read('Akte.json'))
assert archive['Poststatus'][-1]['state']=='Testzustellung'
assert archive['Finanzverlauf'][-1]['op']=='pay'
assert download('c-print').startswith(b'%PDF')
click('c-list')
eml=b'From: Test <test@example.org>\r\nMessage-ID: <local@test.example.org>\r\nSubject: ANF-123 Terminfrage\r\nContent-Type: text/plain; charset=UTF-8\r\n\r\nTermin bitte nennen.'
fld('emlFile').set_input_files(dict(name='post.eml',mimeType='message/rfc822',buffer=eml))
click('c-read')
click('c-receive')
assert 'Termin bitte nennen' in loc('.work600').inner_text()
ev("()=>{token='';profile=null;gwSidebarSync()}")
p.locator('#studio600').wait_for(state='detached')
assert not errors,errors
db.terminate()
b.close();pw.stop()
print('PASS R620 · routes, rights, six widths, ledger, tracking, invoice draft, bank match, replay, inbox, reply, status, PDF, EML, logout')
