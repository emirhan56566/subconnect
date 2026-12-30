"""Specific pointer/keyboard tests in isolated Chromium. Only synthetic data."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('entry140','assert not p.locator("#gw-sidebar")')
try:
 for width in [390,1366]:
  p.set_viewport_size(dict(width=width,height=870))
  ev("""()=>{document.querySelector('[data-page=contact]').click()}""")
  form=p.locator('form[data-form=contact_preview]')
  form.wait_for()
  ev("""()=>{window.calls655=0;window.fetch=async()=>{calls655++;return new Response('{}',{status:400})}}""")
  def field(name):return form.locator('[name='+name+']')
  def blocked(name):
   form.locator('[type=submit]').click()
   assert ev('()=>document.activeElement.name')==name
   assert ev('()=>!calls655') and form.is_visible()
  blocked('gcname')
  field('gcname').fill('Testfirma 655')
  field('gcmail').fill('ungueltig')
  blocked('gcmail')
  field('gcmail').fill('test@example.invalid')
  field('guest_code').fill('abc')
  blocked('guest_code')
  field('guest_code').fill('')
  blocked('gcmessage')
  field('gcmessage').fill('Rückruf <Test> & Muster\nZweite Zeile')
  blocked('privacy')
  field('privacy').check()
  form.locator('[type=submit]').click()
  text=p.locator('#prepared-text').input_value(timeout=3500)
  assert text=='Kontaktanfrage\nTestfirma 655\ntest@example.invalid\nRückruf <Test> & Muster\nZweite Zeile',text
  assert ev('()=>!calls655') and not errors
  p.goto('http://localhost/')
 print('PASS contact, five rejection paths and exact local preview, two sizes')
finally:
 b.close();pw.stop()

fixture('orders540',"fit('orders')")
try:
 ev("""()=>{
  const mock=window.fetch
  window.log655=[]
  window.fetch=(url,o)=>{
   if(url.endsWith('gw_crm550')){
    window.crm655=JSON.parse(o.body)
    return Promise.resolve(new Response(JSON.stringify({today:'2026-12-27',rows:[],job:{id:crm655.p.job,number:'AU-2026-001',title:'Muster 655',linked:false}})))
   }
   if(url.endsWith('gw_orders540'))log655.push(JSON.parse(o.body))
   return mock(url,o)
  }
 }""")
 q('[name=query]').fill('Neuwied')
 q('[name=sector]').select_option('Malerarbeiten')
 q('[name=query]').press('Enter')
 p.wait_for_function("()=>log655.length&&!document.querySelector('#orders540[aria-busy]')")
 assert ev("()=>log655[0].op==='list'&&log655[0].p.sector==='Malerarbeiten'&&log655[0].p.query==='Neuwied'")
 q('[data-do=filter][data-key=late]').click()
 p.wait_for_function("()=>log655.at(-1).p.filter==='late'&&!document.querySelector('#orders540[aria-busy]')")
 assert q('[name=filter]').input_value()=='late'
 click('save')
 q('[data-do=drop]').wait_for()
 click('drop')
 assert ev("()=>log655.some(x=>x.op==='drop'&&x.p.name==='Interne Prüfung')&&writes540.every(x=>['save','drop'].includes(x.op))")
 q('[data-all]').check()
 assert q('[data-pick]').is_checked()
 click('clear')
 assert not q('[data-pick]').is_checked() and not q('[data-all]').is_checked()
 click('case');click('histnext');click('histprev')
 assert ev("()=>JSON.stringify(log655.filter(x=>x.op==='history').map(x=>x.p.page).slice(-2))==='[1,0]'")
 assert ev("()=>log655.filter(x=>x.op==='history').every(x=>x.p.id==='11111111-1111-4111-8111-111111111111')")
 click('crm')
 p.wait_for_function("()=>log655.length&&!document.querySelector('#orders540')")
 p.locator('#crm550').get_by_text('AU-2026-001',exact=False).first.wait_for()
 assert ev("()=>crm655.op==='list'&&crm655.p.job==='11111111-1111-4111-8111-111111111111'")
 assert not errors,errors
 print('PASS search, status, saved view drop request, selection, history pagination and matching CRM handover')
finally:
 b.close();pw.stop()

fixture('hub480','for width in [1366,1024,768,390,320]:')
try:
 click('page','market')
 q('[name=mode]').select_option('prevmonth')
 q('[name=stamp]').fill('2026-12-15')
 submit('period')
 assert '2026-11-01 bis 2026-11-30' in q('main').inner_text()
 click('ad')
 assert q('[data-choose480=ad]').input_value()=='123'
 with p.expect_download(timeout=5000) as qr:
  q('a[download]').first.click()
 assert Path(qr.value.path()).stat().st_size>100
 click('page','lots')
 click('lot')
 assert 'Gewerk' in q('main').inner_text()
 click('page','mail')
 click('filter','ausgang')
 assert 'Anfrage AN-1' not in q('main').inner_text()
 click('filter','alle')
 assert 'Anfrage AN-1' in q('main').inner_text()
 print('PASS previous month, selected ad, QR download, lot, sent and all mail filters')
finally:
 b.close();pw.stop()

fixture('growth640',"click('g-campaign')")
try:
 fld('month640').fill('2025-02')
 click('g-month')
 assert fld('month640').input_value()=='2025-02'
 click('g-page','pipeline')
 fld('query640').fill('keine-Treffer-655')
 click('g-filter')
 assert not loc('.lead640').count()
 fld('query640').fill('Musterakte')
 click('g-filter')
 assert 'Musterakte' in loc('.lanes640').inner_text()
 assert not errors,errors
 print('PASS analysis month, filtering out and restoring lead')
finally:
 db.terminate();db.wait()
 b.close();pw.stop()

fixture('desk220',"widths()\ndo('bank')")
try:
 do('history')
 assert 'Testzahlungen' in p.locator('#desk220').inner_text()
 do('open')
 assert 'überfällig' in p.locator('#desk220').inner_text()
 do('exit')
 ev("start220('mail')")
 p.locator('#desk220 [name=term]').fill('  Muster  ')
 p.locator('#desk220 [data-act=find] button').click()
 p.wait_for_function("()=>log220.some(x=>x.op==='read'&&x.p.query==='Muster'&&x.p.offset===0)")
 do('thread')
 note=p.locator('#desk220 [data-act=status] [name=note]')
 note.fill('ab')
 p.locator('#desk220 [data-act=status] button').click()
 assert note.evaluate('e=>e.validity.tooShort') and ev("()=>!log220.some(x=>x.p_op==='state')")
 note.fill('Muster geprüft')
 send('status')
 assert ev("()=>log220.filter(x=>x.p_op==='state'&&x.p_data.id==='a'&&x.p_data.state==='Geprüft').length===1")
 assert not errors,errors
 print('PASS open items, trimmed mail search and message state guard')
finally:
 b.close();pw.stop()

for contact in [False,True]:
 fixture('crm550',"q('input[name=name]').fill")
 try:
  if contact:
   click('add')
   q('fieldset input[name=name]').fill('Max')
   q('fieldset input[name=phone]').fill('12345')
  submit()
  assert not ev('()=>writes550.length')
  q('input[name=name]').first.fill('Test 655')
  q('[name=email]').first.fill('unvollständig')
  submit()
  assert not ev('()=>writes550.length')
  q('[name=email]').first.fill('test@example.invalid')
  submit()
  q('[data-c550=note]').wait_for()
  assert ev("()=>writes550.length===1&&writes550[0].op==='save'&&writes550[0].p.d.name==='Test 655'")
  assert ev("()=>writes550[0].p.d.people.length")==int(contact)
  assert not errors,errors
  print('PASS CRM required fields, email and save with contact =',contact)
 finally:
  b.close();pw.stop()

fixture('money280',"for page in ('overview'")
try:
 goto('policy')
 ev("""()=>{const fn=window.fetch;window.log655=[]
 window.fetch=(url,o)=>{log655.push(JSON.parse(o.body));return fn(url,o)}}""")
 policy=p.locator('#money280 [data-op=policy]')
 policy.locator('[name=threshold]').fill('123,45')
 policy.locator('[name=reason]').fill('Lokaler Prüfwert')
 policy.locator('[name=d0]').fill('0')
 policy.locator('button').click()
 assert policy.locator('[name=d0]').evaluate('e=>e.validity.rangeUnderflow')
 assert not ev("()=>log655.some(x=>x.op==='policy')")
 policy.locator('[name=d0]').fill('2')
 policy.locator('button').click()
 p.wait_for_function("()=>log655.some(x=>x.op==='policy'&&x.p.threshold===12345&&x.p.days.join(',')==='2,7,14,30')")
 assert not errors,errors
 print('PASS policy rejects day zero and sends correct cents and reminder days to local mock')
finally:
 b.close();pw.stop()
