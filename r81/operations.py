"""Role checks and case workflow for the private pilot."""
from datetime import date,timedelta
from decimal import Decimal,ROUND_HALF_UP
from email import policy
from email.parser import BytesParser
import secrets,re,json,base64,io,csv
import core as g
from core import get,save,allof,today,digest,clean,cents,money,email_ok

MODULES={
'Akten':('jobs importcase handover','jobs imports handover'),
'Dokumente':('upload review','docs'),
'Fachbetriebe':('partner contact pipeline match price median','partners contacts pipeline prices'),
'Angebote':('analysis gaeb ted round tender bid compare award','history public tenders bids awards'),
'Marketing':('channel ad attribution metrics','campaigns ads referrals'),
'Postfach':('mail assign reply archive followup resolve','mail drafts'),
'Finanzen':('invoice approve bank allocate commission statement','invoice approved bank outbox paid'),
'Team':('member revoke','members events'),
'Leitung':('tick signature profile seat sub cancel','tasks checks profile seats subscriptions')}
ROLES={'Vertrieb':['Akten','Dokumente','Fachbetriebe','Angebote','Postfach'],
       'Buchhaltung':['Akten','Dokumente','Finanzen'],
       'Marketing':['Marketing'],
       'Projektleitung':['Akten','Dokumente','Fachbetriebe','Angebote','Postfach','Finanzen']}
def rights(role):
    modules=list(MODULES) if role=='Inhaber' else ROLES[role]
    actions={a for m in modules for a in MODULES[m][0].split()}
    if role=='Buchhaltung':actions-={'jobs','importcase','handover','upload','review'}
    if role=='Vertrieb':actions-={'review','award','handover'}
    if role!='Inhaber':actions.discard('invoice')
    return actions,{t for m in modules for t in MODULES[m][1].split()}
def authorize(c,key,op,d):
    who,role='Inhaber','Inhaber'
    if '.' in key:
        row=get(c,'members',digest(key.encode()))
        if not row.get('active') or row['end']<str(today()):raise PermissionError
        who,role=row['email'],row['role']
    ops,tables=rights(role)
    if op=='download':
        t=d.get('type')
        if ('invoice' if t=='pdf' else t) not in tables:raise PermissionError
    elif op!='snapshot' and op not in ops:raise PermissionError
    return who,role,ops,tables
def view(c,who,role,ops,tables):
    r=g.snapshot(c)
    for k in ('members','docs','contacts','pipeline','tenders','bids','awards','ads','events'):
        r[k]={a:{x:y for x,y in v.items() if x not in ('raw','proof')} for a,v in allof(c,k).items()} if k in tables else {}
    for key,v in r['docs'].items():v['current']=get(c,'heads',v['group'])['id']==key
    for v in r['contacts'].values():
        days=(date.fromisoformat(v['end'])-today()).days
        v['status']='Abgelaufen' if days<0 else 'Bald fällig' if days<=30 else 'Gültig'
    if 'pipeline' in tables:
        last=set()
        for v in r['pipeline'].values():
            key=(v['job'],v['firm'])
            v['current']=key not in last
            if v['current'] and v['status'] not in ['Absage','Angebot'] and v['due']<=str(today()):
                v['Wiedervorlage']='Jetzt prüfen'
            last.add(key)
    if 'ads' in tables:
        for code,a in r['ads'].items():
            jobs=[j for j,v in r['referrals'].items() if v['code']==code]
            invoices=[v for v in r['invoice'].values() if v['job'] in jobs and g.get(c,'billed','case:'+v['job']).get('number')==v['number']]
            a.update(Anfragen=len(jobs),Abschlüsse=len(invoices),Bezahlt=sum(v['balance']==0 for v in invoices),Netto_EUR=money(sum(v['net'] for v in invoices if not v['balance'])))
        for channel,v in r['campaigns'].items():
            ads=[a for a in r['ads'].values() if a['source']==channel]
            v['Umsatz_EUR']=str(sum((Decimal(a['Netto_EUR']) for a in ads),Decimal('0')))
            v['Nach_Werbung_EUR']=str(Decimal(v['Umsatz_EUR'])-Decimal(money(v['cost'])))
    if 'profile' not in tables:
        p=r['profile'].get('self',{})
        r['profile']={'self':{k:v for k,v in p.items() if k in ('logo','color','name')}}
    for k in set(r)-tables-{'profile','budget'}:r[k]={}
    if 'campaigns' not in tables:r['budget']=None
    return dict(r,recommendations={k:sorted(rights(k)[0]) for k in ROLES} if role=='Inhaber' else {},role=role,actor=who,allowed=sorted(ops),visible=sorted(tables))
