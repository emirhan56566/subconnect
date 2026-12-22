"""Private R80 local companion. One database and secret per company."""
import json,os,sys,hashlib,hmac,secrets,sqlite3,base64,time,threading,webbrowser,re
from http.server import BaseHTTPRequestHandler,ThreadingHTTPServer
from pathlib import Path
from contextlib import closing
from datetime import datetime
import core as g,operations as flow
from billing import inbox
ROOT=Path(__file__).parent
DATA=Path(os.environ.get('GW_DATA',Path.home()/'.gewerkora80')).resolve()
PORT=int(os.environ.get('GW_PORT',8870))
HOST='127.0.0.1:'+str(PORT)
ORIGIN='http://'+HOST
LIMIT=16000000
def tenant(key):
    if re.fullmatch(r'[a-f0-9]{64}\.[a-f0-9]{64}',key):
        path=DATA/(key.split('.')[0]+'.sqlite')
        if not path.is_file():raise PermissionError
        return path
    if not re.fullmatch('[a-f0-9]{64}',key):raise PermissionError
    path=DATA/(g.digest(key.encode())+'.sqlite')
    if not path.is_file():raise PermissionError
    return path
def bootstrap():
    key=secrets.token_hex(32);path=DATA/(g.digest(key.encode())+'.sqlite')
    with closing(g.db(path)) as c:
        with c:g.save(c,'meta','id',{'uuid':secrets.token_hex(16)})
    return key
def call(key,op,d):
    path=tenant(key)
    raw=base64.b64decode(d.pop('_file',''),validate=True)
    if len(raw)>10000000:raise ValueError('Höchstens 10 MB je Datei')
    with closing(g.db(path)) as c:
        with c:
            c.execute('begin immediate')
            who,role,allowed,tables=flow.authorize(c,key,op,d)
            if op=='snapshot':return flow.view(c,who,role,allowed,tables)
            return execute(c,path,who,role,op,d,raw)

def execute(c,path,who,role,op,d,raw):
    if op not in ('download','analysis','match','compare','median','statement','gaeb'):
        g.save(c,'events',secrets.token_hex(10),dict(actor=who,role=role,action=op,date=datetime.now().isoformat(timespec='seconds')))
    if op=='download':
        t,k=d['type'],d['key']
        if t=='docs':
            doc=g.get(c,t,k);pdf=base64.b64decode(doc['raw'])
            if g.digest(pdf)!=doc['checksum']:raise ValueError('Prüfsumme falsch')
            return pdf
        if t=='pdf':
            from invoice_pdf import render
            return render(g.get(c,'invoice',k))
        if t not in ('invoice','outbox','mail','drafts'):raise ValueError('Dateityp prüfen')
        item=g.get(c,t,k)
        if t=='invoice':return item['xml'].encode()
        return base64.b64decode(item['raw' if t=='mail' else 'eml'])
    if op=='ted':
        rows=json.loads(raw)['notices']
        if not isinstance(rows,list) or len(rows)>500:raise ValueError('Maximal 500 Treffer')
        new=0
        for v in rows:
            identifier=str(v['publication-number'])
            country=v['buyer-country']
            if isinstance(country,list):country=country[0]
            if country not in 'DEU AUT CHE FRA LUX BEL NLD DNK POL CZE'.split() or not re.fullmatch(r'\d{1,8}-\d{4}',identifier):continue
            if not g.get(c,'public',identifier):
                g.save(c,'public',identifier,dict(country=country,title=str(v['notice-title'])[:500],url='https://ted.europa.eu/de/notice/-/detail/'+identifier));new+=1
        return dict(importiert=new)
    if op=='channel':
        cost=g.cents(d['amount'])
        if sum(x['cost'] for k,x in g.allof(c,'campaigns').items() if k!=d['source'].strip())+cost>50000:raise ValueError('500 EUR Gesamtbudget überschritten')
    if op=='invoice' and role!='Inhaber':raise PermissionError
    if op=='match':return [r for r in g.ask(c,op,d,raw) if flow.eligible(c,g.clean(r['Betrieb']),d['job'].strip())]
    return flow.extra(c,op,d,raw,who,path)
