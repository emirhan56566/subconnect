import storage83 as store
"""Private, same-origin R55/R81 integration. One staging project per data directory."""
import os,re,json,uuid,base64,subprocess,secrets
from pathlib import Path
from contextlib import closing
from http.client import HTTPSConnection
from http.server import ThreadingHTTPServer
import core as g,operations as flow,server
from billing import email_ok
ROOT=Path(__file__).resolve().parents[1]
WEB=ROOT/'staging-public'
PROJECT='oyyvkppkqtermfzqbbeb.supabase.co'
DB=server.DATA/('erp-'+PROJECT+'.sqlite')
def rpc(token,op,data):
    if not re.fullmatch(r'[A-Za-z0-9_.-]{16,8192}',token):raise PermissionError
    with closing(HTTPSConnection(PROJECT,timeout=12)) as c:
        c.request('POST','/rest/v1/rpc/gw_team_26',json.dumps(dict(p_op=op,p_data=data)),{
          'Content-Type':'application/json','Authorization':'Bearer '+token,'apikey':os.environ['GW_PUBLIC_SUPABASE_KEY']})
        res=c.getresponse()
        if res.status!=200:raise PermissionError
        return json.loads(res.read(8000000))
# Each step is rechecked through gw_team_26. No inference from job titles.
READ={'docs':'proof','tenders':'lv_created','bids':'offers','awards':'decision','pipeline':'contacted','invoice':'invoice','history':'offers','handover':'report'}
WRITE={'upload':'proof','review':'proof','tender':'lv_created','bid':'offers','award':'decision','pipeline':'contacted','compare':'compare','analysis':'lv_created','gaeb':'lv_created','handover':'report','commission':'commission'}
def context(token,jobid,api):
    ov=api(token,'overview',{})
    actor=str(uuid.UUID(ov['actor']))
    owner=ov.get('owner') is True
    if not owner and not jobid:raise PermissionError
    role='Inhaber' if owner else 'Team'
    if not owner:
        me=next((x for x in ov['people'] if x['uid']==actor),{})
        if not all(me.get(k) is True for k in ('active','passed','released')):raise PermissionError
        role=(me.get('cfg') or {}).get('role') or 'Team'
        if role=='Inhaber':raise PermissionError
    case={};code=''
    if jobid:
        if str(uuid.UUID(jobid))!=jobid:raise PermissionError
        case=api(token,'case',{'job':jobid})
        if case.get('pilot') is not False:raise PermissionError
        n=case.get('numbers') or {}
        code=g.validcode((n.get('order') or n.get('inquiry') or {}).get('code',''))
    steps={s['key']:s for s in case.get('steps',[]) if s.get('right') in ('direct','approve','read','submit')}
    if owner:
        ops,tables=flow.rights('Inhaber')
        ops-={'member','revoke','invoice','jobs','importcase'}
        tables.discard('members')
        if not code:ops-=set(WRITE)|{'assign'}|{'signature','attribution','round','match','sub','seat','cancel'}
        if not code:ops|={'analysis','gaeb'}
        if code:ops.add('jobs')
    else:
        ops={o for o,k in WRITE.items() if steps.get(k,{}).get('right')=='direct' and not steps[k].get('pilot_block')}
        tables={t for t,k in READ.items() if k in steps}
        if steps.get('proof',{}).get('right')=='approve':ops.add('review')
        if 'request' in steps:tables.add('jobs')
        if not steps:raise PermissionError
        if not all(k in steps for k in ['invoice','fee','proof','report']):ops.discard('commission')
    if case.get('closed') is not False and code:ops=set()
    ready=all(steps.get(k,{}).get('done') is True for k in ['proof','report'])
    if not ready:ops-={'handover','commission'}
    if case.get('invoice'):ops.discard('commission')
    if code and not code.startswith('AU-'):ops-={'sub','seat','cancel','commission','handover','signature'}
    if 'upload' in ops and (case.get('proof') or {}).get('body'):ops.add('proof81')
    return actor,role,owner,case,code,ops,tables

