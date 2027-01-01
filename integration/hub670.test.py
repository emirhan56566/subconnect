"""No external mailbox, storage or portal. Verify data, retry safety and navigation."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('hub480',"p.locator('#board140 [data-start480=home]').click()")
try:
 p.set_default_timeout(7000)
 ev("""()=>{
 const fn=window.fetch
 const jobs=[{id:'j',title:'Testakte'}],rows=[]
 window.edge670={received:[],uploads:0}
 window.fetch=async (url,opt)=>{
  const reply=x=>new Response(JSON.stringify({test_only:true,...x}))
  if(url.includes('gw-vault430?')){
   const params=new URL(url,location.href).searchParams
   if(params.get('op')!=='upload')throw Error('wrong op')
   edge670.uploads++
   const bytes=new Uint8Array(await opt.body.arrayBuffer())
   const document={id:'670',digest:await gwFileHash(bytes),created:'2027-01-01',job:params.get('job'),kind:params.get('kind'),title:params.get('title'),size_bytes:bytes.length}
   rows.push(document)
   return reply({...document,size:bytes.length})
  }
  if(url.endsWith('gw_vault430')){
   const {op,p}=JSON.parse(opt.body)
   if(op==='list')return reply({jobs,rows,links:[]})
   if(op==='check')return reply({same:rows.find(x=>x.job===p.job&&x.digest===p.digest)?.id})
  }
  if(url.endsWith('gw-zoho480')){
   const d=JSON.parse(opt.body)
   if(d.start===1)return reply({rows:[{id:'670',address:'test@example.invalid',subject:'Rückfrage'}]})
   if(d.id==='670')return reply({html:'<strong>Testpost</strong>',files:[]})
   throw Error('unexpected Zoho route')
  }
  if(url.endsWith('gw_hub480')){
   const {op,p}=JSON.parse(opt.body)
   if(op==='receive'){
    const duplicate=edge670.received.some(r=>r.ref===p.ref)
    if(!duplicate)edge670.received.push(p)
    return reply({duplicate})
   }
  }
  return fn(url,opt)
 }
 start480('market')
 }""")
 wait()
 q('[data-form480=copy] [name=confirmed]').check()
 submit('copy')
 assert 'Variante als Entwurf gespeichert' in q('output').inner_text()
 assert ev("()=>log480.some(([k,d])=>k==='gw_marketing_board'&&d.p_state?.ads.at(-1).variant==='B'&&d.p_state.ads.at(-1).status==='Entwurf')")
 print('PASS 179')
 click('page','lots')
 form=q('[data-form480=decision]')
 form.locator('[name=amount]').fill('121,90')
 form.locator('[name=note]').fill('Testnachtrag 670')
 form.locator('[name=confirmed]').check()
 submit('decision')
 assert ev("()=>log480.some(([k,d])=>k==='gw_hub480'&&d.op==='addendum'&&d.p.amount===12190&&d.p.lot==='lot')")
 print('PASS 70')
 click('lv')
 click('rank')
 q('[name=partners]').check()
 q('[name=confirmed]').check()
 submit('draft')
 assert ev("()=>log480.filter(([k,d])=>k==='gw_tender55'&&d.p_op==='publish'&&d.p_data.job==='j'&&d.p_data.lines[0].name==='Leistung').length===1")
 print('PASS 627')
 click('page','mail')
 def unfold(k):
  q('[data-do480='+k+']').first.evaluate('b=>{for(let x=b;x;x=x.parentElement)if(x.tagName==="DETAILS")x.open=true}')
 unfold('zoho')
 click('zoho')
 assert '1 neue Eingänge' in q('output').inner_text(),q('output').inner_text()
 assert ev("()=>edge670.received[0].ref==='zoho-670'&&edge670.received[0].body==='Testpost'")
 print('PASS 310')
 unfold('auto')
 click('auto')
 assert '1 bekannt' in q('output').inner_text() and ev('()=>edge670.received.length===1')
 unfold('auto')
 click('auto')
 assert 'gestoppt' in q('output').inner_text()
 print('PASS 282')
 for w,h in [(320,640),(390,844),(768,1024),(1366,920)]:
  p.set_viewport_size(dict(width=w,height=h))
  q('[data-do480=message][data-value=a]').first.click(trial=True)
 click('message','a')
 unfold('vault')
 click('vault')
 vault=p.locator('#vault430')
 def ready():p.locator('#vault430:not([aria-busy])').wait_for()
 ready()
 assert vault.locator('[name=job430]').input_value()=='j'
 print('PASS 306')
 from reportlab.pdfgen.canvas import Canvas
 from io import BytesIO
 buf=BytesIO();pdf=Canvas(buf);pdf.drawString(40,700,'Testbeleg 670');pdf.showPage();pdf.save()
 for expected in ['Gespeichert','Datei bereits vorhanden']:
  vault.locator('[data-a430=add]').click()
  ready()
  f=vault.locator('[data-form430=add]')
  f.locator('[name=title]').fill('Probe 670')
  f.locator('[name=file]').set_input_files({'name':'test.pdf','mimeType':'application/pdf','buffer':buf.getvalue()})
  f.locator('button').click()
  ready()
  assert expected in vault.locator('output').inner_text(),vault.locator('output').inner_text()
  assert 'Probe 670' in vault.locator('main').inner_text()
 assert ev("()=>edge670.uploads===1")
 vault.locator('[data-a430=close]').click()
 vault.wait_for(state='detached')
 print('PASS 99 623')
 q('[data-do480=exit]').click()
 p.locator('#hub480').wait_for(state='detached')
 ev("()=>document.querySelector('[data-archive430]').click()")
 ready()
 assert 'Probe 670' in vault.locator('main').inner_text()
 assert not errors,errors
 print('PASS 253')
finally:
 b.close();pw.stop()
