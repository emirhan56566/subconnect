-- R92–100. Simulation only. No dependency on real outbox or payment tables.
create table gewerkora_erp.bills100(
 id bigint generated always as identity primary key, job uuid not null, actor uuid not null,
 rev integer not null default 1, num text unique, replaces text, legacy bigint unique,
 state text not null default 'draft', doc jsonb not null default '{}', gross bigint not null default 0,
 credit bigint not null default 0, paid bigint not null default 0, due date, level int not null default 0,
 dispute boolean not null default false, basis text, settled text, staged text, finished text,
 updated timestamptz not null default now(),check(gross>=credit and credit>=0 and paid>=0));
create unique index bills100_active on gewerkora_erp.bills100(actor,job) where state not in ('cancelled','discarded');
create table gewerkora_erp.events100(
 id bigint generated always as identity primary key,bill bigint references gewerkora_erp.bills100 not null,
 actor uuid not null, at timestamptz not null default now(), op text not null,rev int not null,
 payload jsonb not null, unique(bill,rev));
create sequence gewerkora_erp.numbers100;
create sequence gewerkora_erp.credits100;
alter table gewerkora_erp.bills100 enable row level security;
alter table gewerkora_erp.events100 enable row level security;
revoke all on gewerkora_erp.bills100,gewerkora_erp.events100 from public,anon,authenticated,service_role;
revoke all on sequence gewerkora_erp.numbers100,gewerkora_erp.credits100 from public,anon,authenticated,service_role;
insert into gewerkora_erp.bills100(job,actor,num,legacy,state,doc,gross,paid,due,basis,staged,finished)
 select job,actor,'GW-PROBE-'||to_char(issued,'YYYY')||'-'||lpad(id::text,6,'0'),id,
 case when paid is not null or dispatched is not null then 'sent' when approved is not null then 'approved' else 'draft' end,
 jsonb_build_object('date',issued,'due',due_on,'customer','Fiktiver Empfänger','issuer','Gewerkora','project','Testbeleg R91'),
 gross,case when paid is not null then gross else 0 end,due_on,checked91,staged91,completed91
 from gewerkora_erp.invoice_trials83 where retired is null and pdf is not null;
update gewerkora_erp.bills100 set settled=basis where basis is not null;
insert into gewerkora_erp.events100(bill,actor,op,rev,payload)
 select id,actor,'import',rev,jsonb_build_object('number',num,'paid',paid) from gewerkora_erp.bills100;

create function gewerkora_erp.reviewers100(j uuid)
returns table(uid uuid,display_name text) language sql stable security invoker set search_path=pg_catalog as $$
 select m.user_id,m.display_name::text from gewerkora_erp.team26 tm join gewerkora_v2.staff_members m on m.user_id=tm.uid
 where m.active and tm.cfg->>'finance28'='true' and gewerkora_erp.access26(tm.uid,j,28,9)='direct'
 and not gewerkora_erp.is_pilot_case(j)
 and not exists(select from gewerkora_erp.case_list_disposition where job_id=j and state<>'active')
$$;
revoke all on function gewerkora_erp.reviewers100(uuid) from public,anon,authenticated,service_role;

create function gewerkora_erp.finance100(j uuid,op text,b bigint,v int,p jsonb)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare
 a uuid:=auth.uid(); t gewerkora_erp.bills100%rowtype; s jsonb; x jsonb; z jsonb; val bigint; total bigint:=0;
 today date:=(now() at time zone 'Europe/Berlin')::date; plan bigint; key100 text; h text;
 checked boolean; settled_ok boolean; ready boolean; blocked boolean; eligible boolean; own boolean; amount bigint; oldnum text;
