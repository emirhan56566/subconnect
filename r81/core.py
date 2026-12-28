import os,sqlite3,json,re,base64,hashlib,statistics,io,csv,secrets,subprocess,tempfile
from pathlib import Path
from datetime import date,datetime,timedelta,timezone
from zoneinfo import ZoneInfo
from cryptography.fernet import Fernet
from billing import invoice,letter,cents,money,parse_mail,email_ok
from analysis80 import analyse,gaeb,read_document
BASE=Path(__file__).parent
def today():return datetime.now(ZoneInfo('Europe/Berlin')).date()
def digest(b):return hashlib.sha256(b).hexdigest()
def enc(b):return base64.b64encode(b).decode()
def yearmonth(d):return str(d)[:7]
def validcode(k):
    if not re.fullmatch(r'(AU|AN)-\d{4}-\d{6,}',k):raise ValueError('Aktenzeichen AU-2026-000001 oder AN-2026-000001 erforderlich')
    return k
def clean(x):
    return ' '.join(x.casefold().split())
def db(path):
    c=sqlite3.connect(path,timeout=10,isolation_level='IMMEDIATE')
    c.executescript('''pragma trusted_schema=OFF;
    create table if not exists records(kind text,k text,payload text,primary key(kind,k));
    create table if not exists log(seq integer primary key,at text,kind text,k text,hash text);
    ''')
    return c
def get(c,t,k):
    if hasattr(c,"read"):return c.read(t,k)
    row=c.execute('select payload from records where kind=? and k=?',(t,k)).fetchone()
    return json.loads(row[0]) if row else {}
def allof(c,t):
    if hasattr(c,"items"):return c.items(t)
    return {k:json.loads(p) for k,p in c.execute('select k,payload from records where kind=? order by rowid desc',(t,))}
def save(c,t,k,data,replace=False):
    raw=json.dumps(data,ensure_ascii=False,allow_nan=False)
    if not replace and get(c,t,k):raise ValueError('Eintrag bereits vorhanden · '+k)
    if hasattr(c,'put'):
        c.put(t,k,raw,datetime.now(timezone.utc).isoformat(),digest(raw.encode()),replace)
        return k
    c.execute('insert or replace into records values(?,?,?)',(t,k,raw))
    c.execute('insert into log(at,kind,k,hash) values(?,?,?,?)',(datetime.now(timezone.utc).isoformat(),t,k,digest(raw.encode())))
    return k
def issue(c,j,amount,desc,service,ref):
    if get(c,'billed',ref):raise ValueError('Bereits abgerechnet')
    buyer=get(c,'jobs',j);seller=get(c,'profile','self')
    if not j.startswith('AU-') or not buyer or not seller:raise ValueError('Auftrag und Rechnungsaussteller erforderlich')
    if ref.startswith('case:') and not get(c,'handover',j):raise ValueError('Zuerst Pilotübergabe dokumentieren')
    num='TEST-'+str(today().year)+'-'+str(len(allof(c,'invoice'))+1).zfill(6)
    inv=invoice(num,j,seller,buyer,amount,service,desc,today())
    save(c,'invoice',num,inv);save(c,'billed',ref,{'number':num})
    return num
def allocate(c,key,number):
    record=get(c,'bank',key);bill=get(c,'invoice',number)
    if not record or not bill or record.get('number') or get(c,'paid',number):raise ValueError('Umsatz oder Rechnung nicht offen')
    row=record['row']
    if row['Waehrung']!='EUR' or not date.fromisoformat(bill['issued'])<=date.fromisoformat(row['Datum'])<=today():raise ValueError('Datum und Währung prüfen')
    if set(re.findall(r'\bTEST-\d{4}-\d{6}\b',row['Verwendungszweck']))!={number}:raise ValueError('Keine eindeutige Rechnungsnummer')
    amount=cents(row['Betrag'])
    balance=bill['total']-get(c,'received',number).get('amount',0)
    if amount>balance:raise ValueError('Überzahlung separat prüfen')
    save(c,'received',number,dict(amount=bill['total']-balance+amount),True)
    if amount==balance:save(c,'paid',number,dict(id=key,date=row['Datum']))
    status='Testzahlung zugeordnet' if amount==balance else 'Teilzahlung bestätigt'
    save(c,'bank',key,dict(row=row,number=number,status=status,amount=amount),True)
    return status