class Handler(BaseHTTPRequestHandler):
    def log_message(self,*a):pass
    def reply(self,status,raw,mime='application/json'):
        self.send_response(status)
        self.send_header('Content-Type',mime)
        self.send_header('Cache-Control','no-store')
        self.send_header('X-Content-Type-Options','nosniff')
        self.send_header('Referrer-Policy','no-referrer')
        self.send_header('Content-Security-Policy',"default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; connect-src 'self'; img-src data:; frame-ancestors 'none'; base-uri 'none'; form-action 'none'")
        self.send_header('Content-Length',str(len(raw)));self.end_headers();self.wfile.write(raw)
    def do_GET(self):
        names={'/':('index.html','text/html; charset=utf-8'),'/app.js':('app.js','application/javascript')}
        if self.headers.get('Host')!=HOST or self.path not in names:return self.reply(404,b'{}')
        name,mime=names[self.path];self.reply(200,(ROOT/name).read_bytes(),mime)
    def do_POST(self):
        try:
            if self.path!='/api' or self.headers.get('Host')!=HOST or self.headers.get('Origin')!=ORIGIN or self.headers.get_content_type()!='application/json':raise PermissionError
            key=self.headers.get('Authorization','').removeprefix('Bearer ')
            if not self.headers.get('Authorization','').startswith('Bearer '):raise PermissionError
            tenant(key)
            n=int(self.headers.get('Content-Length',0))
            if n<=0 or n>LIMIT:raise ValueError('Anfrage zu groß')
            v=json.loads(self.rfile.read(n));result=call(key,v['op'],v['data'])
            if isinstance(result,bytes):result={'file':g.enc(result)}
            self.reply(200,json.dumps({'ok':result}).encode())
        except PermissionError:self.reply(403,b'{"error":"Zugang oder Herkunft ungueltig"}')
        except (ValueError,KeyError) as e:self.reply(400,json.dumps({'error':str(e)[:160]}).encode())
        except Exception:self.reply(400,b'{"error":"Datenformat, Konfiguration oder Werkzeug pruefen"}')
def run_tasks():
    with closing(g.db(tenant(os.environ['GW_TENANT']))) as c:
        with c:
            c.execute('begin immediate')
            print(g.tick(c))
def main():
    os.umask(0o077);DATA.mkdir(exist_ok=True,parents=True,mode=0o700)
    cmd=sys.argv[1] if len(sys.argv)>1 else 'serve'
    if cmd=='init':print(bootstrap());return
    if cmd=='serve':
        if not any(DATA.glob('*.sqlite')):print('Zugangsschlüssel nur für dich aufbewahren:',bootstrap(),flush=True)
        print(ORIGIN,flush=True)
        ThreadingHTTPServer(('127.0.0.1',PORT),Handler).serve_forever();return
    if '.' in os.environ['GW_TENANT']:raise PermissionError
    path=tenant(os.environ['GW_TENANT'])
    if cmd=='sign-test':
        from dispatch import sign_test
        with closing(g.db(path)) as c:print(sign_test(c,*sys.argv[2:]))
    elif cmd=='mail':
        with closing(g.db(path)) as c:
            for raw in inbox():
                with c:g.intake(c,raw)
    elif cmd=='tick':run_tasks()
    elif cmd=='worker':
        while True:
            run_tasks()
            if os.environ.get('GW_LOCAL_SMTP')=='1':
                from dispatch import deliver
                try:
                    with closing(g.db(path)) as c:deliver(c)
                except OSError:print('Lokale Zustellung prüfen',flush=True)
            time.sleep(900)
    elif cmd=='backup':g.backup(path,Path(sys.argv[2]),os.environ['GW_BACKUP_KEY'])
    elif cmd=='drill':
        import tempfile
        with tempfile.TemporaryDirectory() as tmp:
            target=Path(tmp)/'restored.db'
            n=g.restore(Path(sys.argv[2]),target,os.environ['GW_BACKUP_KEY'])
            with closing(g.db(path)) as a,closing(g.db(target)) as b:
                if g.get(a,'meta','id')!=g.get(b,'meta','id'):raise ValueError('Falscher Mandant')
                for table in ('records','log'):
                    if a.execute('select * from '+table+' order by rowid').fetchall()!=b.execute('select * from '+table+' order by rowid').fetchall():raise ValueError('Abweichender Datenstand')
            print('Wiederherstellung identisch',n)
    else:raise ValueError('Befehl prüfen')
if __name__=='__main__':main()