def scope_view(c,actor,role,owner,case,code,ops,tables):
    out=flow.view(c,actor,role,ops,tables)
    if not owner:
        for t in tables:
            out[t]={k:v for k,v in out[t].items() if (k==code if t in ('jobs','handover') else v.get('job')==code)}
        if 'jobs' in tables:
            out['jobs']={k:{x:y for x,y in v.items() if x in ('trade','region')} for k,v in out['jobs'].items()}
        out['profile']={}
    if code:
        for t in ('jobs','imports','handover','tenders','awards','referrals','subscriptions'):
            out[t]={k:v for k,v in out[t].items() if k==code}
        for t in ('docs','pipeline','history','bids','invoice','drafts','tasks','checks','seats'):
            out[t]={k:v for k,v in out[t].items() if v.get('job')==code}
        for t in ('approved','paid','outbox'):
            out[t]={k:v for k,v in out[t].items() if k in out['invoice']}
        out['mail']={k:v for k,v in out['mail'].items() if v.get('job')==code or not v.get('job')}
        out['bank']={k:v for k,v in out['bank'].items() if v.get('number') in out['invoice']}
    out['context']={'code':code,'linked':bool(g.get(c,'links',code)),'closed':case.get('closed',False),
      'title':(case.get('intake') or {}).get('title',''),'region':(case.get('intake') or {}).get('region',''),
      'sector':(case.get('intake') or {}).get('sector',''),'positions':(case.get('lv') or {}).get('positions',[]),
      'candidates':[x.get('name') for x in case.get('candidates') or []],
      'steps':{x['key']:x.get('done') is True for x in case.get('steps',[]) if x['key'] in ('proof','report','invoice')}}
    return out

def call(token,jobid,op,d,api=rpc):
    actor,role,owner,case,code,ops,tables=context(token,jobid,api)
    if op in ('zoho161','ted161'):
        if not owner or jobid or d:raise PermissionError
        import connect161
        return connect161.sync(op,store,DB,g)
    data=dict(d)
    if op not in ops and op not in ('download','snapshot'):raise PermissionError
    if 'job' in data and code!=data['job']:raise PermissionError
    if op in ('handover','commission','jobs','upload','bid','tender','award','pipeline','round','compare','match','attribution','signature','seat','sub','cancel'):
        if not code:raise PermissionError
        data['job']=code
    raw=base64.b64decode(data.pop('_file',''),validate=True)
    if len(raw)>10000000:raise ValueError('Dateilimit 10 MB')
    with store.session(DB) as c:
        previous=((case.get('numbers') or {}).get('inquiry') or {}).get('code','')
        if previous and code.startswith('AU-') and g.get(c,'links',previous):
            if not owner:raise ValueError('Umwandlung der Anfrage durch Inhaber öffnen lassen')
            promote(c,g.validcode(previous),code,jobid)
        link=g.get(c,'links',code)
        if code and link and 'jobs' in ops:ops.discard('jobs')
        if code and link and link['uuid']!=jobid:raise PermissionError
        if op=='snapshot':return scope_view(c,actor,role,owner,case,code,ops,tables)
        if op=='proof81':
            if not link:raise ValueError('Akte zuerst verbinden')
            return copy_proof(c,case,code,actor)
        if op=='jobs':
            if link:raise ValueError('Bereits verbunden')
            g.save(c,'links',code,{'uuid':jobid})
        if code and op in set(WRITE)-{'analysis','gaeb'} and not link:raise ValueError('Inhaber muss die Testakte zuerst verbinden')
        if op=='download':
            table='invoice' if data['type']=='pdf' else data['type']
            if table not in tables:raise PermissionError
            if not owner and g.get(c,table,data['key']).get('job')!=code:raise PermissionError
        if op=='assign' and not link:raise PermissionError
        if op=='approve' and code and g.get(c,'invoice',data['number']).get('job')!=code:raise PermissionError
        if op=='review' and g.get(c,'docs',data['docid']).get('job')!=code:raise PermissionError
        if op=='commission' and not owner and not g.get(c,'handover',code):raise PermissionError
        if op in ('commission','handover'):
            if not code.startswith('AU-'):raise ValueError('Auftragsnummer fehlt')
            versions={k:(case.get(k) or {}).get('id') for k in ('proof','report')}
            if not all(versions.values()):raise ValueError('ERP-Abschlussdokumente fehlen')
            if op=='handover':
                if g.get(c,'handover',code):
                    if data.get('status')!='Geprüft' or len(data.get('proof','').strip())<10:raise ValueError('Übergabe prüfen')
                    g.save(c,'erpversions',code,versions,True)
                    return g.save(c,'handover',code,dict(proof=data['proof'],date=str(g.today()),actor=actor),True)
                g.save(c,'erpversions',code,versions,True)
            if op=='commission' and g.get(c,'source81',data['docid']).get('revision')!=versions['proof']:raise ValueError('Aktuellen ERP-Nachweis übernehmen und gegenprüfen')
            if op=='commission' and g.get(c,'erpversions',code)!=versions:raise ValueError('ERP-Dokumente geändert. Übergabe neu prüfen.')
        return server.execute(c,DB,actor,role,op,data,raw)