def import_bank(c,data):
    r=csv.DictReader(io.StringIO(data.decode('utf-8-sig')),delimiter=';')
    if r.fieldnames!=['ID','Datum','Betrag','Waehrung','Verwendungszweck']:raise ValueError('CSV-Kopf prüfen')
    outcomes={}
    for row in r:
        key=row['ID'].strip()
        if not key or None in row or not all(row.values()):raise ValueError('Ungültige Buchungszeile')
        if get(c,'bank',key):
            if get(c,'bank',key)['row']!=row:raise ValueError('Buchungs-ID mit abweichenden Daten')
            outcomes[key]='Bereits importiert';continue
        numbers=set(re.findall(r'\bTEST-\d{4}-\d{6}\b',row['Verwendungszweck']))
        number=next(iter(numbers)) if len(numbers)==1 else ''
        inv=get(c,'invoice',number)
        save(c,'bank',key,dict(row=row,status='Manuell prüfen',date=row['Datum'],betrag=row['Betrag'],currency=row['Waehrung'],reference=row['Verwendungszweck'][:240]))
        outcomes[key]='Manuell prüfen'
        if inv and not get(c,'paid',number) and row['Waehrung']=='EUR' and not row['Betrag'].startswith('-'):
            balance=inv['total']-get(c,'received',number).get('amount',0)
            if cents(row['Betrag'])==balance and date.fromisoformat(inv['issued'])<=date.fromisoformat(row['Datum'])<=today():
                outcomes[key]=allocate(c,key,number)
    return outcomes

def intake(c,raw):
    key=digest(raw);m=parse_mail(raw,{k:v['email'] for k,v in allof(c,'jobs').items()})
    if not get(c,'mail',key):save(c,'mail',key,dict(**m,raw=enc(raw)))
    return {**m,'id':key}
def tick(c):
    month=yearmonth(today());created=[]
    for k,v in allof(c,'subscriptions').items():
        ref='sub:'+k+':'+month
        if not v['active'] or not v['start']<=str(today())<=v['end'] or get(c,'billed',ref):continue
        created.append(issue(c,k,v['amount'],'Lizenz '+v['plan']+' · '+month,str(today()),ref))
    for k,v in allof(c,'invoice').items():
        if v['due']<str(today()) and not get(c,'paid',k) and not get(c,'tasks','due:'+k):
            created.append(save(c,'tasks','due:'+k,dict(job=v['job'],action='Zahlung prüfen',due=v['due'])))
    for k,v in allof(c,'rounds').items():
        if v['date']<=str(today()) and not get(c,'tasks','bid:'+k) and v['state']=='Offen':
            created.append(save(c,'tasks','bid:'+k,dict(job=v['job'],action='Verhandlung prüfen · '+v['firm'],due=v['date'])))
    for k,v in allof(c,'approved').items():
        if not get(c,'outbox',k) and not get(c,'paid',k):created.append(save(c,'outbox',k,{'eml':enc(letter(get(c,'invoice',k))),'state':'Testausgang'}))
    return {'Neu':created,'Versand':'Nur lokaler Testausgang'}
