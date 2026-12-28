"""Local verification with disposable PostgreSQL, Chromium, PyMuPDF and zxing-cpp."""
from pathlib import Path
import base64, json, subprocess, fitz, zxingcpp
from PIL import Image
db=subprocess.Popen(['node','integration/vault430.test.mjs','--browser'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
try:
 data=json.loads(db.stdout.readline())
 original=base64.b64decode(data.pop('original'))
 pdf=fitz.open(stream=original,filetype='pdf')
 words=' '.join(page.get_text() for page in pdf)
 assert 'Yılmaz' in words and 'Straße' in words and '250,00' in words,words
 pix=pdf[-1].get_pixmap(matrix=fitz.Matrix(4,4))
 link=zxingcpp.read_barcode(Image.frombytes('RGB',(pix.width,pix.height),pix.samples))
 assert link and link.text=='https://gewerkora.com/erp.html#beleg='+data['fresh']['id'],link
 del link
 print('PASS readable original, Turkish and German text, actual QR decoded',flush=True)
 exec(Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0])
 def bridge(v):
  db.stdin.write(json.dumps(v)+'\n');db.stdin.flush()
  ans=json.loads(db.stdout.readline())
  assert 'err' not in ans,ans
  return ans
 p.expose_function('archiveFixture',bridge)
 p.set_default_timeout(12000)
 p.on('dialog',lambda dialog:dialog.accept())
 ev("""([data,pdf])=>{
  ownerSessionCheck=async()=>{}
  window.fixture430=data
  const native=window.fetch
  window.fetch=async (url,o)=>{
   if(typeof url!=='string')return native(url,o)
   if(url.includes('/functions/v1/gw-vault430?')){
    const bytes=Uint8Array.from(atob(pdf),c=>c.charCodeAt(0))
    return new Response(bytes,{headers:{'x-gw-digest':await gwFileHash(bytes)}})
   }
   if(url.endsWith('gw_vault430'))return new Response(JSON.stringify(await archiveFixture(JSON.parse(o.body))))
   if(url.endsWith('gw_finance100')){const v=JSON.parse(o.body);return new Response(JSON.stringify(await archiveFixture({task:'bill',op:v.op,p:{id:v.b}})))}
   return native(url,o)
  }
 }""",[data,base64.b64encode(original).decode()])
 def node(q):return p.locator('#vault430 '+q)
 def act(k):node('[data-a430="'+k+'"]').first.click();wait()
 def wait():
  p.locator('#vault430:not([aria-busy])').wait_for()
  assert not node('.bad430').count(),node('output').inner_text()
 def check(label):
  for w in [1440,1024,768,390,320]:
   p.set_viewport_size(dict(width=w,height=835))
   warning=ev("""()=>{const x=document.querySelector('#vault430'),els=[...x.querySelectorAll('button,select,input')].filter(b=>b.offsetWidth),r=els.map(b=>b.getBoundingClientRect()),out=[]
   if(x.scrollWidth>x.clientWidth+1)out.push([x.scrollWidth,x.clientWidth])
   r.forEach((a,i)=>r.forEach((b,j)=>{if(j>i&&!(a.right<=b.left+1||b.right<=a.left+1||a.bottom<=b.top+1||b.bottom<=a.top+1))out.push([els[i].textContent,els[j].textContent,a.top,b.top,x.scrollTop])}))
   return out}""")
   assert not warning,(label,w,warning[:5])
  p.set_viewport_size(dict(width=1366,height=920))
 p.locator('[data-gw-group="Finanzwesen"] summary').hover()
 p.locator('[data-gw-group="Finanzwesen"] [data-archive430]').click();wait()
 check('archive')
 assert node('article').count()==7
 node('[name=kind430]').select_option('cancelled')
 assert node('article').count()==2
 node('[name=q430]').fill(data['fresh']['num'])
 assert node('article').count()==1
 act('detail');check('detail')
 assert 'Diese Rechnung wurde storniert' in node('main').inner_text()
 assert data['reverse']['title'] in node('main').inner_text()
 assert node('[data-qr430] svg').count()==1
 with p.expect_download() as dl:act('download')
 assert dl.value.path().read_bytes()==original
 node('summary').click()
 check('open policy')
 node('[name=note]').fill('Aufbewahrung prüfen')
 node('form button').click();wait()
 for k in ('add','backup','log','capacity'):
  act(k);check(k)
 node('[name=budget430]').fill('1')
 act('docs');act('reset')
 node('[data-a430=close]').click()
 ev("()=>{location.hash='beleg='+fixture430.fresh.id;landing430()}")
 wait()
 assert 'Diese Rechnung wurde storniert' in node('main').inner_text()
 node('[data-a430=bill]').first.click()
 p.locator('#finance100 [data-chain430] p').first.wait_for()
 assert p.locator('#finance100 [data-head]').count()==0
 assert p.locator('#finance100 [data-f100=receipt]').count()>0
 with p.expect_download() as dl:p.locator('#finance100 [data-f100=pdf]').click()
 assert dl.value.path().read_bytes()==original
 assert ev("""async()=>{const d=fixture430.doc;const file=await f100PDF(d,null,null);return file.size>5000&&file.size<90000}""")
 assert ev("""async()=>{const c=document.createElement('canvas');c.width=2500;c.height=1800;const g=c.getContext('2d');g.fillStyle='green';g.fillRect(0,0,c.width,c.height);const f=await new Promise(ok=>c.toBlob(ok,'image/png'));const x=await photo430(f);return x.size<=f.size}""")
 assert not errors,errors
 print('PASS archive, filters, QR deep link, policy, history, original PDF, 7 views × 5 widths, draft and photo',flush=True)
 b.close();pw.stop()
finally:
 db.terminate();db.wait()
