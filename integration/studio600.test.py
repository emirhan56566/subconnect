"""Hosted UI with simulated identities and an isolated PostgreSQL instance."""
from pathlib import Path
import subprocess,json
src=Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0]
exec(src.replace("('erp.html',","('vergabe.html','dokumente.html','r600-online.html','erp.html',").replace("#gw-sidebar,#board140","#studio600,[data-start600],#gw-sidebar,#board140"))
db=subprocess.Popen(['node','integration/studio600.test.mjs','--browser-fixture'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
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
 if(!url.endsWith('gw_studio600')&&!url.endsWith('gw_control620'))return upstream(url,opt)
 if(window.empty600)return new Response(JSON.stringify({jobs:[],rows:[],people:[],tasks:[],owner:true,today:'2026-12-29'}))
 const res=await bridge600({...JSON.parse(opt.body),staff:!!profile.staff_role})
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
p.locator('[data-start600=docs]').first.click()
ready()
widths()
click('new')
buf=BytesIO()
c=Canvas(buf)
c.drawString(48,720,'Angebot ANF-123 Musterfirma Elektroarbeiten')
c.drawString(48,670,'Kabel verlegen 20 m')
c.showPage();c.save()
fld('file').set_input_files(dict(name='Probe.pdf',mimeType='application/pdf',buffer=buf.getvalue()))
click('ocr')
assert fld('category').input_value()=='Angebot' and fld('job').input_value()
click('save')
click('preview')
assert loc('#image600').is_visible()
fld('body').fill('Neuer Inhalt')
click('save')
click('diff')
assert 'Elektroarbeiten' in loc('#diff600').inner_text()
for k in ['submit','approve']:
 fld('reason').fill('Kontrolliert')
 click(k)
click('back')
fld('q').fill('Elektroarbeiten')
click('search')
assert loc('[data-do600=open]').count()==1
click('tab','templates')
click('new')
fld('title').fill('Vorlage')
fld('body').fill('Ort {{Ort}} · {{Projekt}} · {{Datum}}')
click('save')
for k in ['submit','approve']:
 fld('reason').fill('Kontrolliert')
 click(k)
click('use')
assert 'Bonn' in fld('body').input_value()
click('tab','lv')
click('suggest')
assert loc('[name=bidder]:enabled').count()==1 and loc('[name=bidder]:disabled').count()==1
click('source')
assert fld('name0').input_value()=='Kabel'
fld('oz0').fill('02.001')
fld('price0').fill('3,50')
fld('phase').select_option('84')
xml=download('xml')
assert b'<UP>3.50</UP>' in xml
fld('gaeb').set_input_files(dict(name='Test.x84',mimeType='text/xml',buffer=xml))
click('import')
assert fld('price0').input_value()=='3.50'
click('save')
widths()
assert ev("""()=>{
 const lines=[{id:'p1',name:'Montage A & B',qty:'2',unit:'m',oz:'01.02.03',long:'Langtext',price:'12.75'}]
 for(const k of ['81','82','83','84']){
 const x=parse600(xml600(lines,'LV',k))[0]
 if(x.name!==lines[0].name||x.oz!==lines[0].oz||x.long!=='Langtext')return false
 }
 const a={region:'Ort',trade:'Test',id:'a',created:'2026-03-01',lines}
 const b={...a,id:'b',created:'2026-01-01',bids:[1,2,3].map(n=>({partner:n,valid:'2026-04-01',answered:'2026-02-01',cleared:true,state:'Angebot',prices:[100*n],total:200*n}))}
 if(region600(a,lines[0],[b]).median!==200)return false
 b.bids.pop()
 if(region600(a,lines[0],[b,b]).median!==null)return false
 try{parse600(xml600(lines,'LV','84'),[{...lines[0],qty:'3'}]);return false}catch{return true}
}""")
click('tab','lots')
widths()
for k in ['shortlist','matrix','recommend','award']:
 for x in loc('[name^=m]').all():x.fill('8')
 fld('note').fill('Testwert')
 click(k)
assert 'Abgeschlossen' in loc('.work600').inner_text()
assert download('record').startswith(b'%PDF')
z=ZipFile(BytesIO(download('zip')))
assert z.testzip()==None
assert [z.read(n) for n in z.namelist() if n.startswith('Originale/')]==[buf.getvalue()]
assert len(json.loads(z.read('Akte.json'))['documents'])==6
assert download('pdf').startswith(b'%PDF')
click('tab','docs')
click('new')
import base64
png=ev("""()=>{const c=document.createElement('canvas');c.width=1400;c.height=340;const g=c.getContext('2d');g.fillStyle='white';g.fillRect(0,0,c.width,c.height);g.fillStyle='black';g.font='72px sans-serif';g.fillText('ANGEBOT DACHDECKER',65,180);return c.toDataURL().split(',')[1]}""")
fld('file').set_input_files(dict(name='Scan.png',mimeType='image/png',buffer=base64.b64decode(png)))
click('ocr')
assert 'ANGEBOT' in fld('body').input_value().upper() and fld('category').input_value()=='Angebot'
fld('job').select_option(index=1)
click('save')
click('back')
fld('q').fill('dachdecker')
click('search')
assert loc('[data-do600=open]').count()==1
ev("()=>{token='';profile=null;gwSidebarSync()}")
p.locator('#studio600').wait_for(state='detached')
assert not errors,errors
db.terminate()
b.close();pw.stop()
print('PASS R600 · routes, document, revisions, template, LV, GAEB, regional threshold, ranking, exports, logout, six widths')