def ask(c,op,d,raw=b''):
    def f(k):
        x=d.get(k,'').strip()
        if not x or len(x)>4000 or '\x00' in x:raise ValueError('Bitte Feld prüfen · '+k)
        return x
    def job():
        k=validcode(f('job'))
        if not get(c,'jobs',k):raise ValueError('Auftrag zuerst anlegen oder importieren')
        return k
    if op=='profile':
        values={k:f(k) for k in ('name','street','zip','city','email','vat','phone','iban','color')}
        if not re.fullmatch('#[0-9a-fA-F]{6}',values['color']):raise ValueError('Farbcode prüfen')
        email_ok(values['email'])
        if not re.fullmatch('DE[0-9]{20}',values['iban']):raise ValueError('Deutsches Testkonto erforderlich')
        if raw:
            from PIL import Image
            im=Image.open(io.BytesIO(raw))
            if im.format not in ('JPEG','PNG') or im.width*im.height>2000000:raise ValueError('Kleines PNG/JPG wählen')
            im.thumbnail((300,100));b=io.BytesIO();im.convert('RGBA').save(b,'PNG');values['logo']=enc(b.getvalue())
        else:values['logo']=get(c,'profile','self').get('logo','')
        return save(c,'profile','self',values,True)
    if op=='jobs':
        data={k:f(k) for k in ('name','street','zip','city','email','trade','region')}
        email_ok(data['email']);return save(c,'jobs',validcode(f('job')),data)
    if op=='importcase':
        j=job()
        if not j.startswith('AU-') or len(raw)>1024:raise ValueError('Auftragsdatei prüfen')
        item=json.loads(raw)
        if item.get('schema')!='gw-pilot-80' or item.get('job')!=j or any(item.get(k) is not True for k in ['proof','report']):raise ValueError('Zuordnung oder Abschluss unvollständig')
        return save(c,'imports',j,dict(checksum=digest(raw),date=str(today()),status='Unsigniert · separat prüfen'))
    if op=='handover':
        j=job()
        if f('status')!='Geprüft' or len(f('proof'))<10:raise ValueError('Nachweis und Prüfergebnis erforderlich')
        return save(c,'handover',j,dict(proof=f('proof'),date=str(today())))
    if op=='invoice':return issue(c,job(),cents(f('amount')),f('desc'),f('date'),'case:'+job())
    if op=='approve':
        num=f('number');inv=get(c,'invoice',num)
        if not inv or f('email').lower()!=inv['buyer']['email'].lower() or get(c,'paid',num):raise ValueError('Offene Rechnung und passenden Empfänger prüfen')
        save(c,'approved',num,{'checksum':digest(inv['xml'].encode())});return tick(c)
    if op=='allocate':return allocate(c,f('booking'),f('number'))
    if op=='bank':return import_bank(c,raw)
    if op=='mail':return intake(c,raw)
    if op=='reply':
        from billing import reply_test
        m=get(c,'mail',f('id'));j=m.get('job','')
        draft=reply_test(m,j,get(c,'profile','self').get('email',''),get(c,'jobs',j).get('email',''),f('text'))
        return save(c,'drafts',digest(draft),dict(job=j,subject=m['subject'],eml=enc(draft)))
    if op=='assign':
        k=f('id');m=get(c,'mail',k)
        if not m:raise ValueError('Nachricht fehlt')
        return save(c,'mail',k,{**m,'job':job(),'status':'Bestätigt'},True)
    if op=='sub':
        j=job();start=date.fromisoformat(f('start'));end=date.fromisoformat(f('end'))
        if end<start or not 1<=int(f('seats'))<=10000:raise ValueError('Laufzeit und Plätze prüfen')
        return save(c,'subscriptions',j,dict(start=str(start),end=str(end),amount=cents(f('amount')),plan=f('plan'),seats=int(f('seats')),active=True))
    if op=='cancel':
        j=job();v=get(c,'subscriptions',j)
        if not v:raise ValueError('Kein Abo')
        return save(c,'subscriptions',j,{**v,'active':False},True)
    if op=='seat':
        j=job();v=get(c,'subscriptions',j)
        if not v.get('active') or not v['start']<=str(today())<=v['end'] or sum(x['job']==j for x in allof(c,'seats').values())>=v['seats']:raise ValueError('Lizenz inaktiv oder alle Plätze belegt')
        return save(c,'seats',j+' / '+email_ok(f('email')),dict(job=j))
    if op=='tick':return tick(c)
    if op=='analysis':return analyse(read_document(raw) if raw else f('text'))
    if op=='gaeb':return gaeb(raw,json.loads(d['prices']) if d.get('prices') else None)
    if op=='partner':
        k=clean(f('firm'));until=date.fromisoformat(f('end'))
        if len(f('proof'))<10 or int(f('slots'))<0:raise ValueError('Freigabe und Kapazität prüfen')
        return save(c,'partners',k,dict(firm=f('firm'),trade=f('trade'),region=f('region'),slots=int(f('slots')),end=str(until),proof=f('proof')),True)
    if op=='match':
        v=get(c,'jobs',job());result=[]
        for p in allof(c,'partners').values():
            if p['slots']<1 or p['end']<str(today()) or clean(p['trade'])!=clean(v['trade']):continue
            local=clean(p['region'])==clean(v['region'])
            result.append(dict(Betrieb=p['firm'],Ort=p['region'],Ortsgleich=local,Kapazität=p['slots']))
        return sorted(result,key=lambda r:(not r['Ortsgleich'],-r['Kapazität'],r['Betrieb']))
    if op=='round':
        j=job();p=clean(f('firm'));v=get(c,'partners',p);state=f('state')
        if not v or clean(v['trade'])!=clean(get(c,'jobs',j)['trade']) or v['end']<str(today()) or v['slots']<1 or state not in ['Offen','Abgelehnt','Einigung']:raise ValueError('Freigabe, Status und Gewerk prüfen')
        k=j+' / '+p;prev=get(c,'rounds',k)
        if prev and prev['state']!='Offen':raise ValueError('Verhandlung beendet')
        rev=prev.get('rev',0)+1
        data=dict(job=j,firm=p,amount=cents(f('amount')),date=str(date.fromisoformat(f('date'))),state=state,note=f('note'),rev=rev)
        save(c,'history',k+' / '+str(rev),data)
        return save(c,'rounds',k,data,True)
    if op=='price':
        v=get(c,'partners',clean(f('firm')))
        if not v:raise ValueError('Betrieb fehlt')
        when=date.fromisoformat(f('date'))
        if when>today():raise ValueError('Datum liegt in der Zukunft')
        return save(c,'prices',secrets.token_hex(8),dict(firm=clean(f('firm')),date=str(when),trade=clean(v['trade']),region=clean(f('region')),item=clean(f('item')),unit=clean(f('unit')),net=cents(f('amount'))))
    if op=='median':
        tag={k:clean(f(k)) for k in ['trade','region','item','unit']}
        by={}
        for p in allof(c,'prices').values():
            if all(p[k]==v for k,v in tag.items()) and p['date']>=str(today()-timedelta(days=365)) and p['date']>by.get(p['firm'],{}).get('date',''):by[p['firm']]=p
        return {'Betriebe':len(by),'Interner Median EUR netto':str(statistics.median([DecimalSafe(p['net']) for p in by.values()])/100) if len(by)>=3 else 'Mindestens drei Betriebe erforderlich'}
    if op=='channel':
        if int(f('leads'))<0:raise ValueError('Anfragen müssen positiv sein')
        return save(c,'campaigns',f('source'),dict(cost=cents(f('amount')),leads=int(f('leads'))),True)
    if op=='signature':return verify_signature(c,job(),raw,base64.b64decode(flong(d,'signature'),validate=True))
    if op=='snapshot':return snapshot(c)
    raise ValueError('Unbekannte Aktion')
