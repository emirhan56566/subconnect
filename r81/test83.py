"""Only run on a newly initialized ephemeral test cluster."""
import sys,tempfile,os,uuid,psycopg,concurrent.futures
from contextlib import closing
from pathlib import Path
import storage83 as s,core as g,test_erp
from cryptography.fernet import Fernet
os.environ['GW_STORAGE']='supabase'
def db():return psycopg.connect(host='127.0.0.1',port=int(sys.argv[1]),user='postgres',dbname='postgres',autocommit=True)
def setup(job,other):
    with db() as c:
        c.execute('insert into gewerkora_erp.case_numbers values (%s,%s),(%s,%s),(%s,%s)',('AN-2026-000001',job,'AU-2026-000001',job,'AU-2026-000002',other))
with db() as c:
    c.execute('create role anon;create role authenticated;create role service_role;create schema gewerkora_erp;create table gewerkora_erp.case_numbers(code text unique,job_id uuid)')
    c.execute(Path('integration/r83.sql').read_text())
s.connect=lambda _:s.Postgres(db())
with tempfile.TemporaryDirectory() as d:
    p=Path(d)/'r82.sqlite'
    with closing(g.db(p)) as src,src:
        for i in range(75):g.save(src,'test',str(i),{'text':'Prüfung '+str(i)})
    assert s.import_file(None,p)==(75,75)
    try:s.import_file(None,p);raise AssertionError
    except ValueError:pass
    try:
        with s.session(None) as c:
            g.save(c,'test','rollback',{})
            g.save(c,'links','AU-2026-000003',dict(uuid=str(uuid.uuid4())))
        raise AssertionError
    except psycopg.errors.ForeignKeyViolation:pass
    def add(i):
        with s.session(None) as c:
            count=g.get(c,'counter','value').get('count',0)
            g.save(c,'counter','value',dict(count=count+1),True)
    with concurrent.futures.ThreadPoolExecutor(5) as pool:list(pool.map(add,range(20)))
    with s.session(None) as c:
        assert g.get(c,'counter','value')['count']==20 and len(g.allof(c,'test'))==75
    print('OK · Import 75 Datensätze, Wiederholung gesperrt, Rollback und 20 parallele Änderungen')
    test_erp.run(d,setup)
    key=Fernet.generate_key()
    with s.session(None) as c:s.archive(c,Path(d)/'backup',key)
    g.restore(Path(d)/'backup',Path(d)/'restore',key)
    with s.session(None) as c,closing(g.db(Path(d)/'restore')) as copy:assert s.rows(c)==s.rows(copy)
    print('OK · PostgreSQL bis Testrechnung, verschlüsselter Export und Abgleich mit Wiederherstellung')