def remove(c,t,k):
    if isinstance(c,store.Postgres):c.remove(t,k)
    else:c.execute('delete from records where kind=? and k=?',(t,k))

def promote(c,old,new,jobid):
    if not old.startswith('AN-') or g.get(c,'links',old).get('uuid')!=jobid or g.get(c,'links',new):raise PermissionError
    direct={'jobs','links','tenders','awards','referrals'}
    nested={'pipeline','docs','bids','rounds','history','tasks','mail','drafts'}
    for t in direct|nested:
        for k,r in g.allof(c,t).items():
            if (k!=old if t in direct else r.get('job')!=old):continue
            key=new if t in direct else k
            if t in nested:
                r['job']=new
                if t in ('bids','rounds','history','tasks'):key=k.replace(old+' / ',new+' / ',1)
            if t=='docs':
                oldgroup=r['group'];r['group']=g.digest((new+'|'+g.clean(r['title'])).encode())
                head=g.get(c,'heads',oldgroup)
                if head:
                    g.save(c,'heads',r['group'],head)
                    remove(c,'heads',oldgroup)
            g.save(c,t,key,r,key==k)
            if k!=key:remove(c,t,k)
    g.save(c,'promotions',old,dict(job=new,uuid=jobid))

def copy_proof(c,case,code,actor):
    from io import BytesIO
    from xml.sax.saxutils import escape
    from reportlab.platypus import SimpleDocTemplate,Paragraph
    from reportlab.lib.styles import ParagraphStyle
    from invoice_pdf import face
    record=case['proof']
    if not record.get('id') or not record.get('body'):raise ValueError('Nachweis fehlt')
    ref=code+' / '+str(record['id'])
    if g.get(c,'proofids',ref):raise ValueError('Diese ERP-Version wurde bereits übernommen')
    stream=BytesIO()
    doc=SimpleDocTemplate(stream)
    style=ParagraphStyle('copy',fontName=face,fontSize=10,leading=15)
    doc.build([Paragraph(escape(str(s)).replace('\n','<br/>'),style) for s in
               ['TESTKOPIE · '+ref,record.get('title','Abschlussnachweis'),record['body']]])
    k=flow.store_doc(c,code,'Abschlussnachweis',stream.getvalue(),actor)
    g.save(c,'proofids',ref,dict(id=k));g.save(c,'source81',k,dict(revision=record['id'],job=code))
    return k

