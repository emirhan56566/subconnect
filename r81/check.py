import os,tempfile,io,json,sys,subprocess,base64,threading,urllib.request,urllib.error
from pathlib import Path
import server,core as g
from datetime import timedelta
from cryptography.fernet import Fernet,InvalidToken
from reportlab.pdfgen.canvas import Canvas
from PIL import Image,ImageDraw,ImageFont
from lxml import etree as ET

def must_fail(fn):
    try:fn()
    except (ValueError,PermissionError,FileExistsError,InvalidToken):return
    raise AssertionError('Expected rejection')

def suite(path):
    server.DATA=path
    a=server.bootstrap();b=server.bootstrap()
    def call(op,**d):return server.call(a,op,d)
    def snap():return call('snapshot')
    now=str(g.today());j='AU-2026-000001';later=str(g.today()+timedelta(days=90))
    must_fail(lambda:server.tenant('a'*64))
    party=dict(name='Muster GmbH',street='Testweg 1',zip='56566',city='Neuwied',email='test@example.invalid')
    call('profile',**party,phone='123',vat='DE000000000',iban='DE'+'0'*20,color='#125544')
    call('jobs',**party,job=j,trade='Malerarbeiten',region='Neuwied')
    assert not server.call(b,'snapshot',{})['jobs']
    print('OK · Mandantentrennung und Zugangskontrolle')
    inv=lambda:call('invoice',job=j,amount='125,50',desc='Testvermittlung',date=now)
    must_fail(inv)
    def transfer(flag):
        call('importcase',job=j,_file=g.enc(json.dumps(dict(schema='gw-pilot-80',job=j,proof=True,report=flag)).encode()))
    must_fail(lambda:transfer(False))
    transfer(True)
    assert not snap()['handover']
    call('handover',job=j,status='Geprüft',proof='Abnahme Testlauf')
    number=inv();must_fail(inv)
    raw=call('download',type='invoice',key=number)
    xml=ET.fromstring(raw);assert xml.find('.//{*}PayableAmount').text=='149.35'
    must_fail(lambda:call('approve',number=number,email='other@example.invalid'))
    call('approve',number=number,email=party['email']);call('tick')
    import dispatch
    sent=[]
    class Sink:
        def __init__(self,host,port,timeout):assert (host,port)==('127.0.0.1',1025)
        def __enter__(self):return self
        def __exit__(self,*args):pass
        def sendmail(self,src,dst,data):
            assert dst==['sink@example.invalid'] and b'.xml' in data
            sent.append(data)
    with server.closing(g.db(server.tenant(a))) as c:
        dispatch.deliver(c,Sink);dispatch.deliver(c,Sink)
    assert len(sent)==1
    print('OK · lokaler SMTP-Transport mit Testdouble, genau eine Übergabe')
    assert len(snap()['outbox'])==1
    eml=call('download',type='outbox',key=number)
    assert call('mail',_file=g.enc(eml))['job']==j
    assert call('mail',_file=g.enc(eml.replace(b'test@example.invalid',b'other@example.invalid')))['job']==''
    from email.parser import BytesParser
    from email import policy
    assert {a.get_content_type() for a in BytesParser(policy=policy.default).parsebytes(eml).iter_attachments()}=={'application/pdf','application/xml'}
    pdf_test=call('download',type='pdf',key=number)
    extracted=subprocess.check_output(['pdftotext','-','-'],input=pdf_test).decode()
    assert number in extracted and '149,35 EUR' in extracted and 'Keine Zahlungsaufforderung' in extracted
    mid=call('mail',_file=g.enc(eml))['id']
    must_fail(lambda:call('reply',id=mid,text='Test'))
    call('assign',id=mid,job=j)
    rid=call('reply',id=mid,text='Entwurf')
    assert b'X-Unsent: 1' in call('download',type='drafts',key=rid)
    print('OK · PDF-Inhalt, XML und PDF als Anlagen, Antwort nur nach Zuordnung')
    print('OK · Freigabe, UBL-Summe, Rundung, EML-Ausgang, Absenderabgleich')
    bank='ID;Datum;Betrag;Waehrung;Verwendungszweck\n'
    pay=lambda blob:call('bank',_file=g.enc((bank+blob).encode()))
    bad='01;'+now+';12,00;EUR;'+number+'\n'
    good='02;'+now+';149,35;EUR;'+number+'\n'
    pay(bad);assert not snap()['paid']
    pay(good);pay(good);assert len(snap()['paid'])==1
    must_fail(lambda:pay(good.replace('149','148')))
    print('OK · Fehlbetrag offen, Vollzahlung, Doppelimport und ID-Konflikt')
    call('sub',job=j,amount='59',plan='Basis',seats='1',start=now,end=later)
    call('seat',job=j,email=party['email'])
    must_fail(lambda:call('seat',job=j,email='z@example.invalid'))
    call('tick');call('tick');assert len(snap()['invoice'])==2
    subnum=next(k for k in snap()['invoice'] if k!=number)
    pay('03;'+now+';20,00;EUR;'+subnum+'\n')
    must_fail(lambda:call('allocate',booking='03',number=number))
    call('allocate',booking='03',number=subnum)
    must_fail(lambda:call('allocate',booking='03',number=subnum))
    assert snap()['invoice'][subnum]['balance']==5021
    pay('04;'+now+';51,00;EUR;'+subnum+'\n')
    must_fail(lambda:call('allocate',booking='04',number=subnum))
    pay('05;'+now+';50,21;EUR;'+subnum+'\n')
    assert snap()['invoice'][subnum]['balance']==0 and len(snap()['paid'])==2
    print('OK · Teilzahlung, Restzahlung, Doppelbuchung, Überzahlung und Fehlzuordnung')
    call('cancel',job=j);assert not snap()['subscriptions'][j]['active']
    print('OK · Abo, Sitzlimit, wiederholter Monatslauf und Kündigung')
    for i,amount in enumerate(['15','30','25']):
        p='Testbetrieb '+str(i)
        call('partner',firm=p,trade='Malerarbeiten',region='Neuwied',slots='2',end=later,proof='Testfreigabe 123')
        call('price',firm=p,date=now,amount=amount,region='Neuwied',item='Anstrich',unit='m²')
    assert len(call('match',job=j))==3
    assert call('median',trade='Malerarbeiten',region='Neuwied',item='Anstrich',unit='m²')['Interner Median EUR netto']=='25'
    for state in ['Offen','Einigung']:
        call('round',job=j,firm=p,amount='456',state=state,date=now,note='Test')
        call('tick');assert len(snap()['tasks'])==int(state=='Offen')
    call('channel',source='Kleinanzeigen',amount='110',leads='8');assert snap()['budget']=='390.00'
    print('OK · Bieter, Median, Verhandlung, Wiedervorlage und Budget')
    example={'notices':[{'buyer-country':code,'publication-number':str(n)+'-2026','notice-title':'Test'} for n,code in enumerate(['DEU','BEL','USA'])]}
    assert call('ted',_file=g.enc(json.dumps(example).encode()))['importiert']==2
    print('OK · TED-Testimport und Länderfilter')
    ga=b'<GAEB xmlns="http://www.gaeb.de/GAEB_DA_XML/DA83/3.3"><Award><DP>83</DP><BoQ><BoQBody><BoQCtgy RNoPart="1"><Itemlist><Item ID="p1" RNoPart="2"><Qty>1.5</Qty><QU>m</QU><Description><OutlineText>Rohr</OutlineText></Description></Item></Itemlist></BoQCtgy></BoQBody></BoQ></Award></GAEB>'
    offer=call('gaeb',_file=g.enc(ga),prices='{"p1":"1.11"}')
    assert call('gaeb',_file=g.enc(offer))[0]['gesamt']=='1.67'
    must_fail(lambda:call('gaeb',_file=g.enc(b'<!DOCTYPE GAEB>'+ga)))
    print('OK · GAEB-Testposition X83/X84 und DTD-Sperre')
    pdf=io.BytesIO();canvas=Canvas(pdf);canvas.drawString(55,700,'Grundriss EG 1:50 Malerarbeiten Anstrich 85 m2');canvas.save()
    info=call('analysis',_file=g.enc(pdf.getvalue()))
    assert info['Positionen'][0]['qty']=='85' and info['Planangaben'] and info['Vorschläge'][0]['Gewerk']=='Malerarbeiten'
    pic=Image.new('RGB',(1400,240),'white')
    ImageDraw.Draw(pic).text((40,60),'Malerarbeiten 120 m2',font=ImageFont.truetype('DejaVuSans.ttf',64),fill='black')
    blob=io.BytesIO();pic.save(blob,'PNG');scan=call('analysis',_file=g.enc(blob.getvalue()))
    assert '120' in scan['Textauszug']
    print('OK · PDF, KI-Gewerkevorschlag, Plantext, OCR',scan['Textauszug'])
    (path/'doc.pdf').write_bytes(pdf.getvalue())
    def openssl(x):subprocess.run(['openssl']+x.split(),cwd=path,capture_output=True,check=True)
    openssl('req -x509 -newkey rsa:2048 -nodes -days 1 -keyout test.key -out test.pem -subj /CN=Gewerkora-Synthetic')
    os.environ.update(GW_TEST_KEY=str(path/'test.key'),GW_TEST_CERT=str(path/'test.pem'),GW_CA_FILE=str(path/'test.pem'))
    with server.closing(g.db(server.tenant(a))) as c:
        dispatch.sign_test(c,j,path/'doc.pdf',path/'doc.p7s')
    os.environ['GW_CA_FILE']=str(path/'test.pem')
    verify=lambda raw:call('signature',job=j,_file=g.enc(raw),signature=g.enc((path/'doc.p7s').read_bytes()))
    must_fail(lambda:verify(pdf.getvalue()+b'changed'))
    print('OK · CMS mit temporärem Testzertifikat und geänderter PDF')
    key=Fernet.generate_key();source=server.tenant(a);out=path/'test.enc'
    g.backup(source,out,key)
    must_fail(lambda:g.restore(out,path/'invalid.db',Fernet.generate_key()))
    os.environ.update(GW_BACKUP_KEY=key.decode(),GW_TENANT=a)
    sys.argv=['server.py','drill',str(out)];server.main()
    must_fail(lambda:g.restore(out,source,key))
    print('OK · verschlüsselte Sicherung, falscher Schlüssel, Wiederherstellung und Überschreibschutz')
    http=server.ThreadingHTTPServer(('127.0.0.1',0),server.Handler)
    server.HOST='127.0.0.1:'+str(http.server_port);server.ORIGIN='http://'+server.HOST
    threading.Thread(target=http.serve_forever,daemon=True).start()
    try:
        assert b'Gewerkora' in urllib.request.urlopen(server.ORIGIN).read()
        for token,origin,expected in [(a,server.ORIGIN,200),(b,server.ORIGIN,200),('bad',server.ORIGIN,403),(a,'https://example.invalid',403)]:
            req=urllib.request.Request(server.ORIGIN+'/api',data=b'{"op":"snapshot","data":{}}',headers={'Content-Type':'application/json','Authorization':'Bearer '+token,'Origin':origin})
            try:
                result=urllib.request.urlopen(req);assert expected==result.status
                assert (j in json.load(result)['ok']['jobs'])==(token==a)
            except urllib.error.HTTPError as ex:assert ex.code==expected
    finally:http.shutdown();http.server_close()
    from concurrent.futures import ThreadPoolExecutor
    with ThreadPoolExecutor(8) as pool:
        list(pool.map(lambda i:server.call(a if i%2 else b,'tick',{}),range(100)))
    assert len(snap()['invoice'])==2 and not server.call(b,'snapshot',{})['invoice']
    print('OK · 100 Aufgabenläufe, 8 Threads, zwei Mandanten, keine doppelten Rechnungen')
    print('OK · HTTP mit zwei Mandanten, falschem Schlüssel und fremder Herkunft')
if __name__=='__main__':
    with tempfile.TemporaryDirectory() as folder:suite(Path(folder))