def store_doc(c,j,title,raw,actor):
    if not raw.startswith(b'%PDF-') or b'%%EOF' not in raw[-2048:]:raise ValueError('Nur PDF mit gültiger Dateikennung')
    if len(title)>130:raise ValueError('Titel zu lang')
    group=digest((j+'|'+clean(title)).encode())
    prev=get(c,'heads',group);h=digest(raw);key=digest((group+h).encode())[:20]
    ver=prev.get('version',0)+1
    save(c,'docs',key,dict(job=j,title=title,group=group,version=ver,status='Zur Prüfung',author=actor,checksum=h,raw=g.enc(raw)))
    save(c,'heads',group,dict(id=key,version=ver),True)
    return key
def eligible(c,v,j):
    p=get(c,'partners',v)
    if not p or not p['slots'] or p['end']<str(today()) or clean(p['trade'])!=clean(get(c,'jobs',j)['trade']):return False
    return all(r['end']>=str(today()) for r in allof(c,'contacts').values() if r['firm']==v)
def extra(c,op,d,raw,who,path):
    def f(k):
        x=d.get(k,'').strip()
        if not x or len(x)>4000 or '\x00' in x:raise ValueError('Eingabe prüfen · '+k)
        return x
    def require(t,k):
        obj=get(c,t,k)
        if not obj:raise ValueError('Eintrag fehlt · '+t)
        return obj
    def future(k):
        dt=date.fromisoformat(f(k))
        if dt<today():raise ValueError('Datum liegt zurück')
        return str(dt)
    if op=='assign':
        m=require('mail',f('id'))
        if m['status']=='Bestätigt' and m['job']!=f('job'):raise ValueError('Bestätigte Zuordnung gesperrt')
    if op=='member':
        role=f('role');mail=email_ok(f('email'))
        if role not in ROLES or any(x['email']==mail and x['active'] for x in allof(c,'members').values()):raise ValueError('Rolle oder Doppelanlage prüfen')
        token=path.stem+'.'+secrets.token_hex(32)
        save(c,'members',digest(token.encode()),dict(email=mail,role=role,active=True,end=future('end')))
        return dict(Einmalsicht=token,Rolle=role,Rechte=sorted(rights(role)[0]))
    if op=='revoke':
        k=f('memberid');m=require('members',k)
        return save(c,'members',k,dict(m,active=False),True)
    if op=='statement':
        buf=io.StringIO();w=csv.writer(buf,delimiter=';')
        w.writerow(['Nummer','Auftrag','Datum','Netto','USt','Brutto','Erhalten','Rest','Status'])
        for k,r in g.snapshot(c)['invoice'].items():w.writerow([k,r['job'],r['issued'],*[money(r[n]).replace('.',',') for n in ('net','tax','total','received','balance')],r['status']])
        return buf.getvalue().encode('utf-8-sig')
    if op=='review':
        k=f('docid');v=require('docs',k)
        if require('heads',v['group'])['id']!=k or v['status']!='Zur Prüfung' or v['author']==who:raise ValueError('Nur aktuelle offene Version durch zweite Person prüfen')
        status=f('choice')
        if status not in ['Freigegeben','Abgelehnt']:raise ValueError('Entscheidung prüfen')
        return save(c,'docs',k,dict(v,status=status,reviewer=who,note=f('note')),True)
    if op=='followup':
        k=f('id');m=require('mail',k)
        if m['status']!='Bestätigt':raise ValueError('Zuordnung bestätigen')
        return save(c,'mail',k,dict(m,due=future('date'),note=f('note'),owner=who,closed=False),True)
    if op=='resolve':
        k=f('id');m=require('mail',k)
        if not m.get('due'):raise ValueError('Keine Wiedervorlage')
        return save(c,'mail',k,dict(m,closed=True),True)
    if op=='archive':
        m=require('mail',f('id'))
        if m['status']!='Bestätigt':raise ValueError('Nachricht zuerst zuordnen')
        msg=BytesParser(policy=policy.default).parsebytes(base64.b64decode(m['raw']))
        files=[a for a in msg.iter_attachments() if a.get_content_type()=='application/pdf']
        if not files:raise ValueError('Keine PDF-Anlagen')
        return [store_doc(c,m['job'],a.get_filename() or 'Anlage '+str(i),a.get_payload(decode=True),who) for i,a in enumerate(files)]
    if op=='ad':
        source=f('source');require('campaigns',source)
        if f('stage') not in ['Geplant','Aktiv','Pausiert','Beendet']:raise ValueError('Anzeigenstatus prüfen')
        code=f('code');old=get(c,'ads',code)
        if old and old['source']!=source:raise ValueError('Kanal bleibt unverändert')
        return save(c,'ads',code,dict(old,source=source,title=f('title'),status=f('stage'),end=str(date.fromisoformat(f('end')))),True)
    if op=='metrics':
        k=f('code');ad=require('ads',k)
        views,clicks=int(f('views')),int(f('clicks'))
        if clicks<0 or clicks>views or views>1000000000:raise ValueError('Aufrufe und Klicks prüfen')
        return save(c,'ads',k,dict(ad,views=views,clicks=clicks,CTR=(str(round(100*clicks/views,2))+' %' if views else '–')),True)
    if op=='contact':
        firm=clean(f('firm'));require('partners',firm)
        email=email_ok(f('email'))
        return save(c,'contacts',firm+' / '+email,dict(firm=firm,name=f('name'),email=email,certificate=f('certificate'),end=str(date.fromisoformat(f('end')))),True)
    if op not in ('upload','pipeline','tender','bid','award','compare','attribution','commission'):return g.ask(c,op,d,raw)
    j=g.validcode(f('job'));job=require('jobs',j)
    if op=='upload':return store_doc(c,j,f('title'),raw,who)
    if op=='attribution':
        ad=require('ads',f('code'))
        if ad['status']!='Aktiv' or ad['end']<str(today()):raise ValueError('Anzeige inaktiv')
        return save(c,'referrals',j,dict(code=f('code'),date=str(today())))
    if op=='pipeline':
        firm=clean(f('firm'));require('partners',firm)
        if f('phase') not in ['Recherchiert','Kontaktiert','Rückfrage','Angebot','Absage']:raise ValueError('Phase prüfen')
        return save(c,'pipeline',secrets.token_hex(6),dict(job=j,firm=firm,status=f('phase'),note=f('note'),date=str(today()),due=future('date')))
    if op=='tender':
        lines=[]
        for line in f('text').splitlines():
            label,q,u=[p.strip() for p in line.split(';')]
            if not label or not u or not re.fullmatch(r'\d{1,7}([.,]\d{1,3})?',q) or Decimal(q.replace(',','.'))<=0:raise ValueError('Bezeichnung, Menge und Einheit prüfen')
            lines.append([label,q.replace(',','.'),u])
        return save(c,'tenders',j,dict(job=j,lines=lines,end=future('end')))
    if op=='commission':
        doc=require('docs',f('docid'))
        if doc['job']!=j or clean(doc['title'])!='abschlussnachweis' or doc['status']!='Freigegeben' or require('heads',doc['group'])['id']!=f('docid'):raise ValueError('Aktueller freigegebener Abschlussnachweis erforderlich')
        value=cents(f('value'));rate=f('rate').replace(',','.')
        if not re.fullmatch(r'\d{1,2}(\.\d{1,2})?',rate):raise ValueError('Prozentsatz prüfen')
        fee=cents(f('fixed'))+int((Decimal(value)*Decimal(rate)/100).quantize(1,rounding=ROUND_HALF_UP))
        n=g.issue(c,j,fee,'Vermittlung · '+money(value)+' EUR x '+rate+' % + '+money(cents(f('fixed')))+' EUR',f('date'),'case:'+j)
        save(c,'calcs',n,dict(doc=f('docid'),note=f('note'),actor=who))
        return n
    t=require('tenders',j)
    offers=[dict(x,eligible=eligible(c,x['firm'],j)) for x in allof(c,'bids').values() if x['job']==j]
    offers.sort(key=lambda x:(not x['eligible'],x['total'],x['firm']))
    if op=='compare':return offers
    firm=clean(f('firm'));p=require('partners',firm)
    if get(c,'awards',j) or not eligible(c,firm,j):raise ValueError('Bereits vergeben oder Betrieb nicht geeignet')
    if op=='bid':
        if t['end']<str(today()):raise ValueError('Angebotsfrist abgelaufen')
        rates=[cents(x) for x in f('rates').split(';')]
        if len(rates)!=len(t['lines']):raise ValueError('Genau ein Einzelpreis je Position')
        totals=[int((Decimal(line[1])*r).quantize(1,rounding=ROUND_HALF_UP)) for line,r in zip(t['lines'],rates)]
        return save(c,'bids',j+' / '+firm,dict(job=j,firm=firm,total=sum(totals),Einzelpreise=[money(x) for x in rates],Positionssummen=[money(x) for x in totals]))
    v=require('bids',j+' / '+firm)
    if v['job']!=j:raise ValueError('Falscher Vorgang')
    save(c,'partners',firm,dict(p,slots=p['slots']-1),True)
    return save(c,'awards',j,dict(job=j,firm=firm,total=v['total'],note=f('note'),actor=who,status='Intern ausgewählt'))
