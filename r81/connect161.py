"""Read-only imports. No outbound mail or public listing writes."""
import os, json, ssl, re
from http.client import HTTPSConnection
from contextlib import closing
import billing
from datetime import datetime,timedelta
from zoneinfo import ZoneInfo
COUNTRIES='DEU AUT CHE FRA LUX BEL NLD DNK POL CZE'.split()

def digest_notices(items):
    found={}
    for x in items:
        if not isinstance(x,dict):continue
        code=str(x.get('publication-number',''))
        countries=x.get('buyer-country',[])
        if isinstance(countries,str):countries=[countries]
        country=next((k for k in countries or [] if k in COUNTRIES),None)
        title=x.get('notice-title')
        if isinstance(title,dict):title=title.get('deu') or title.get('de') or next(iter(title.values()),'')
        if isinstance(title,list):title=next(iter(title),'')
        if not country or not isinstance(title,str) or not title.strip() or not re.fullmatch(r'\d{1,8}-\d{4}',code):continue
        dates=x.get('deadline-receipt-tender-date-lot') or []
        if isinstance(dates,str):dates=[dates]
        deadlines=sorted({d[:10] for d in dates if isinstance(d,str) and re.match(r'^\d{4}-\d{2}-\d{2}',d)})
        found[code]=dict(country=country,Fristen=deadlines,Veröffentlichung=str(x.get('publication-date',''))[:10],title=title.strip()[:500],url='https://ted.europa.eu/de/notice/-/detail/'+code)
    return found

def ted():
    now=datetime.now(ZoneInfo('Europe/Berlin')).date()
    body={'query':'buyer-country IN ('+' '.join(COUNTRIES)+f') AND publication-date >= {now-timedelta(days=7):%Y%m%d} AND deadline-receipt-tender-date-lot >= {now:%Y%m%d} AND form-type = competition','fields':['publication-number','buyer-country','notice-title','publication-date','deadline-receipt-tender-date-lot'],'page':1,'limit':100,'scope':'ACTIVE','paginationMode':'PAGE_NUMBER'}
    with closing(HTTPSConnection('api.ted.europa.eu',timeout=14,context=ssl.create_default_context())) as c:
        c.request('POST','/v3/notices/search',json.dumps(body),{'Content-Type':'application/json','Accept':'application/json'})
        r=c.getresponse()
        if r.status!=200:raise ValueError('TED antwortet mit HTTP '+str(r.status)+'. JSON-Import bleibt verfügbar.')
        raw=r.read(4000001)
    if len(raw)>4000000:raise ValueError('TED-Antwort zu groß')
    rows=json.loads(raw).get('notices')
    if not isinstance(rows,list):raise ValueError('TED-Format prüfen')
    return digest_notices(rows)

def sync(op,store,db,g):
    if op=='zoho161':
        if os.getenv('GW_IMAP_HOST') not in ('imap.zoho.eu','imappro.zoho.eu','imap.zoho.com','imappro.zoho.com') or os.getenv('GW_TEST_INBOX')!='enabled' or not all(os.getenv(k) for k in ['GW_IMAP_USER','GW_IMAP_PASSWORD']):
            raise ValueError('Kein Zoho-Testpostfach verbunden. EML in Postfach importieren oder Testkonto serverseitig einrichten.')
        rows=[];size=0
        for raw in billing.inbox():
            size+=len(raw)
            if size>20000000:raise ValueError('Testpostfach auf höchstens 20 MB je Lauf verkleinern.')
            rows.append(raw)
        with store.session(db) as c:
            new=matched=0
            for raw in rows:
                if g.get(c,'mail',g.digest(raw)):continue
                matched+=bool(g.intake(c,raw)['job']);new+=1
            return dict(neu=new,Zuordnungsvorschläge=matched,Prüfliste=new-matched)
    if op!='ted161':raise PermissionError
    items=ted()
    with store.session(db) as c:
        changed=0
        for key,row in items.items():
            if g.get(c,'public',key)!=row:
                g.save(c,'public',key,row);changed+=1
    return dict(geprüft=len(items),neu_oder_geändert=changed,Hinweis='Letzte sieben Tage, erste 100 Treffer · Fristen im Original prüfen. Nur interner Bestand.')
