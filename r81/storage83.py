"""Private PostgreSQL storage for the integrated staging service."""
import os,sqlite3,json
from contextlib import contextmanager,closing
from pathlib import Path
import psycopg
from psycopg.conninfo import conninfo_to_dict
from cryptography.fernet import Fernet
import core as g

REF='oyyvkppkqtermfzqbbeb'
def backend():
    mode=os.getenv('GW_STORAGE','supabase')
    if mode not in ('supabase','sqlite'):raise ValueError('GW_STORAGE prüfen')
    return mode

def connect(path):
    if backend()=='sqlite':return g.db(path)
    dsn=os.getenv('GW_DATABASE_URL','')
    if not dsn:raise ValueError('GW_DATABASE_URL fehlt. Kein automatischer Wechsel auf SQLite.')
    opts=conninfo_to_dict(dsn)
    host=opts.get('host','')
    if not (host=='db.'+REF+'.supabase.co' or
        (host.endswith('.pooler.supabase.com') and ',' not in host and opts.get('user','').endswith('.'+REF))):
        raise ValueError('Nur Gewerkora-Staging erlaubt')
    if os.getenv('PGHOSTADDR') or 'hostaddr' in opts or 'service' in opts:raise ValueError('Direkte Staging-Adresse erforderlich')
    return Postgres(psycopg.connect(dsn,sslmode='verify-full',connect_timeout=10,autocommit=True,prepare_threshold=None))

class Postgres:
    def __init__(self,db):self.db=db
    def close(self):self.db.close()
    def __enter__(self):
        self.tx=self.db.transaction()
        self.tx.__enter__()
        try:
            self.sql('set local role gw83_writer')
            self.sql("set local search_path=pg_catalog,gewerkora_r83")
            self.sql("set local lock_timeout='8s'")
            self.sql("set local statement_timeout='30s'")
            # Serialize number allocation, promotions, document heads and worker changes.
            self.sql("select pg_advisory_xact_lock(830081,1)")
        except BaseException:
            import sys
            self.tx.__exit__(*sys.exc_info())
            raise
        return self
    def __exit__(self,*args):return self.tx.__exit__(*args)
    def sql(self,q,args=None):return self.db.execute(q,args)
    def read(self,t,k):
        row=self.sql('select payload from records where kind=%s and k=%s',(t,k)).fetchone()
        return json.loads(row[0]) if row else {}
    def items(self,t):
        return {k:json.loads(p) for k,p in self.sql('select k,payload from records where kind=%s order by position desc',(t,))}
    def put(self,t,k,raw,at,h,replace):
        q='insert into records(kind,k,payload) values(%s,%s,%s)'
        if replace:q+=' on conflict(kind,k) do update set payload=excluded.payload,position=default'
        self.sql(q,(t,k,raw))
        self.audit(at,t,k,h)
    def audit(self,at,t,k,h):
        self.sql('insert into log(at,kind,k,hash) values(%s,%s,%s,%s)',(at,t,k,h))
    def remove(self,t,k):self.sql('delete from records where kind=%s and k=%s',(t,k))

@contextmanager
def session(path):
    with closing(connect(path)) as c, c:
        if isinstance(c,sqlite3.Connection):c.execute('begin immediate')
        yield c

def rows(c):
    sql=c.sql if isinstance(c,Postgres) else c.execute
    order='position' if isinstance(c,Postgres) else 'rowid'
    return (list(sql('select kind,k,payload from records order by '+order)),
            list(sql('select at,kind,k,hash from log order by seq')))

def migrate(src,dst):
    if any(rows(dst)):raise ValueError('Ziel enthält Daten. Kein Überschreiben.')
    if src.execute('pragma integrity_check').fetchone()!=('ok',):raise ValueError('Quelle beschädigt')
    records,log=rows(src)
    if not records:raise ValueError('Leere Quelle')
    for row in records:dst.sql('insert into records(kind,k,payload) values(%s,%s,%s)',row)
    for row in log:dst.audit(*row)
    if rows(dst)!=(records,log):raise ValueError('Abweichender Import')
    return len(records),len(log)

def import_file(path,source):
    if backend()!='supabase':raise ValueError('Supabase erforderlich')
    with closing(sqlite3.connect(source.resolve(strict=True).as_uri()+'?mode=ro',uri=True)) as src:
        src.execute('pragma trusted_schema=off')
        src.execute('begin')
        with session(path) as dst:return migrate(src,dst)

def archive(c,target,key):
    records,log=rows(c)
    with closing(g.db(':memory:')) as tmp:
        tmp.executemany('insert into records values(?,?,?)',records)
        tmp.executemany('insert into log(at,kind,k,hash) values(?,?,?,?)',log)
        tmp.commit()
        data=Fernet(key).encrypt(tmp.serialize())
    with target.open('xb') as f:f.write(data)