class Handler(server.Handler):
    def reply(self,status,raw,mime='application/json'):
        self.send_response(status)
        self.send_header('Content-Type',mime)
        self.send_header('Content-Length',str(len(raw)))
        self.send_header('Cache-Control','no-store')
        self.send_header('X-Content-Type-Options','nosniff')
        self.send_header('Referrer-Policy','no-referrer')
        self.send_header('Content-Security-Policy',"frame-ancestors 'none'; base-uri 'none'")
        self.end_headers();self.wfile.write(raw)
    def do_GET(self):
        path=self.path.split('?')[0]
        if self.headers.get('Host')!=server.HOST:return self.reply(403,b'{}')
        if path=='/health':return self.reply(200,b'{"version":"R83"}')
        if path in ('/','/index.html','/erp-20261222-r90.html','/erp-20261222-r83.html','/marketplace-staging.html'):name='index.html'
        elif re.fullmatch('/workspace-[a-f0-9]{16}[.]css',path):
            f=WEB/path[1:]
            if not f.is_file():return self.reply(404,b'{}')
            return self.reply(200,f.read_bytes(),'text/css; charset=utf-8')
        elif re.fullmatch('/marketplace-staging-(config|[a-f0-9]{16})[.]js',path):name=path[1:]
        else:return self.reply(404,b'{}')
        f=WEB/name
        if not f.is_file():return self.reply(404,b'{}')
        self.reply(200,f.read_bytes(),'text/html; charset=utf-8' if name.endswith('.html') else 'application/javascript; charset=utf-8')
    def do_POST(self):
        try:
            if self.path!='/erp-api' or self.headers.get('Host')!=server.HOST or self.headers.get('Origin')!=server.ORIGIN or self.headers.get_content_type()!='application/json':raise PermissionError
            h=self.headers.get('Authorization','')
            if not h.startswith('Bearer '):raise PermissionError
            n=int(self.headers.get('Content-Length','0'))
            if not 0<n<=server.LIMIT:raise ValueError('Dateigröße prüfen')
            q=json.loads(self.rfile.read(n))
            value=call(h[7:],q.get('job',''),q['op'],q['data'],self.server.gateway)
            if isinstance(value,bytes):value={'file':g.enc(value)}
            self.reply(200,json.dumps(dict(ok=value)).encode())
        except PermissionError:self.reply(403,b'{"error":"Zugriff gesperrt"}')
        except ValueError as ex:self.reply(400,json.dumps(dict(error=str(ex)[:155])).encode())
        except Exception:self.reply(503,b'{"error":"ERP-Dienst oder Eingaben pruefen"}')
def main():
    import sys,tempfile
    os.umask(0o077);server.DATA.mkdir(mode=0o700,parents=True,exist_ok=True)
    arg=sys.argv[1] if len(sys.argv)>1 else ''
    if arg=='import-r82':
        print('Übernommen (Datensätze, Protokoll)',store.import_file(DB,Path(sys.argv[2])));return
    if arg in ('backup','drill'):
        with store.session(DB) as src:
            if arg=='backup':return store.archive(src,Path(sys.argv[2]),os.environ['GW_BACKUP_KEY'])
            with tempfile.TemporaryDirectory() as td:
                path=Path(td)/'db'
                g.restore(Path(sys.argv[2]),path,os.environ['GW_BACKUP_KEY'])
                with closing(g.db(path)) as restored:
                    if store.rows(src)!=store.rows(restored):raise ValueError('Abweichender Stand')
                print('Wiederherstellung vollständig verglichen');return
    with store.session(DB) as c:
        if not g.get(c,'meta','id'):
            if store.backend()=='supabase' and DB.exists():raise ValueError('R82-Datei gefunden. Zuerst import-r82 prüfen.')
            g.save(c,'meta','id',dict(uuid=secrets.token_hex(16)))
    if arg:
        import time,dispatch
        if arg=='mail':
            from billing import inbox
            for message in inbox():
                with store.session(DB) as c:g.intake(c,message)
            return
        if arg=='sign-test':
            with store.session(DB) as c:print(dispatch.sign_test(c,*sys.argv[2:]))
            return
        if arg not in ('tick','worker'):raise ValueError('Unbekannter Befehl')
        while True:
            with store.session(DB) as c:result=g.tick(c)
            print(result,flush=True)
            if os.environ.get('GW_LOCAL_SMTP')=='1':
                with closing(store.connect(DB)) as c:dispatch.deliver(c)
            if arg=='tick':return
            time.sleep(900)
    if not os.getenv('GW_PUBLIC_SUPABASE_KEY'):
        local=ROOT/'integration/staging.publishable'
        if not local.is_file():raise ValueError('GW_PUBLIC_SUPABASE_KEY fehlt')
        os.environ['GW_PUBLIC_SUPABASE_KEY']=local.read_text().strip()
    subprocess.run(['node','scripts/build-hosted-staging.mjs'],cwd=ROOT,check=True)
    http=ThreadingHTTPServer(('127.0.0.1',server.PORT),Handler)
    http.gateway=rpc
    print(server.ORIGIN,flush=True)
    http.serve_forever()
if __name__=='__main__':main()
