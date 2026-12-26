"""Run after staging build. Uses a fresh local PGlite and generated sample files only."""
from pathlib import Path
import subprocess,json,base64,io
from reportlab.pdfgen.canvas import Canvas
exec(Path('integration/entry140.test.py').read_text().split("assert p.locator('#board140 nav button')")[0])
db=subprocess.Popen(['node','integration/ops390.test.mjs','--browser-fixture'],stdin=subprocess.PIPE,stdout=subprocess.PIPE,text=True)
def bridge(data):
 db.stdin.write(json.dumps(data)+'\n');db.stdin.flush()
 ans=json.loads(db.stdout.readline())
 if not ans['ok']:print(ans['message'])
 return ans
p.expose_function('bridge390',bridge)
p.on('dialog',lambda d:d.accept())
p.set_default_timeout(30000)
ev("""()=>{
 ownerSessionCheck=async()=>{}
 window.model={company:{},buyer:{name:'Beispiel',address:'Musterweg 1',code:'KD-01',email:'test@example.invalid'},project:'Testauftrag'}
 const native=window.fetch
 window.testEvents400=[]
 window.fetch=async(url,o)=>{
 if(typeof url==='string'&&url.includes('/functions/v1/gw-vault430?')){
  const bytes=new TextEncoder().encode('%PDF-1.4 test fixture')
  return new Response(bytes,{headers:{'x-gw-digest':await gwFileHash(bytes)}})
 }
 if(typeof url!=='string'||!url.includes('/rest/v1/rpc/'))return native(url,o)
 if(url.endsWith('gw_vault430')){
  const t=invoice400Test.bill
  return new Response(JSON.stringify({test_only:true,rows:[{kind:'invoice',id:'local',title:t.num,bill:t.id,mime:'application/pdf',digest:await gwFileHash(new TextEncoder().encode('%PDF-1.4 test fixture'))}],links:[]}))
 }
 const data=JSON.parse(o.body)
 if(url.endsWith('gw_output400')){
  testEvents400.push(data)
  return new Response(JSON.stringify({test_only:true,rows:[{job_id:data.p_job,title:'Auftragsbestätigung',body:'Leistung Nr. 500',revision:data.p_revision||'Direktausgabe',numbers:{order_number:'TEST'}}]}))
 }
 if(url.endsWith('gw_tender55')){
  testEvents400.push(data)
  return new Response(JSON.stringify({count:1}))
 }
 if(url.endsWith('gw_finance100')){
  testEvents400.push(data)
  return new Response(JSON.stringify(invoice400Test))
 }
 if(url.endsWith('gw_master190')){
  if(data.op==='save')model.company=data.p.data
  return new Response(JSON.stringify(data.op==='context'?model:data.op==='list'?{context:model,rows:[]}:{saved:true,code:'COMPANY'}))
 }
 if(!url.endsWith('gw_ops390'))throw Error('unexpected RPC')
 const r=await bridge390(data)
 return new Response(JSON.stringify(r.ok?r.result:{message:r.message}),{status:r.ok?200:400})
 }
}""")
def node(s):return p.locator('#ops390 '+s)
def wait():
 node('main').wait_for()
 p.locator('#ops390:not([aria-busy])').wait_for()
 assert not node('.bad390').count(),node('output').inner_text()
def click(k,v=None):
 node('[data-do390="'+k+'"]'+('' if v==None else '[data-val="'+v+'"]')).first.click()
 if k!='exit':wait()
def submit(op):
 node('[data-op="'+op+'"] button[type=submit]').click();wait()