from decimal import Decimal as DecimalSafe
def flong(d,k):return d[k]

def verify_signature(c,j,raw,sig):
    ca=os.environ.get('GW_CA_FILE')
    if not ca:raise ValueError('Vertrauensanker GW_CA_FILE fehlt. Signatur bleibt offen.')
    if not raw.startswith(b'%PDF-'):raise ValueError('Original-PDF erforderlich')
    with tempfile.TemporaryDirectory() as tmp:
        base=Path(tmp);(base/'contract.pdf').write_bytes(raw);(base/'signature.p7s').write_bytes(sig)
        r=subprocess.run(['openssl','cms','-verify','-binary','-inform','DER','-in',str(base/'signature.p7s'),'-content',str(base/'contract.pdf'),'-CAfile',ca,'-no-CApath','-no-CAstore','-signer',str(base/'signer.pem'),'-out',os.devnull],capture_output=True,timeout=10)
        if r.returncode:raise ValueError('Signatur, Inhalt oder Kette ungültig')
        cert=(base/'signer.pem').read_bytes()
    result=dict(job=j,pdf=digest(raw),signer=digest(cert),signature=digest(sig),status='CMS geprüft. Identität, Vertretung und Form offen.')
    save(c,'checks',j+'/'+digest(sig),dict(**result,original=enc(raw),p7s=enc(sig)))
    return result

def snapshot(c):
    result={}
    for t in ['profile','jobs','imports','handover','invoice','approved','bank','paid','mail','drafts','outbox','subscriptions','seats','partners','history','prices','tasks','checks','campaigns','public','referrals']:
        result[t]={k:{a:b for a,b in v.items() if a not in ['original','p7s','eml','raw','xml','seller','buyer','proof','iban','row']} for k,v in allof(c,t).items()}
    for k,s in result['invoice'].items():
        s['received']=get(c,'received',k).get('amount',0)
        s['balance']=s['total']-s['received']
        s['status']='Bezahlt' if k in result['paid'] else 'Überfällig' if s['due']<str(today()) else 'Teilbezahlt' if s['received'] else 'Offen'
    result['tasks']={k:v for k,v in result['tasks'].items() if not (k.startswith('due:') and k[4:] in result['paid']) and not (k.startswith('bid:') and get(c,'rounds',k[4:]).get('state')!='Offen')}
    for k,v in result['campaigns'].items():v['CPL']=money(round(v['cost']/v['leads'])) if v['leads']>0 else '–'
    result['budget']=money(50000-sum(v['cost'] for v in result['campaigns'].values()))
    return result

def backup(path,target,key):
    if target.exists():raise ValueError('Sicherung existiert')
    with tempfile.TemporaryDirectory() as tmp:
        src=sqlite3.connect(path);dest=sqlite3.connect(tmp+'/copy')
        try:src.backup(dest)
        finally:src.close();dest.close()
        with target.open('xb') as f:f.write(Fernet(key).encrypt(Path(tmp+'/copy').read_bytes()))
def restore(archive,path,key):
    data=Fernet(key).decrypt(archive.read_bytes())
    with path.open('xb') as f:f.write(data)
    c=sqlite3.connect(path)
    try:
        if c.execute('pragma integrity_check').fetchone()!=('ok',):raise ValueError('Integrität fehlerhaft')
        return c.execute('select count(*) from records').fetchone()[0]
    finally:c.close()
