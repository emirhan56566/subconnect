"""R530 isolated browser test. No network or real inquiries."""
from pathlib import Path
import base64
exec(Path('integration/entry140.test.py').read_text().split('assert not p.locator("#gw-sidebar")')[0])
p.set_default_timeout(3400)
q=p.locator
def setup():
 ev("""()=>{
 window.sent=[];window.uploads=[];window.fail=true
 window.fetch=async (url,opt)=>{
 const {action,data}=JSON.parse(opt.body)
 const respond=(x,status=200)=>new Response(JSON.stringify(x),{status})
 if(action==='pilot_intake_status')return respond({enabled:true,revision:'1',privacy_notice:'x'.repeat(101)})
 if(action==='guest_intake'&&data.op==='submit_guest'){
 sent.push(data.payload)
 return respond({id:'11111111-1111-4111-8111-111111111111',test_only:true,guest:true,inquiry_number:'TEST-530'})}
 if(url.endsWith('gw_attach530')){
 uploads.push(JSON.parse(opt.body))
 if(fail){fail=false;return respond({},500)}
 return respond({count:uploads.at(-1).p_files.length})}
 if(action==='guest_intake'&&data.op==='guest_status')return data.payload.code.startsWith('a')?respond({status:'selection'}):respond({},400)
 return respond({},404)
 }
 }""")
def layout():
 assert not errors,errors
 for w in [320,375,430,768,1366]:
  p.set_viewport_size(dict(width=w,height=810))
  assert ev('()=>document.documentElement.scrollWidth<=innerWidth'),(w,ev('()=>document.documentElement.scrollWidth'))
 p.set_viewport_size(dict(width=375,height=810))
def fill(k,v):
 q('#intake530 [name='+k+']').fill(v)
def choose(k,v):
 q('#intake530 [name='+k+']').select_option(label=v)
def go():
 q('#intake530 [type=submit]').click()
def title(t):
 q('#intake530 h2').filter(has_text=t).wait_for()
 p.wait_for_function('()=>!busy')
def first():
 q('#quicktrade').select_option(label='Malerarbeiten')
 q('#quickzip').fill('56566')
 q('#quickstart button').first.click()
 title('Wo findet')
 assert q('#gw-zip').input_value()=='56566'
def last():
 fill('name','TEST-Muster');fill('email','test@example.invalid')
 q('[name=privacy]').check()
def project():
 choose('customer_type','Privatperson');go();title('Was ist')
 fill('title','Wohnzimmer')
 choose('start','Flexibel');fill('description','Wände streichen')
 fill('scope530','42 qm');choose('choice530','Ja');fill('detail530','3 Meter')
def review():
 go();title('Stimmen')
 assert '42 qm' in q('.summary530').inner_text()
 go();title('Wie erreichen')
setup();layout();first();layout()
go()
assert q('[aria-invalid=true]').count()>=1
q('[data-save530]').check()
project();layout()
p.reload();setup()
q('[data-page=request]').last.click()
q('[data-restore530]').click();go();title('Was ist')
assert q('[name=detail530]').input_value()=='3 Meter'
q('[data-edit530="0"]').last.click();choose('trade','Elektro');go()
title('Was ist')
assert q('[name=scope530]').input_value()==''
q('[data-edit530="0"]').last.click();choose('trade','Malerarbeiten');project()
def upload(data,name='test.png'):
 q('[data-files530]').set_input_files(dict(name=name,mimeType='image/png',buffer=data))
 p.wait_for_function('()=>!pending530.reading')
upload(b'invalid file')
assert 'ungültig' in q('[data-info530]').inner_text()
upload(b'x'*1048577)
assert 'Dateigröße' in q('[data-info530]').inner_text()
png=base64.b64decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII=')
upload(png)
upload(png)
assert 'bereits' in q('[data-info530]').inner_text()
q('[data-remove530]').click();upload(png)
review();last();layout()
saved=ev('()=>sessionStorage.getItem("gw530-request")')
assert '42 qm' in saved and 'TEST-' not in saved and 'example' not in saved and 'iVBOR' not in saved
fill('guest_code','d'*64);choose('public_mode','Nur lokale Vorschau erstellen');go()
q('[data-preview530]').wait_for()
assert ev('()=>sent.length+uploads.length')==0
q('[data-preview530]').click();title('Wie erreichen')
choose('public_mode','Fiktive Testanfrage direkt absenden')
fill('email','wrong@invalid.de');q('[name=privacy]').check();go()
assert q('[name=email]').get_attribute('aria-invalid')=='true'
fill('email','test@example.invalid');go()
q('[data-retry530]').click()
q('text=Anhänge in der Testakte gespeichert').wait_for()
assert ev('()=>sent.length===1&&uploads.length===2&&sent[0].description.includes("3 Meter")&&sent[0].code===uploads[1].p_code')
assert ev('()=>sessionStorage.getItem("gw530-request")') is None
layout()
q('.result530 [data-page=track]').click()
q('[name=code]').fill('a'*64)
q('[data-form=guest_track] button').click()
q('progress[value="3"]').wait_for()
layout()
q('[name=code]').fill('b'*64);q('[data-form=guest_track] button').click()
q('text=Keine Bestätigung.').wait_for()
assert q('#app progress').count()==0
q('[data-page=home]').first.click() if q('[data-page=home]').first.is_visible() else p.evaluate("()=>run(async()=>{view='home'})")
first();project();review();last();go()
q('text=Eine gleichlautende Anfrage').wait_for()
assert ev('()=>sent.length')==1
q('[data-page=sos]').last.click();title('Wo wird')
trades=ev('()=>oldTrades()')
assert len(trades)==18
for trade in trades:
 choose('trade',trade)
 assert trade in q('[data-questions530] legend').inner_text()
choose('urgency','Heute');choose('impact530','Kompletter Ausfall')
fill('zip','56566');fill('deadline','2020-01-01T10:00');fill('description','Testfall')
go()
assert q('[name=deadline]').get_attribute('aria-invalid')=='true'
fill('deadline','2099-01-01T10:00')
assert 'Sehr hoch' in q('[data-rank530]').inner_text()
layout();go();title('Wie erreichen');last();go()
assert q('[name=phone]').get_attribute('aria-invalid')=='true'
fill('phone','0000000000');go();q('#issued-guest-code').wait_for()
assert ev("""()=>sent.length===2&&sent[1].kind==='sos'&&sent[1].description.includes('Kompletter Ausfall')""")
assert not errors,errors
print('R530 OK: 18 trades, 5 widths, draft/reload, edit, validation, attachments, preview, retry, status, duplicates, SOS')
b.close();pw.stop()