def check(label):
 for w in [1440,1024,768,390,320]:
  p.set_viewport_size(dict(width=w,height=810))
  result=ev("""()=>{const el=document.querySelector('#ops390'),r=Array.from(el.querySelectorAll('button,input,select,textarea')).filter(b=>b.offsetWidth).map(b=>b.getBoundingClientRect());return [el.scrollWidth-el.clientWidth,!r.some((a,i)=>r.slice(i+1).some(b=>Math.min(a.right,b.right)-Math.max(a.left,b.left)>1&&Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top)>1))]}""")
  if not result[1]:
   print('overlap',w,ev("""()=>{let v=[...document.querySelectorAll('#ops390 button,#ops390 input,#ops390 select,#ops390 textarea')].filter(n=>n.offsetWidth);let r=v.map(b=>b.getBoundingClientRect());return r.flatMap((a,i)=>r.flatMap((b,j)=>j>i&&Math.min(a.right,b.right)-Math.max(a.left,b.left)>1&&Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top)>1?[[v[i].outerHTML.slice(0,90),v[j].outerHTML.slice(0,90),a.x,a.y,b.x,b.y]]:[]))}""")[:4])
  assert result[0]<=1 and result[1],(w,label,result)
 print('OK',label)
try:
 p.locator('#board140 [data-center390]').click();wait()
 node('form[data-op=rights] select').select_option(index=1);submit('rights')
 assert node('#rights390 .row390').count()==35
 assert 'Workflow-Zugriff aus' in node('main').inner_text()
 node('select[name=active]').select_option('yes');submit('permit');check('team')
 click('page','flows')
 opt=ev("""()=>[...document.querySelector('[name=selectRule]').options].find(o=>o.textContent.includes('Fachbetrieb nachverfolgen')).value""")
 node('[name=selectRule]').select_option(opt)
 node('[name=active]').select_option('yes')
 click('simulate')
 assert 'Team A' in node('#preview390').inner_text(),node('#preview390').inner_text()
 submit('route');check('flows')
 click('page','inbox');assert 'Team A' in node('main').inner_text();check('inbox')
 click('page','partners')
 node('[name=slots]').fill('5')
 node('[data-op=capacity] [name=note]').fill('Test')
 submit('capacity')
 assert '5 frei' in node('main').inner_text()
 check('partners')
 node('details').evaluate_all("ds=>ds.forEach(d=>d.open=true)")
 check('partners expanded')
 node('[name=find400]').fill('Firma A')
 assert node('[data-do390=firm400]').count()==1
 node('[name=filter400]').select_option('free')
 assert node('[data-do390=firm400]').count()==1
 register=node('form[data-op=partner400]')
 for key,value in [('name','Testwerk'),('trade','Dach'),('region','Bonn')]:
  register.locator('[name='+key+']').fill(value)
 register.locator('[name=rights]').check()
 submit('partner400')
 assert ev("()=>testEvents400[0].p_op==='import'&&testEvents400[0].p_data.rows[0].name==='Testwerk'")
 click('page','files')
 check('files')
 with p.expect_download(timeout=6000) as export:
  click('pdf400')
 assert export.value.path().read_bytes().startswith(b'%PDF')
 click('scan')
 out=io.BytesIO();pdf=Canvas(out);pdf.drawString(40,710,'ANGEBOT Musterbau 12345 Dachdecker 5000 Euro');pdf.save()
 def upload(filename,mime,buf):
  node('[name=upload390]').set_input_files({'name':filename,'mimeType':mime,'buffer':buf})
  wait()
 upload('test.pdf','application/pdf',out.getvalue())
 assert 'ANGEBOT' in node('textarea').input_value(),node('output').inner_text()
 assert node('[name=category]').input_value()=='Angebot'
 node('[name=job]').select_option(index=1);node('[name=checked]').check()
 check('scan');submit('scan')
 node('[name=q]').fill('Musterbau');submit('search')
 click('file');check('detail')
 click('revision')
 png=ev("""()=>{const c=document.createElement('canvas');c.width=1400;c.height=340;const g=c.getContext('2d');g.fillStyle='white';g.fillRect(0,0,c.width,c.height);g.fillStyle='black';g.font='72px sans-serif';g.fillText('ANGEBOT DACHDECKER',65,180);return c.toDataURL().split(',')[1]}""")
 upload('test.png','image/png',base64.b64decode(png))
 print('ocr',node('textarea').input_value()[:55])
 assert 'ANGEBOT' in node('textarea').input_value().upper()
 node('[name=checked]').check();submit('scan')
 node('[name=q]').fill('Dachdecker');submit('search');click('file')
 assert 'Vorversion' in node('main').inner_text()
 click('page','finance');check('finance');click('exit')
 ev("""async()=>await f100Show({job:'test',payer:'buyer',today:'2026-12-25',plan:50000,bill:{state:'draft',doc:{},paid:0,credit:0,gross:0},history:[]})""")
 def fld(s):return p.locator('#finance100 [data-field='+s+']').first
 fld('title').fill('Eigene Position')
 p.locator('#finance100 [data-m190=company]').click()
 p.locator('[data-demo390]').click()
 p.locator('#master190 button[type=submit]').click()
 p.locator('#master190').wait_for(state='detached')
 assert fld('title').input_value()=='Eigene Position'
 assert 'Musterbetrieb' in fld('issuer').input_value()
 assert fld('destination').input_value()=='Musterweg 1'
 assert fld('tax').input_value()=='19'
 ev("""async()=>{
  const j='20000000-0000-4000-8000-000000000002'
  const doc={issuer:'Musterbetrieb',customer:'Alt',date:'2026-12-26',due:'2027-01-02',destination:'Altweg',
   lines:[{title:'Leistung',price:'100',qty:'1',unit:'Stk',tax:'19'}]}
  window.invoice400Test={job:j,test_only:true,plan:11900,finished:true,eligible:true,bill:{id:123,job:j,num:'GW-TEST-400',layout400:1,doc,gross:11900,
   paid:11900,credit:0,state:'sent',delivery280:'delivered',due:doc.due},history:[{op:'submit',id:10,rev:1,at:'2026-12-26',payload:{doc}}]}
  await f100Show(invoice400Test)
 }""")
 assert not p.locator('#finance100 [data-head],#finance100 [data-f100=version],#finance100 [data-f100=save]').count()
 assert 'festgeschrieben' in p.locator('#finance100').inner_text()
 def download_invoice():
  with p.expect_download(timeout=6000) as down:
   p.locator('#finance100 [data-f100=pdf]').click()
  return down.value.path().read_bytes()
 original=download_invoice()
 ev("()=>{model.buyer.name='NEUER NAME';model.company.issuer='Neue Firma'}")
 assert original.startswith(b'%PDF') and original==download_invoice()
 assert ev("()=>testEvents400.filter(x=>x.op).every(x=>x.op==='read')")
 ev("""()=>{f100Close();const j=invoice400Test.job
  const article=document.createElement('article')
  article.id='print400Test'
  erpCaseTab='documents';article.innerHTML=erpOrderDocsPanel({id:j},null,{draft_only:true,rows:[]},{order_number:'AU-Test'},null)
  document.body.append(article)
  article.querySelector('#gw-order-doc-generator').open=true
 }""")
 p.locator('#print400Test [name=kind_order_confirmation]').check()
 with p.expect_download(timeout=6000) as quick:
  p.locator('#print400Test [data-output400]').click()
 assert quick.value.path().read_bytes().startswith(b'%PDF')
 assert ev("()=>testEvents400.at(-1).p_kinds[0]==='order_confirmation'")
 assert 'Keine neue Ablage' in p.locator('#print400Test [data-output-result]').inner_text()
 ev("()=>document.getElementById('print400Test').remove()")
 print('OK R400 · partner comparison, read-only output, frozen invoice and repeat PDF')
 assert bridge({'op':'fixture_member'})['ok']
 ev("""()=>{f100Close();profile={owner:false,staff_role:'staff'};view='staff';gwSidebarKey='';gwSidebarSync()}""")
 p.locator('#gw-sidebar [data-center390=inbox]').first.evaluate('b=>b.click()')
 wait()
 assert node('nav button').count()==1
 assert node('[data-do390=done]').count()==1
 check('staff')
 click('done')
 assert not node('[data-do390=done]').count()
 assert 'Hinweis bestätigt' in node('output').inner_text()
 assert not errors,errors
 print('PASS R390 · 5 widths, workflow routing, permissions, partners, invoice setup, PDF import and real German OCR')
finally:
 b.close();pw.stop();db.terminate()

