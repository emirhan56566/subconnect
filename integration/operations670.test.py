"""Stateful local PostgreSQL round trips for permissions, file storage and partners."""
from pathlib import Path
assert __debug__
entry=Path('integration/entry140.test.py').read_text()
entry=entry[:entry.index('for path in (')]+entry[entry.index("p.goto('http://localhost/r430-online.html')"):]
src=Path('integration/ops390.test.py').read_text().split("try:\n p.locator('#board140 [data-center390]')")[0]
exec(src.replace("Path('integration/entry140.test.py').read_text()","entry").replace("'--browser-fixture'","'--browser-fixture','--completed-order'"))
p.set_default_timeout(6000)
def rpc(op,**params):
 r=bridge({'op':op,'p':{'confirm':'yes',**params}})
 assert r['ok'],r
 return r['result']
def frm(k):return node('form[data-op="'+k+'"]')
job='20000000-0000-4000-8000-000000000002'
firm='30000000-0000-4000-8000-000000000003'
peer='60000000-0000-4000-8000-000000000006'
try:
 p.locator('#board140 [data-center390]').click()
 wait()
 people=rpc('home')['people']
 assert people[0]['assigned'] and not people[1]['assigned']
 frm('handover').locator('[name=target]').select_option(people[1]['uid'])
 frm('handover').locator('[name=reason]').fill('Aufgaben wechseln')
 submit('handover')
 now=rpc('home')['people']
 assert not now[0]['assigned'] and now[1]['assigned'][0]['job']==people[0]['assigned'][0]['job']
 print('PASS 573 660')
 click('page','partners')
 def entry(kind,partner=firm):
  t=next(t for t in rpc('partners')['rows'] if t['id']==partner)
  return next(e['data'] for e in t['entries'] if e['kind']==kind)
 node('select[name=selectFirm]').select_option(firm)
 frm('check').locator('[name=state]').select_option('reviewed')
 frm('check').locator('[name=note]').fill('Gültiger Nachweis')
 submit('check')
 assert entry('check')['state']=='reviewed'
 print('PASS 144')
 node('summary').filter(has_text='Abgeschlossenen Testauftrag').click()
 frm('score').locator('[name=job]').select_option(job)
 frm('score').locator('[name=score]').fill('4')
 frm('score').locator('[name=note]').fill('Zuverlässig')
 submit('score')
 assert entry('score')['score']==4
 print('PASS 62 624')
 node('select[name=selectFirm]').select_option(peer)
 frm('alias').locator('[name=canonical]').select_option(firm)
 frm('alias').locator('[name=note]').fill('Gleiche Firma')
 submit('alias')
 assert entry('alias',peer)['canonical']==firm
 print('PASS 90')
 rpc('scan',job=job,title='Prüfakte 670',category='Angebot',size=256,body='Renovierung der Garage',rev=0)
 click('page','files')
 node('[name=q]').fill('Renovierung')
 submit('search')
 click('file')
 frm('archive').locator('[name=state]').select_option('archived')
 frm('archive').locator('[name=note]').fill('Prüfung abgeschlossen')
 submit('archive')
 rows=rpc('files',archived='archived')['rows']
 assert len(rows)==1 and rows[0]['title']=='Prüfakte 670'
 assert not errors,errors
 print('PASS 31')
finally:
 db.terminate();db.wait()
 b.close();pw.stop()