begin
 own:=exists(select from gewerkora_v2.owner_identity where user_id=a);
 if own then perform gewerkora_admin_security.require_lease();
 elsif op is null or op not in ('list','read','approve','reject') then raise exception 'Owner session required' using errcode='42501';end if;
 if a is null or not exists(select from gewerkora_v2.settings where singleton and staging_enabled)
 or not exists(select from gewerkora_billing.issuer_profile where singleton and not issuance_enabled)
 then raise exception 'Test-only guard';end if;
 if op='list' then
 return jsonb_build_object('test_only',true,'cash',coalesce((select jsonb_agg(jsonb_build_object('date',(e.at at time zone 'Europe/Berlin')::date,
 'cents',case e.op when 'refund' then -(e.payload->>'amount')::bigint when 'import' then (e.payload->>'paid')::bigint else (e.payload->>'amount')::bigint end))
 from gewerkora_erp.events100 e join gewerkora_erp.bills100 q on q.id=e.bill where own and q.actor=a and e.op in ('pay','refund','import')),'[]'::jsonb),'rows',coalesce((select jsonb_agg((to_jsonb(q)-'doc'-'actor')||
 jsonb_build_object('doc',q.doc-'logo'-'lines','peer',a<>q.actor) order by q.updated desc)
 from gewerkora_erp.bills100 q where (own and q.actor=a) or (q.state='review' and q.doc->>'reviewer'=a::text and exists(select from gewerkora_erp.reviewers100(q.job) where uid=a))),'[]'::jsonb));
 end if;
 if j is null or p is null or jsonb_typeof(p)<>'object' or length(p::text)>400000 then raise exception 'R100 input';end if;
 perform pg_advisory_xact_lock(hashtextextended('finance100:'||j::text,0));
 if not own and (b is null or not exists(select from gewerkora_erp.bills100 q where q.id=b and q.job=j and q.state='review' and q.doc->>'reviewer'=a::text) or not exists(select from gewerkora_erp.reviewers100(j) where uid=a)) then raise exception 'Owner session required' using errcode='42501';end if;
 s:=gewerkora_erp.process_state(j);
 if s->>'job_id' is distinct from j::text or s->>'invoice' is not null or (s->>'closed')::boolean is not false then raise exception 'Test-only guard';end if;
 plan:=(s->>'fee_gross_cents')::bigint;
 select e->>'hash'||':'||plan::text into key100 from jsonb_array_elements(s->'steps') e where e->>'key'='success';
 h:=nullif(s->>'process_hash','');
 eligible:=coalesce((s->>'accepted')::boolean and key100 is not null and
 (select count(*)=26 from jsonb_array_elements(s->'steps') e where (e->>'phase_no')::int<9 and (e->>'done')::boolean),false);
 if b is null then
 select * into t from gewerkora_erp.bills100 q where job=j and actor=a and state<>'discarded' order by id desc limit 1 for update;
 else
 select * into t from gewerkora_erp.bills100 q where id=b and job=j and (actor=a or (state='review' and doc->>'reviewer'=a::text and op in ('read','approve','reject'))) for update;
 if not found then raise exception 'Version changed';end if;
 end if;
 blocked:=exists(select from gewerkora_erp.support_tickets k where k.job_id=j and
 coalesce((select state from gewerkora_erp.support_events where ticket_id=k.id order by id desc limit 1),'open')<>'resolved');
 checked:=coalesce(eligible and t.basis=key100 and t.state='sent' and t.paid=plan and t.gross-t.credit=plan and not t.dispute,false);
 settled_ok:=checked and coalesce(t.settled=key100,false);
 ready:=settled_ok and not blocked and h is not null and
 (select count(*)=2 from jsonb_array_elements(s->'steps') e where e->>'key' in ('tasks','report') and (e->>'done')::boolean);
 if op='read' then
 return jsonb_build_object('test_only',true,'job',j,'plan',plan,'today',today,'payer',(select payer_side from gewerkora_erp.fee_plans where job_id=j order by id desc limit 1),'eligible',eligible,
 'checked',checked,'settled',settled_ok,'ready',ready,'blocked',blocked,'staged',ready and coalesce(t.staged=h,false),
 'finished',ready and coalesce(t.staged=h and t.finished=h,false),'peer',t.actor<>a,'hasReplacement',exists(select from gewerkora_erp.bills100 q where q.actor=a and q.replaces=t.num and q.state<>'discarded'),
 'reviewers',case when own then coalesce((select jsonb_agg(to_jsonb(k)) from gewerkora_erp.reviewers100(j) k),'[]'::jsonb) else '[]'::jsonb end,
 'bill',case when t.id is not null then to_jsonb(t)-'actor' end,
 'original',case when t.legacy is not null then (select encode(pdf,'base64') from gewerkora_erp.invoice_trials83 where id=t.legacy and actor=t.actor) end,
 'history',coalesce((select jsonb_agg(to_jsonb(e) order by e.id desc) from gewerkora_erp.events100 e where e.bill=t.id and own),'[]'::jsonb));
 end if;
 if p->>'confirm' is distinct from 'yes' then raise exception 'R100 input';end if;
 if op in ('new','replace') then
 if b is not null and op='new' then raise exception 'Version changed';end if;
 if (op='new' and t.id is not null) or (op='replace' and (t.state is distinct from 'cancelled' or t.id is distinct from b or t.rev is distinct from v)) then raise exception 'Version changed';end if;
 oldnum:=t.num;
 insert into gewerkora_erp.bills100(job,actor,replaces,doc) values(j,a,oldnum,coalesce(t.doc,'{}')) returning * into t;
 else
 if b is null or t.id is distinct from b or v is distinct from t.rev then raise exception 'Version changed';end if;
 if op in ('save','submit') and t.state in ('draft','rejected') then
 z:=p->'doc';
 if jsonb_typeof(z) is distinct from 'object' or jsonb_typeof(z->'lines') is distinct from 'array' or jsonb_array_length(z->'lines') not between 1 and 60 then raise exception 'R100 input';end if;
 if coalesce(z->>'logo','')<>'' and (z->>'logo') !~ '^data:image/(jpeg|png);base64,[A-Za-z0-9+/=]+$' then raise exception 'R100 input';end if;
 for x in select * from jsonb_array_elements(z->'lines') loop
 if coalesce(x->>'qty','') !~ '^[0-9]{1,6}([.][0-9]{1,3})?$' or coalesce(x->>'price','') !~ '^[0-9]{1,8}([.][0-9]{1,2})?$'
 or coalesce(x->>'tax','') not in ('0','7','19') or (x->>'qty')::numeric<=0 or (op='submit' and nullif(trim(x->>'title'),'') is null) then raise exception 'R100 input';end if;
 val:=round((x->>'qty')::numeric*(x->>'price')::numeric*100);
 total:=total+val+round(val*(x->>'tax')::numeric/100);
 end loop;
 if total>999999999 then raise exception 'R100 input';end if;
 if op='submit' then
 if not eligible or total is distinct from plan or total<1 then raise exception 'R100 plan';end if;
 if exists(select from unnest(array['issuer','address','customer','destination','iban','date','due','period','project','email']) f where nullif(trim(z->>f),'') is null)
 or (z->>'due')::date<(z->>'date')::date or (z->>'email') !~ '^[^ @]+@[^ @]+[.][^ @]+$' then raise exception 'R100 fields';end if;
 if nullif(z->>'reviewer','') is not null and not exists(select from gewerkora_erp.reviewers100(j) where uid::text=z->>'reviewer' and uid<>a) then raise exception 'R100 peer';end if;
 end if;
 t.state:=case when op='submit' then 'review' else 'draft' end;t.doc:=z;t.gross:=total;t.due:=nullif(z->>'due','')::date;t.legacy:=null;
 elsif op in ('withdraw','reject','approve') and t.state='review' then
 if op<>'withdraw' and coalesce(nullif(t.doc->>'reviewer',''),t.actor::text)<>a::text then raise exception 'R100 peer';end if;
 if op='approve' then
 if not eligible or t.gross<>plan or p->>'seen' is distinct from 'yes' then raise exception 'R100 plan';end if;
 t.num:='GW-TEST-'||to_char(today,'YYYY')||'-'||nextval('gewerkora_erp.numbers100')::text;t.state:='approved';
 else t.state:=case when op='reject' then 'rejected' else 'draft' end;end if;
 elsif op='send' and t.state='approved' then
 if not eligible or t.gross<>plan then raise exception 'R100 plan';end if;
 if coalesce(p->>'to','') !~ '^[^ @]+@[^ @]+[.][^ @]+$' or nullif(trim(p->>'subject'),'') is null or nullif(trim(p->>'body'),'') is null then raise exception 'R100 fields';end if;
 t.state:='sent';p:=p||jsonb_build_object('attachment',t.num);
 elsif op='discard' and t.state in ('draft','rejected') then t.state:='discarded';
 elsif op in ('cancel','credit') and t.state in ('approved','sent') then
 amount:=case when op='cancel' then t.gross-t.credit else (p->>'amount')::bigint end;
 if amount is null or amount<=0 or amount>t.gross-t.credit or (op='credit' and amount=t.gross-t.credit) then raise exception 'R100 amount';end if;
 t.credit:=t.credit+amount;
 if op='cancel' then t.state:='cancelled';t.dispute:=false;end if;
 p:=p||jsonb_build_object('amount',amount,'original',t.num,'date',today,'number','GW-ST-TEST-'||to_char(today,'YYYY')||'-'||nextval('gewerkora_erp.credits100')::text);
 elsif op in ('pay','refund') and t.state in ('sent','cancelled') then
 amount:=(p->>'amount')::bigint;
 if amount is null or amount not between 1 and 999999999 or (op='pay' and (t.state<>'sent' or t.paid>=t.gross-t.credit)) or
 (op='refund' and amount>t.paid) then raise exception 'R100 amount';end if;
 t.paid:=t.paid+case when op='refund' then -amount else amount end;
 elsif op='dispute' and t.state='sent' then t.dispute:=not t.dispute;
 elsif op='extend' and t.state='sent' and (p->>'due')::date>t.due and t.paid<t.gross-t.credit then t.due:=(p->>'due')::date;
 elsif op='remind' and t.state='sent' and not t.dispute and t.paid<t.gross-t.credit and t.level<4 and t.due<today then
 t.level:=t.level+1;p:=p||jsonb_build_object('level',t.level,'outstanding',t.gross-t.credit-t.paid,'date',today);
 elsif op='commission' and eligible and t.state='sent' and t.paid=plan and t.gross-t.credit=plan and not t.dispute and not checked then t.basis:=key100;
 elsif op='settle' and checked and not settled_ok then t.settled:=key100;
 elsif op='stage' and ready and t.staged is distinct from h then t.staged:=h;
 elsif op='finish' and ready and t.staged=h and t.finished is distinct from h then t.finished:=h;
 else raise exception 'Version changed';end if;
 if op='send' and (jsonb_typeof(p->'files') is not null and jsonb_typeof(p->'files')<>'array') then raise exception 'R100 input';end if;
 if op in ('reject','credit','cancel','refund','dispute','extend','remind') and length(trim(coalesce(p->>'reason','')))<3 then raise exception 'R100 reason';end if;
 if op in ('cancel','credit','refund','pay','dispute','commission') then
 if op<>'commission' then t.basis:=null;end if;t.settled:=null;t.staged:=null;t.finished:=null;
 end if;
 t.rev:=t.rev+1;
 update gewerkora_erp.bills100 set rev=t.rev,num=t.num,state=t.state,doc=t.doc,gross=t.gross,credit=t.credit,paid=t.paid,due=t.due,level=t.level,dispute=t.dispute,
 basis=t.basis,settled=t.settled,staged=t.staged,finished=t.finished,legacy=t.legacy,updated=now() where id=t.id;
 end if;
 insert into gewerkora_erp.events100(bill,actor,op,rev,payload) values(t.id,a,op,t.rev,p);
 return jsonb_build_object('test_only',true,'saved',op,'id',t.id,'num',t.num);
end $$;
revoke all on function gewerkora_erp.finance100(uuid,text,bigint,int,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.finance100(uuid,text,bigint,int,jsonb) to authenticated;
create function public.gw_finance100(j uuid,op text,b bigint,v int,p jsonb)
returns jsonb language sql security invoker set search_path=pg_catalog as $$ select gewerkora_erp.finance100(j,op,b,v,p) $$;
revoke all on function public.gw_finance100(uuid,text,bigint,int,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_finance100(uuid,text,bigint,int,jsonb) to authenticated;
notify pgrst,'reload schema';
