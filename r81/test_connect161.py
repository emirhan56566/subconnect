"""Offline R161 checks with synthetic data only."""
import os,tempfile,io,importlib.util,sys
from unittest.mock import patch
from pathlib import Path
from reportlab.pdfgen.canvas import Canvas
from PIL import Image,ImageDraw,ImageFont
import analysis80 as ai,connect161 as con,storage83,core
spec=importlib.util.spec_from_file_location('offline_transport',Path(__file__).with_name('hosted.py'))
host=importlib.util.module_from_spec(spec)
spec.loader.exec_module(host)
for origin,expect in [('https://gewerkora.com','204'),('https://www.gewerkora.com','204'),('https://example.invalid','403')]:
 headers=[]
 host.application({'REQUEST_METHOD':'OPTIONS','PATH_INFO':'/erp-api','HTTP_ORIGIN':origin},lambda code,h:headers.append((code,dict(h))))
 assert headers[0][0].startswith(expect)
 assert (headers[0][1].get('Access-Control-Allow-Origin')==origin)==(expect=='204')
out=io.BytesIO()
c=Canvas(out);c.drawString(40,700,'Grundriss EG 1:100 Trockenbau 125 m2 Trennwand');c.save()
res=ai.analyse(ai.read_document(out.getvalue()))
assert res['Planangaben'] and res['Positionen'][0]['qty']=='125' and res['Vorschläge']
im=Image.new('RGB',(960,160),'white')
ImageDraw.Draw(im).text((40,32),'Trockenbau 125 m2',font=ImageFont.truetype('DejaVuSans.ttf',60),fill='black')
out=io.BytesIO();im.save(out,format='PNG')
assert '125' in ai.read_document(out.getvalue())
print('PASS CORS, text PDF, plan labels, quantities, classification, image OCR')
with tempfile.TemporaryDirectory() as tmp,patch.dict(os.environ,{'GW_STORAGE':'sqlite'}):
 db=Path(tmp)/'demo.db'
 with storage83.session(db) as cn:core.save(cn,'jobs','AU-2026-000001',{'email':'test@example.invalid'})
 msg=b'From: test@example.invalid\r\nSubject: AU-2026-000001\r\n\r\nTest'
 with patch.dict(os.environ,{'GW_IMAP_HOST':'imap.zoho.eu','GW_TEST_INBOX':'enabled','GW_IMAP_USER':'test','GW_IMAP_PASSWORD':'fixture'}),patch.object(con.billing,'inbox',return_value=[msg,msg,msg.replace(b'test@',b'other@')]):
  res=con.sync('zoho161',storage83,db,core)
  assert res['neu']==2 and res['Zuordnungsvorschläge']==1 and res['Prüfliste']==1
 rows=[{'buyer-country':['DEU'],'publication-number':'123-2026','notice-title':{'deu':'Test'}},{'buyer-country':['XYZ'],'publication-number':'456-2026','notice-title':'Other'}]
 with patch.object(con,'ted',return_value=con.digest_notices(rows*2)):
  assert con.sync('ted161',storage83,db,core)['neu_oder_geändert']==1
  assert con.sync('ted161',storage83,db,core)['neu_oder_geändert']==0
 print('PASS test inbox, ambiguity queue, TED filters and idempotent imports')
