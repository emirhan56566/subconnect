import sys,psycopg,base64,subprocess
from pathlib import Path
from datetime import date,timedelta
from uuid import uuid4
job=uuid4()
with psycopg.connect(host='127.0.0.1',port=int(sys.argv[1]),dbname='postgres',user='postgres',autocommit=True) as db:
 db.execute("""create schema auth;create schema gewerkora_erp;create schema gewerkora_v2;create schema gewerkora_billing;create schema gewerkora_admin_security;
 create role anon;create role authenticated;create role service_role;
 grant usage on schema gewerkora_erp to authenticated;
 create function auth.uid() returns uuid language sql as $$select '00000000-0000-4000-8000-000000000001'::uuid$$;
 create function gewerkora_admin_security.require_lease() returns boolean language sql as $$select true$$;
 create table gewerkora_v2.settings(singleton bool,staging_enabled bool);insert into gewerkora_v2.settings values(true,true);
 create table gewerkora_billing.issuer_profile(singleton bool,issuance_enabled bool);insert into gewerkora_billing.issuer_profile values(true,false);
 create table gewerkora_v2.jobs(id uuid primary key,kind text);
 create table gewerkora_erp.fee_plans(job_id uuid,id bigint,gross_cents bigint)""")
 db.execute('insert into gewerkora_v2.jobs values (%s,\'request\')',(job,))
 db.execute(Path('integration/invoice-trial.sql').read_text())
 db.execute('set role authenticated')
 def act(op,id=None):
  return db.execute('select public.gw_invoice_trial83(%s,%s,%s::bigint,%s::bigint,%s,true)',(job,op,id,71400,date.today()+timedelta(days=14))).fetchone()[0]
 assert act('read')['state']=='empty'
 doc=act('create')
 assert doc['state']=='draft'
 pdf=base64.b64decode(doc['pdf'])
 text=subprocess.check_output(['pdftotext','-','-'],input=pdf).decode()
 assert 'GW-PROBE-' in text and 'KEINE GUELTIGE RECHNUNG' in text and '600.00' in text and '714.00' in text
 for op,id in [('pay',doc['id']),('create',None),('approve',123)]:
  try:act(op,id);raise AssertionError
  except psycopg.errors.RaiseException:pass
 for op,status in [('approve','approved'),('send','sent'),('pay','paid'),('reset','empty')]:
  assert act(op,doc['id'])['state']==status and act('read')['state']==status
 assert act('create')['id']!=doc['id']
 print('OK · PDF 600 + 114 = 714 · Reihenfolge · Freigabe · Versand- und Zahlungstest · Neustart')
