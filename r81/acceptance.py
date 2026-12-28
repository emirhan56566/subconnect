from datetime import timedelta
from pathlib import Path
import tempfile,io,base64,json
from reportlab.pdfgen.canvas import Canvas
import core as g,server

def run(root,export=False):
    server.DATA=Path(root)
    a=server.bootstrap();b=server.bootstrap()
    def user(k):
        return lambda op,**data:server.call(k,op,data)
    def denied(fn,*args,**data):
        try:fn(*args,**data)
        except (ValueError,PermissionError):return
        raise AssertionError(str(args))
    def pdf(name):
        buf=io.BytesIO();p=Canvas(buf);p.drawString(55,660,name);p.save()
        return g.enc(buf.getvalue())
    now=str(g.today());end=str(g.today()+timedelta(days=60))
    admin=user(a);other=user(b)
    def member(name,role):
        return admin('member',email=name+'@example.invalid',role=role,end=end)['Einmalsicht']
    sales_key=member('lisa','Vertrieb')
    sales=user(sales_key);pm=user(member('deniz','Projektleitung'));fin=user(member('kim','Buchhaltung'));ads=user(member('max','Marketing'))
    denied(member,'lisa','Vertrieb');denied(member,'tom','Inhaber')
    denied(user(g.digest(b.encode())+'.'+sales_key.split('.')[1]),'snapshot')
    denied(sales,'member');denied(fin,'jobs');denied(ads,'download',type='pdf',key='test')
    assert not other('snapshot')['members']
    print('Team · Rollen, Rechte, Fremdmandant und Doppelanlage geprüft')
    j='AU-2026-000001';party=dict(name='Muster GmbH',street='Testweg 1',zip='56566',city='Neuwied',email='test@example.invalid')
    admin('profile',**party,phone='123',vat='DE000000000',iban='DE'+'0'*20,color='#125544')
    sales('jobs',**party,job=j,trade='Malerarbeiten',region='Neuwied')
    ads('channel',source='Kleinanzeigen',amount='110',leads='8')
    denied(ads,'channel',source='Andere',amount='391',leads='1')
    def ad(stage):ads('ad',code='K01',source='Kleinanzeigen',title='Malerarbeiten Neuwied',stage=stage,end=end)
    ad('Pausiert');denied(ads,'attribution',code='K01',job=j)
    ad('Aktiv');ads('attribution',code='K01',job=j);denied(ads,'attribution',code='K01',job=j)
    ads('metrics',code='K01',views='1000',clicks='50');assert ads('snapshot')['ads']['K01']['CTR']=='5.0 %'
    denied(ads,'metrics',code='K01',views='4',clicks='5')
    assert not ads('snapshot')['jobs']
    def firm(n,expires=end):
        sales('partner',firm=n,trade='Malerarbeiten',slots='1',region='Neuwied',end=end,proof='Fiktiver Nachweis')
        sales('contact',firm=n,name='Testleitung',email=n+'@example.invalid',certificate='Muster',end=expires)
    firm('Alpha');firm('Beta');firm('Gamma','2020-01-01')
    sales('pipeline',job=j,firm='Alpha',phase='Rückfrage',date=now,note='Menge klären')
    assert len(sales('match',job=j))==2
    print('Fachbetriebe · Kontakte, Ablaufdatum, Eignung und Statusverlauf geprüft')
    sales('tender',job=j,text='Wand;10,5;m²\nTür;2;Stück',end=end)
    denied(sales,'bid',job=j,firm='Alpha',rates='1')
    denied(sales,'bid',job=j,firm='Gamma',rates='1;1')
    sales('bid',job=j,firm='Alpha',rates='12,50;70')
    sales('bid',job=j,firm='Beta',rates='12;80')
    assert sales('compare',job=j)[0]['total']==27125
    choice=dict(job=j,firm='Alpha',note='Vollständig, günstigster Testpreis')
    denied(sales,'award',**choice);pm('award',**choice);denied(pm,'award',**choice)
    assert pm('snapshot')['partners']['alpha']['slots']==0
    print('Ausschreibung · Mengen, unvollständiges Angebot, Preisspiegel, Auswahl und Reservierung geprüft')
    doc=dict(job=j,title='Abschlussnachweis')
    denied(sales,'upload',**doc,_file=g.enc(b'not pdf'))
    first=pm('upload',**doc,_file=pdf('Erste Fassung'))
    def check(actor,k):actor('review',docid=k,choice='Freigegeben',note='Musterprüfung')
    denied(check,pm,first)
    second=pdf('Zweite Fassung');last=sales('upload',**doc,_file=second)
    denied(check,pm,first);denied(sales,'upload',**doc,_file=second)
    assert fin('download',type='docs',key=last)==base64.b64decode(second)
    print('Dokumente · Versionierung, Dubletten, zweite Person und Download geprüft')
    cal=dict(job=j,docid=last,value='10000',fixed='200',rate='4',date=now,note='Testvereinbarung')
    pm('handover',job=j,proof='Abnahme im Test',status='Geprüft')
    denied(fin,'commission',**cal);check(pm,last);denied(sales,'commission',**cal)
    n=fin('commission',**cal);denied(fin,'commission',**cal)
    assert fin('snapshot')['invoice'][n]['total']==71400
    fin('approve',number=n,email=party['email'])
    eml=fin('download',type='outbox',key=n)
    mid=sales('mail',_file=g.enc(eml))['id']
    denied(sales,'archive',id=mid)
    sales('assign',id=mid,job=j);sales('archive',id=mid);denied(sales,'archive',id=mid)
    sales('followup',id=mid,date=now,note='Antwort');sales('resolve',id=mid);assert sales('snapshot')['mail'][mid]['closed']
    rid=sales('reply',id=mid,text='Rückfrage beantwortet')
    assert b'X-Unsent: 1' in sales('download',type='drafts',key=rid)
    print('Postfach · EML, Zuordnung, PDF-Ablage und Entwurf geprüft')
    def pay(i,x):fin('bank',_file=g.enc(('ID;Datum;Betrag;Waehrung;Verwendungszweck\n'+i+';'+now+';'+x+';EUR;'+n+'\n').encode()))
    pay('1','200');fin('allocate',booking='1',number=n)
    assert ads('snapshot')['ads']['K01']['Bezahlt']==0
    pay('2','514');assert b'714,00' in fin('statement')
    assert not sales('snapshot')['invoice'] and not fin('snapshot')['mail']
    print('Finanzen · Freigabesperre, 600 netto, 714 brutto, Restzahlung und Journal geprüft')
    results=ads('snapshot')
    assert results['budget']=='390.00' and results['campaigns']['Kleinanzeigen']['Nach_Werbung_EUR']=='490.00' and results['ads']['K01']['Bezahlt']==1
    print('Marketing · 500 EUR Limit, Anzeigenstatus, eindeutige Quelle und bezahlter Umsatz geprüft')
    if export:
        return {r['role']:r for r in [fn('snapshot') for fn in [admin,pm,sales,fin,ads]]}
    admin('revoke',memberid=g.digest(sales_key.encode()))
    denied(sales,'snapshot');denied(sales,'download',type='docs',key=last)
    print('Team · Sperre auf bestehenden Zugang und Download sofort wirksam')
if __name__=='__main__':
    with tempfile.TemporaryDirectory() as root:run(root)
