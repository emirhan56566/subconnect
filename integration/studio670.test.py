"""Contracts for the remaining studio actions using local PostgreSQL and a tender double."""
from pathlib import Path
assert __debug__
exec(Path('integration/fixture655.py').read_text())
fixture('studio600',"p.locator('[data-start600=docs]').first.click()")
p.set_default_timeout(6500)
try:
 ev("""()=>{
 const fn=window.fetch
 window.post670=[]
 window.fetch=async(url,opt)=>{
  if(url.endsWith('gw_tender55'))post670.push(JSON.parse(opt.body))
  return fn(url,opt)
 }
 }""")
 p.locator('[data-start600=docs]').first.click()
 ready()
 click('new')
 fld('title').fill('Angebot ANF-123')
 fld('body').fill('Angebot ANF-123\nFassade 80 m² 35,00 €')
 click('class')
 assert fld('category').input_value()=='Angebot' and fld('job').input_value()
 print('PASS 354')
 click('save')
 fld('reason').fill('Bitte prüfen')
 click('submit')
 fld('reason').fill('Rückgabe zur Korrektur')
 click('return')
 assert 'Zurückgegeben' in loc('.work600').inner_text() and fld('body').is_editable()
 print('PASS 404')
 click('from')
 assert float(fld('qty0').input_value())==80
 print('PASS 358')
 fld('source').fill('Kabel 23 m 25,00 €')
 click('extract')
 assert float(fld('qty0').input_value())==23 and fld('name0').input_value()=='Kabel'
 print('PASS 357')
 buf=BytesIO()
 pdf=Canvas(buf)
 pdf.drawString(40,700,'Leitung 32 m 10,00 EUR')
 pdf.showPage();pdf.save()
 fld('file').set_input_files(dict(name='LV.pdf',mimeType='application/pdf',buffer=buf.getvalue()))
 p.set_default_timeout(45000)  # PDF processing may share the CPU with other suites.
 click('scan')
 p.set_default_timeout(6500)
 assert float(fld('qty0').input_value())==32 and 'Leitung' in fld('name0').input_value()
 print('PASS 406')
 fld('title').fill('Leitungen 670')
 click('suggest')
 loc('[name=bidder]:enabled').first.check()
 click('publish')
 assert ev("""()=>post670.some(x=>x.p_op==='publish'&&x.p_data.lines[0].qty==32&&x.p_data.title==='Leitungen 670'&&x.p_data.partners.join()==='f')""")
 assert 'Testlos angelegt' in loc('[role=status]').inner_text()
 print('PASS 398')
 for k,n,v in [('negotiate',390,'4,90'),('offer',393,'5,45'),('addendum',330,'-0,20'),('shortlist',0,''),('matrix',0,''),('recommend',0,''),('withdraw',415,'')]:
  if v:fld('amount').fill(v)
  for m in loc('[name^=m]').all():m.fill('8')
  note='Prüfung '+k
  fld('note').fill(note)
  click(k)
  assert 'Gespeichert' in loc('[role=status]').inner_text(),k
  if n:
   result=bridge({'op':'lots','p':{'job':fld('job').input_value()}})
   row=result['lots'][0][{'offer':'rounds','addendum':'notes'}.get(k,'trail')][-1]
   assert row['action']==k,(k,row)
   if v:assert int(row['data']['target' if k=='negotiate' else 'amount'])==round(100*float(v.replace(',','.'))),row
   print('PASS',n)
 assert not errors,errors
finally:
 db.terminate();db.wait()
 b.close();pw.stop()
