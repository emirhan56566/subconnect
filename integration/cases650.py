"""100 linked synthetic orders. Local ERP storage only. Run from repository root."""
import sys,os,io,base64,json,tempfile,subprocess
from pathlib import Path
from datetime import timedelta
from reportlab.pdfgen.canvas import Canvas
sys.path.insert(0,str(Path('r81').resolve()))
os.environ['GW_STORAGE']='sqlite'
import core as g,server
trades='Malerarbeiten Elektro Sanitär Heizung Dacharbeiten Fliesen Trockenbau Gartenbau Bodenbeläge Tischlerei Gebäudereinigung Umzug Tiefbau Fensterbau Metallbau Maurerarbeiten Pflasterarbeiten Glaserei'.split()
def exercise(root,items):
 server.DATA=Path(root)
 def access(key):return lambda op,**kw:server.call(key,op,kw)
 admin=access(server.bootstrap())
 end=str(g.today()+timedelta(days=45))
 day=str(g.today())
 def member(role,tag):return access(admin('member',role=role,end=end,email=tag+'@example.invalid')['Einmalsicht'])
 sales=member('Vertrieb','sales')
 pm=member('Projektleitung','pm')
 fin=member('Buchhaltung','fin')
 ads=member('Marketing','ads')
 def reject(fn,op,**kw):
  try:fn(op,**kw)
  except (ValueError,PermissionError):return
  raise AssertionError(op)
 addr=dict(street='Testweg 1',zip='56566',city='Neuwied')
 admin('profile',**addr,name='Testbetrieb',email='admin@example.invalid',phone='123',vat='DE000000000',iban='DE'+'0'*20,color='#125544')
 ads('channel',source='Testkanal',amount='110',leads='100')
 ads('ad',code='K01',source='Testkanal',title='Lokaler Testlauf',stage='Aktiv',end=end)
 rows=[]
 for i in range(1,101):
  j=f'AU-2026-{i:06}'
  email=f'test{i}@example.invalid'
  trade=trades[(i-1)%len(trades)]
  item=items[i-1] if items else dict(trade=trade,email=email,name='TEST-Kunde '+str(i),zip=addr['zip'],number='AN'+j[2:],id=f'65000000-0000-4000-8000-{i:012}')
  assert item['email']==email and item['number']=='AN'+j[2:] and item['zip']==addr['zip']
  trade=item['trade']
  region=['Neuwied','Bonn','Koblenz','Bendorf'][i%4]
  sales('jobs',**addr,job=j,name=item['name'],email=email,trade=trade,region=region)
  ads('attribution',code='K01',job=j)
  f1,f2='Alpha '+str(i),'Beta '+str(i)
  for firm in [f1,f2]:
   sales('partner',firm=firm,trade=trade,slots='1',region=region,end=end,proof='Fiktiver Nachweis')
   sales('pipeline',job=j,firm=firm,phase='Rückfrage',date=day,note='Menge klären')
  sales('tender',job=j,text=f'{trade};{i+5};Stunden\nAnfahrt;1;Stück',end=end)
  reject(sales,'bid',job=j,firm=f1,rates='50')
  prices=['50;25','55;30'][::(-1 if i%2 else 1)]
  for f,r in zip([f1,f2],prices):sales('bid',job=j,firm=f,rates=r)
  best=sales('compare',job=j)[0]
  assert best['total']==(i+5)*5000+2500 and best['eligible']
  award=dict(job=j,firm=best['firm'],note='Interne Testauswahl')
  reject(sales,'award',**award)
  pm('award',**award)
  reject(pm,'award',**award)
  pdf=io.BytesIO()
  c=Canvas(pdf);c.drawString(55,660,j+' '+trade);c.save()
  doc=sales('upload',job=j,title='Abschlussnachweis',_file=g.enc(pdf.getvalue()))
  approval=dict(docid=doc,choice='Freigegeben',note='Testprüfung')
  reject(sales,'review',**approval)
  pm('review',**approval)
  assert fin('download',type='docs',key=doc)==pdf.getvalue()
  pm('handover',job=j,proof='Abnahme im Test',status='Geprüft')
  cal=dict(job=j,docid=doc,value=str(best['total']//100),fixed='200',rate='4',date=day,note='Nur Test')
  n=fin('commission',**cal)
  reject(fin,'commission',**cal)
  net=200+best['total']//2500
  gross=net*119
  fin('approve',number=n,email=email)
  eml=fin('download',type='outbox',key=n)
  assert email.encode() in eml
  from email.message import EmailMessage
  m=EmailMessage();m['From']=email;m['To']='admin@example.invalid';m['Subject']='Nachweis '+j
  m.set_content('Testantwort '+j)
  m.add_attachment(pdf.getvalue(),maintype='application',subtype='pdf',filename='Nachweis.pdf')
  mid=sales('mail',_file=g.enc(m.as_bytes()))['id']
  sales('assign',id=mid,job=j);sales('archive',id=mid)
  sales('followup',id=mid,date=day,note='Antwort')
  sales('resolve',id=mid)
  rid=sales('reply',id=mid,text='Eingang bestätigt')
  assert b'X-Unsent: 1' in sales('download',type='drafts',key=rid)
  def pay(k,cents):
   row=f'ID;Datum;Betrag;Waehrung;Verwendungszweck\n{k};{day};{cents//100},{cents%100:02};EUR;{n}\n'
   fin('bank',_file=g.enc(row.encode()))
  if i%2:
   pay(j+'-a',10000)
   fin('allocate',booking=j+'-a',number=n)
  pay(j+'-b',gross-(10000 if i%2 else 0))
  rows.append(dict(id=item["id"],job=j,trade=trade,email=email,invoice=n,net=net,gross=gross,mail=mid,doc=doc))
 snap=admin('snapshot')
 for r in rows:
  j=r['job'];b=snap['invoice'][r['invoice']]
  assert b['job']==j and b['total']==r['gross'] and b['balance']==0
  assert snap['docs'][r['doc']]['job']==j and snap['mail'][r['mail']]['closed'] and snap['mail'][r['mail']]['job']==j
  assert snap['awards'][j]['job']==j and snap['referrals'][j]['code']=='K01'
 assert ads('snapshot')['ads']['K01']['Bezahlt']==100
 assert len(set(r['invoice'] for r in rows))==len(set(r['doc'] for r in rows))==100
 return rows
if __name__=='__main__':
 assert __debug__
 with tempfile.TemporaryDirectory() as root:
  rows=exercise(root,json.load(sys.stdin) if '--from-browser' in sys.argv else [])
  print('PASS 100 ERP orders, 18 trades, 200 bids, proof, assignment, draft, 150 bank lines',flush=True)
  subprocess.run(['node','integration/finish650.mjs'],input=json.dumps(rows),text=True,check=True)
