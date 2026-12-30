"""Contract checks for the local ERP. Never open an existing database."""
import sys,tempfile
from pathlib import Path
from datetime import timedelta
sys.path.insert(0,str(Path('r81').resolve()))
import server
import core as g
assert __debug__
sales='jobs importcase upload partner contact pipeline match price median analysis gaeb ted round tender bid compare mail assign reply archive followup resolve'
finance='approve bank allocate commission statement'
expected={
 'Vertrieb':set(sales.split()),
 'Buchhaltung':set(finance.split()),
 'Marketing':set('channel ad attribution metrics'.split()),
 'Projektleitung':set((sales+' '+finance+' handover review award').split())
}
owner=set.union(*expected.values(),set('invoice member revoke tick signature profile seat sub cancel'.split()))
def forbidden(token,op,**kw):
 try:server.call(token,op,kw)
 except PermissionError:return
 raise AssertionError(op)
with tempfile.TemporaryDirectory() as d:
 server.DATA=Path(d)
 a,b=server.bootstrap(),server.bootstrap()
 def run(op,**data):return server.call(a,op,data)
 def snapshot(key):return server.call(key,'snapshot',{})
 assert set(snapshot(a)['allowed'])==owner
 keys={}
 for i,(role,want) in enumerate(expected.items()):
  member=run('member',role=role,email=f'role{i}@example.invalid',end=str(g.today()+timedelta(days=2)))
  key=keys[role]=member['Einmalsicht']
  assert set(member['Rechte'])==want==set(snapshot(key)['allowed'])
  assert not snapshot(key)['members'] and not snapshot(key)['events']
  before=snapshot(a)
  for op in owner-want:forbidden(key,op)
  assert snapshot(a)==before
  print(role,len(want),'listed,',len(owner-want),'denied')
 party=dict(name='Muster GmbH',street='Testweg 1',zip='56566',city='Neuwied',email='test@example.invalid')
 j='AU-2026-000001'
 server.call(keys['Vertrieb'],'jobs',dict(party,job=j,trade='Malerarbeiten',region='Neuwied'))
 assert j in snapshot(keys['Projektleitung'])['jobs']
 assert j in snapshot(keys['Buchhaltung'])['jobs']
 assert not snapshot(keys['Marketing'])['jobs'] and not snapshot(b)['jobs']
 for role,key in keys.items():
  if role in ('Marketing','Vertrieb'):forbidden(key,'download',type='pdf',key='test')
  if role in ('Marketing','Buchhaltung'):forbidden(key,'download',type='drafts',key='test')
  run('revoke',memberid=g.digest(key.encode()))
  forbidden(key,'snapshot')
  forbidden(key,next(iter(expected[role])))
  forbidden(key,'download',type='docs',key='test')
 assert not snapshot(b)['members']
 print('PASS',len(owner),'owner operations,',sum(len(owner-x) for x in expected.values()),'denied actions, 4 download guards, 4 revocations, 2 tenants')
