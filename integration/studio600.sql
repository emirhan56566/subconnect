-- Owner-only test workspace, immutable document revisions and assessment snapshots.
create table gewerkora_erp.editions600(
 actor uuid not null,doc uuid not null,rev int not null,job uuid references gewerkora_v2.jobs(id),
 kind text not null check(kind in ('document','template','lv')),category text not null,title text not null,body text not null,
 extra jsonb not null,state text not null check(state in ('draft','pending','approved','returned')),
 reason text not null,original int,filename text,content bytea,saved timestamptz not null default now(),
 primary key(doc,rev),check((job is null)=(kind='template')));
create index editions600_case on gewerkora_erp.editions600(actor,job,saved);
create table gewerkora_erp.rounds600(
 lot uuid not null,rev int not null,actor uuid not null,job uuid not null references gewerkora_v2.jobs(id),
 action text not null,payload jsonb not null,saved timestamptz not null default now(),primary key(lot,rev));
alter table gewerkora_erp.editions600 enable row level security;
alter table gewerkora_erp.rounds600 enable row level security;
create policy no_direct_access on gewerkora_erp.editions600 for all using(false) with check(false);
create policy no_direct_access on gewerkora_erp.rounds600 for all using(false) with check(false);
revoke all on gewerkora_erp.editions600,gewerkora_erp.rounds600 from public,anon,authenticated,service_role;

create function gewerkora_erp.library600(a uuid,j uuid)
 returns table(src text,doc uuid,rev text,job uuid,kind text,category text,title text,body text,state text,saved timestamptz,meta jsonb)
 language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select * from (
 select 'studio'::text src,e.doc,e.rev::text,e.job,e.kind,e.category,e.title,e.body,e.state,e.saved,
 jsonb_build_object('reason',e.reason,'extra',e.extra,'original',e.original,'filename',e.filename) from editions600 e where e.actor=a
 union all select 'order',o.document_id,o.id::text,o.job_id,'document',o.kind,o.title,o.body,o.state,o.created_at,'{}'
 from order_doc_versions o where o.state<>'deleted' and not exists(select from order_doc_versions h where h.document_id=o.document_id and h.job_id=o.job_id and h.state='deleted' and h.id>o.id)
 union all select 'scan',s.file_id,s.rev::text,s.job,'document',s.category,s.title,s.body,'scan',s.at_time,jsonb_build_object('image',s.image is not null)
 from scans390 s where s.actor=a
 union all select 'file',f.id,'1',f.job_id,'document',f.category,f.filename,f.source_note,coalesce(l.kind,'stored'),f.created_at,
 jsonb_build_object('mime',f.mime,'digest',f.sha256,'size',octet_length(f.bytes),'filename',f.filename)
 from case_file_archive f left join lateral(select kind from case_file_events where file_id=f.id order by id desc limit 1)l on true
 where coalesce(l.kind,'stored') not in ('rejected','withdrawn')
 union all select 'pdf',d.id,'1',d.job_id,'document',d.category,d.title,d.filename,'stored',d.created_at,
 jsonb_build_object('digest',d.sha256_hex,'size',octet_length(d.content),'filename',d.filename,'previous',d.previous_id)
 from documents d where d.actor_id=a
 union all select 'vault',v.id,'1',v.job,'document',v.kind,v.title,'','sealed',v.created,
 jsonb_build_object('mime',v.mime,'digest',v.digest,'size',v.size_bytes,'filename',v.title)
 from vault430 v where v.actor=a and v.sealed is not null
 union all select 'inbox',f.job,f.slot::text,f.job,'document','Anfrageanhang','Anlage '||f.slot||' · '||f.kind,
 'Externe Testdatei ohne Virenprüfung','stored',z.created_at,jsonb_build_object('size',octet_length(f.content),'filename','Anlage-'||f.slot||'.'||f.kind)
 from gw_intake530.files f join gewerkora_v2.jobs z on z.id=f.job
 union all select 'trial',i.job,i.id::text,i.job,'document','Testrechnung','Testrechnung '||i.id,
 'Archivierter Testbeleg','stored',i.issued::timestamptz,jsonb_build_object('size',octet_length(i.pdf))
 from invoice_trials83 i where i.actor=a and i.pdf is not null and i.retired is null
 union all select 'artifact',c.document_id,z.format,c.job_id,'document','Testbeleg',b.document_number||' · '||z.format,
 case when z.format='pdf_preview' then b.document_number else convert_from(z.content,'utf8') end,
 'stored',z.created_at,jsonb_build_object('size',octet_length(z.content),'digest',z.sha256_hex)
 from case_invoices c join gewerkora_billing.test_documents b on b.id=c.document_id
 join gewerkora_billing.test_artifacts z on z.document_id=b.id
 where c.actor_id=a and z.format in ('pdf_preview','ubl_prototype','cii_prototype')
 ) b where (j is null or b.job=j) and ((b.job is null and b.kind='template') or allowed430(a,b.job))
$$;
create function gewerkora_erp.lots600(a uuid,j uuid) returns jsonb language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select coalesce(jsonb_agg(to_jsonb(k) order by k.created desc,k.id),'[]') from (
 select l.id,l.job,l.title,l.region,l.trade,l.lines,l.created,l.deadline,l.cancelled,
 (select coalesce(jsonb_agg(jsonb_build_object('partner',i.partner,'name',m.name,'state',i.state,'prices',i.prices,'total',i.total,
 'answered',i.answered,'seen',i.seen,'valid',i.valid,'cleared',coalesce(d.verified and not d.blocked and d.valid>=(now() at time zone 'Europe/Berlin')::date
 and d.account=i.recipient and not hold55(i.partner),false)) order by i.partner),'[]')
 from invites55 i left join partner_master m on m.id=i.partner left join directory55 d on d.partner=i.partner where i.lot=l.id) bids,
 (select coalesce(jsonb_agg(jsonb_build_object('id',t.id::text,'action',t.action,'data',t.payload,'at',t.created) order by t.id),'[]')
 from audit220 t where t.actor=a and t.section='tender' and t.ref=l.id::text) trail,
 (select coalesce(jsonb_agg(jsonb_build_object('id',t.id::text,'action',t.kind,'data',t.data,'at',t.created) order by t.id),'[]')
 from notes480 t where t.actor=a and t.kind in ('award','addendum') and t.ref=l.id::text) notes,
 (select coalesce(jsonb_agg(jsonb_build_object('rev',r.rev,'action',r.action,'data',r.payload,'at',r.saved) order by r.rev),'[]')
 from rounds600 r where r.actor=a and r.lot=l.id) rounds
 from lots55 l where l.actor=a and (j is null or l.job=j) and allowed430(a,l.job))k
$$;

create function gewerkora_erp.matrix600(t jsonb,w jsonb,marks jsonb,day date) returns jsonb
 language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare b jsonb; mark jsonb; results jsonb:='[]'; best bigint; value bigint; base bigint; offer bigint; rating numeric;
begin
 if jsonb_typeof(w) is distinct from 'array' or jsonb_array_length(w)<>4
 or exists(select from jsonb_array_elements_text(w) x where x is null or x!~'^[0-9]{1,3}$')
 or (select sum(x::int) from jsonb_array_elements_text(w)x)<>100 then raise exception 'R600 weights';end if;
 for b in select * from jsonb_array_elements(t->'bids') loop
  if b->>'cleared' is distinct from 'true' or b->>'state' is distinct from 'Angebot' or coalesce((b->>'valid')::date<day,true)
    or jsonb_array_length(b->'prices') is distinct from jsonb_array_length(t->'lines') then continue;end if;
  select sum(round((p.prices#>>'{}')::numeric*(t->'lines'->(p.idx::int-1)->>'qty')::numeric)) into base
   from jsonb_array_elements(b->'prices') with ordinality p(prices,idx);
  if base is distinct from (b->>'total')::bigint or base is null or base<=0
    or exists(select from jsonb_array_elements_text(b->'prices') x where x is null or x!~'^[1-9][0-9]{0,8}$') then continue;end if;
  select (x#>>'{data,amount}')::bigint into offer from jsonb_array_elements(t->'rounds') x
   where x->>'action'='offer' and x#>>'{data,partner}'=b->>'partner' order by (x->>'rev')::int desc limit 1;
  value:=coalesce(offer,base)+coalesce((select sum((x#>>'{data,amount}')::bigint) from jsonb_array_elements(t->'notes') x
   where x->>'action'='addendum' and x#>>'{data,partner}'=b->>'partner'),0);
  if value<=0 then raise exception 'R600 amount';end if;
  mark:=marks->(b->>'partner');
  if jsonb_typeof(mark) is distinct from 'array' or jsonb_array_length(mark)<>3
    or exists(select from jsonb_array_elements_text(mark) x where x is null or x!~'^([0-9]|10)$') then raise exception 'R600 marks';end if;
  best:=least(best,value);
  results:=results||jsonb_build_array(b||jsonb_build_object('marks',mark,'value',value,'negotiated',offer));
 end loop;
 if best is null then raise exception 'R600 bids';end if;
 return (select jsonb_agg(x||jsonb_build_object('points',points) order by points desc,(x->>'value')::bigint,x->>'partner')
 from (select x,round((w->>0)::numeric*best/(x->>'value')::numeric+
   ((w->>1)::numeric*(x#>>'{marks,0}')::int+(w->>2)::numeric*(x#>>'{marks,1}')::int+(w->>3)::numeric*(x#>>'{marks,2}')::int)/10,2) points
  from jsonb_array_elements(results) x)s);
end $$;

create function gewerkora_erp.studio600(op text,p jsonb) returns jsonb language plpgsql security definer
 set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=auth.uid();j uuid:=(p->>'job')::uuid;d uuid:=(p->>'doc')::uuid;l uuid:=(p->>'lot')::uuid;
 partner uuid:=(p->>'partner')::uuid;day date:=(now() at time zone 'Europe/Berlin')::date;
 prev editions600;v int;body text;k text;title text;cat text;why text:=btrim(coalesce(p->>'note',''));state text;
 raw bytea;orig int;filename text;extra jsonb;res jsonb;t jsonb;b jsonb;m jsonb;lastrow jsonb;memo jsonb;amt bigint;
begin
 if a is null or a is distinct from owner350() or jsonb_typeof(p) is distinct from 'object' or length(p::text)>6600000
 then raise exception 'R600 session' using errcode='42501';end if;
 perform gewerkora_admin_security.require_lease();
 if j is not null and allowed430(a,j) is not true then raise exception 'R600 scope' using errcode='42501';end if;
 if op='index' then
  return jsonb_build_object('today',day,'jobs',(select coalesce(jsonb_agg(to_jsonb(q) order by q.title),'[]') from
    (select z.id,z.title,z.region,z.sector,case_number_info(z.id) numbers,coalesce(r.trade,z.sector) trade
     from gewerkora_v2.jobs z left join gewerkora_v2.test_request_details r on r.job_id=z.id
     where z.kind in ('request','direct','sos') and allowed430(a,z.id))q));
 elsif op='search' then
  return jsonb_build_object('rows',(select coalesce(jsonb_agg(to_jsonb(q) order by q.saved desc,q.doc,q.rev desc),'[]') from
   (select s.src,s.doc,s.rev,s.job,s.kind,s.category,s.title,s.state,s.saved from library600(a,j) s
    where position(lower(left(trim(coalesce(p->>'q','')),200)) in lower(concat_ws(' ',s.title,s.body,s.category)))>0)q));
 elsif op='read' then
  select to_jsonb(s) into strict res from library600(a,j) s where s.job is not distinct from j and s.doc=d and s.rev=p->>'rev' and s.src=p->>'src';
  return res;
 elsif op='binary' and j is not null then
  if p->>'src'='studio' then
   select o.content into raw from editions600 e join editions600 o on o.doc=e.doc and o.rev=e.original
    where e.actor=a and e.job=j and e.doc=d and e.rev=(p->>'rev')::int;
  elsif p->>'src'='scan' then select image into raw from scans390 where actor=a and job=j and file_id=d and rev=(p->>'rev')::int;
  elsif p->>'src'='pdf' then select content into raw from documents where actor_id=a and job_id=j and id=d;
  elsif p->>'src'='inbox' and d=j then return public.gw_inbox530(j,(p->>'rev')::int);
  elsif p->>'src'='trial' and d=j then select i.pdf into raw from invoice_trials83 i where i.actor=a and i.job=j and i.id=(p->>'rev')::bigint and i.retired is null;
  elsif p->>'src'='artifact' then select z.content into raw from case_invoices c join gewerkora_billing.test_artifacts z on z.document_id=c.document_id
    where c.actor_id=a and c.job_id=j and c.document_id=d and z.format=p->>'rev' and z.format in ('pdf_preview','ubl_prototype','cii_prototype');
  elsif p->>'src'='file' then return case_file_read_record(j,d);end if;
  if raw is null then raise exception 'R600 missing';end if;
  return jsonb_build_object('data',encode(raw,'base64'));
 elsif op='lots' then return jsonb_build_object('lots',lots600(a,j));
 elsif op='packet' and j is not null then
  return jsonb_build_object('job',(select jsonb_build_object('id',id,'title',z.title,'region',region,'description',public_description,'numbers',case_number_info(j))
    from gewerkora_v2.jobs z where z.id=j),'process',process_state(j),
   'contacts',(select jsonb_agg(jsonb_build_object('name',contact_name,'email',contact_email,'phone',contact_phone)) from gewerkora_v2.request_contacts where job_id=j),
   'tasks',(select jsonb_agg(to_jsonb(z) order by z.created_at) from gewerkora_v2.case_tasks z where job_id=j),
   'notes',(select jsonb_agg(to_jsonb(z) order by z.created_at) from gewerkora_v2.case_notes z where job_id=j),
   'candidates',(select jsonb_agg(to_jsonb(z) order by z.created_at) from gewerkora_v2.case_candidates z where job_id=j),
   'offers',(select jsonb_agg(to_jsonb(z) order by z.created_at) from received_offers z where job_id=j),
   'history',(select jsonb_agg(to_jsonb(z) order by z.id) from process_events z where job_id=j),
   'lv',(select jsonb_agg(to_jsonb(z) order by z.id) from lv_versions z where job_id=j),
   'mail',(select jsonb_agg(to_jsonb(z) order by z.created) from post29 z where job=j),
   'bills',(select jsonb_agg(to_jsonb(z)-'layout400' order by z.id) from bills100 z where z.actor=a and z.job=j),
   'Anfragedetails',(select jsonb_agg(to_jsonb(z)) from gewerkora_v2.test_request_details z where z.job_id=j),
   'Auftragsstand',(select jsonb_agg(to_jsonb(z)) from gewerkora_v2.case_work z where z.job_id=j),
   'Kundenpost',(select jsonb_agg(to_jsonb(z)) from gewerkora_v2.customer_messages z where z.job_id=j),
   'Gespräche',(select jsonb_agg(to_jsonb(z)) from call_sessions z where z.job_id=j),
   'Kontakte im Prozess',(select jsonb_agg(to_jsonb(z)) from process_contact_records z where z.job_id=j),
   'Prozessnotizen',(select jsonb_agg(to_jsonb(z)) from process_work_notes z where z.job_id=j),
   'Terminplan',(select jsonb_agg(to_jsonb(z)) from process_schedules z where z.job_id=j),
   'Projektereignisse',(select jsonb_agg(to_jsonb(z)) from project_control_events z where z.job_id=j),
   'Auftragseinträge',(select jsonb_agg(to_jsonb(z)) from case_entries z where z.job_id=j),
   'Postentwürfe',(select jsonb_agg(to_jsonb(z)) from case_mail_drafts z where z.job_id=j),
   'Kostenversionen',(select jsonb_agg(to_jsonb(z)) from case_cost_versions z where z.job_id=j),
   'Kundenbudget',(select jsonb_agg(to_jsonb(z)) from customer_budget_versions z where z.job_id=j),
   'Angebotsprüfung',(select jsonb_agg(to_jsonb(z)) from lv_received_offer_reviews z where z.job_id=j),
   'Fachbetriebsverlauf',(select jsonb_agg(to_jsonb(z)) from candidate_case_events z where z.job_id=j),
   'Qualität',(select jsonb_agg(to_jsonb(z)) from quality_records z where z.job_id=j),
   'Support',(select jsonb_agg(to_jsonb(z)) from support_tickets z where z.job_id=j),
   'Abschluss',(select jsonb_agg(to_jsonb(z)) from order_closure_reviews z where z.job_id=j),
   'Vergütung',(select jsonb_agg(to_jsonb(z)) from fee_plans z where z.job_id=j),
   'Auftragshistorie',(select jsonb_agg(to_jsonb(z)) from log540 z where z.job=j),
   'lots',lots600(a,j),'documents',(select coalesce(jsonb_agg(to_jsonb(s) order by s.saved,s.doc,s.rev),'[]') from library600(a,j) s));
 elsif op='source' and j is not null then
  return jsonb_build_object('text',(select public_description from gewerkora_v2.jobs where id=j),
   'lv',(select payload from lv_versions where job_id=j order by id desc limit 1));
 end if;
 if p->>'confirm' is distinct from 'yes' then raise exception 'R600 confirm';end if;
 perform pg_advisory_xact_lock(hashtextextended('gewerkora:studio600',0));
 if op in ('save','submit','approve','return') then
  d:=coalesce(d,gen_random_uuid());
  select * into prev from editions600 e where e.doc=d order by e.rev desc limit 1;
  v:=coalesce(prev.rev,0);
  if v is distinct from (p->>'rev')::int or (v>0 and (prev.actor<>a or prev.job is distinct from j))
   then raise exception 'R600 changed' using errcode='40001';end if;
  orig:=prev.original;filename:=prev.filename;
  if op='save' then
   k:=p->>'kind';title:=btrim(p->>'title');body:=p->>'body';cat:=btrim(p->>'category');extra:=coalesce(p->'extra','{}');state:='draft';
   if prev.extra ? 'lot' or extra ? 'lot' or k is null or k not in ('document','template','lv') or (j is null)<>(k='template') or v>0 and (k<>prev.kind or prev.state='pending')
    or coalesce(length(title),0) not between 2 and 180 or coalesce(length(btrim(body)),0) not between 1 and 48000
    or coalesce(length(cat),0) not between 2 and 80 or jsonb_typeof(extra)<>'object' or length(extra::text)>450000
    or (k='lv' and (jsonb_typeof(extra->'lines') is distinct from 'array' or jsonb_array_length(extra->'lines') not between 1 and 100))
    then raise exception 'R600 input';end if;
   if nullif(p->>'data','') is not null then
    raw:=decode(p->>'data','base64');filename:=left(p->>'filename',190);
    if k='template' or coalesce(length(filename),0)<3 or octet_length(raw) not between 8 and 4194304
     or not (substring(raw,1,5)=decode('255044462d','hex') or substring(raw,1,3)=decode('ffd8ff','hex') or substring(raw,1,8)=decode('89504e470d0a1a0a','hex'))
     or (select coalesce(sum(octet_length(e.content)),0) from editions600 e where e.job=j)+octet_length(raw)>25165824 then raise exception 'R600 file';end if;
    orig:=v+1;
   end if;
  else
   if v=0 or not ((op='submit' and prev.state='draft') or (op in ('return','approve') and prev.state='pending'))
    or length(why) not between 4 and 500 then raise exception 'R600 review';end if;
   if op='approve' then perform gewerkora_admin_security.require_fresh();end if;
   state:=case op when 'submit' then 'pending' when 'approve' then 'approved' else 'returned' end;
   k:=prev.kind;title:=prev.title;body:=prev.body;cat:=prev.category;extra:=prev.extra;
  end if;
  insert into editions600 values(a,d,v+1,j,k,cat,title,body,extra,state,left(why,500),orig,filename,raw,now());
  return jsonb_build_object('doc',d,'rev',v+1,'state',state);
 end if;
 if op in ('matrix','offer','negotiate','shortlist','recommend','withdraw','addendum','award') then
  perform 1 from lots55 z where z.id=l and z.actor=a and z.job=j and z.cancelled is null for update;
  if not found or (process_state(j)->>'closed')::boolean or length(why) not between 4 and 500 then raise exception 'R600 locked';end if;
  perform 1 from invites55 i where i.lot=l order by i.partner for update;
  perform 1 from directory55 z where z.partner in(select i.partner from invites55 i where i.lot=l) order by z.partner for update;
  select x into strict t from jsonb_array_elements(lots600(a,j)) x where x->>'id'=l::text;
  v:=jsonb_array_length(t->'rounds');lastrow:=t#>'{rounds,-1}';
  if v is distinct from (p->>'rev')::int or t->'bids' is distinct from p->'bids'
   or coalesce(t#>>'{trail,-1,id}','0') is distinct from p->>'audit'
   or coalesce(t#>>'{notes,-1,id}','0') is distinct from p->>'noteRev'
   then raise exception 'R600 changed';end if;
  if exists(select from jsonb_array_elements(t->'notes') x where x->>'action'='award') then raise exception 'R600 locked';end if;
  if op not in ('matrix','withdraw') then
   select x into b from jsonb_array_elements(t->'bids') x where x->>'partner'=partner::text and x->>'cleared'='true'
    and x->>'state'='Angebot' and (x->>'valid')::date>=day and (x->>'total')::bigint>0;
   if b is null then raise exception 'R600 bids';end if;
  end if;
  if op in ('matrix','offer','negotiate','shortlist','addendum') and t#>>'{trail,-1,action}'='recommend' then raise exception 'R600 withdraw';end if;
  if op in ('offer','addendum') then
   if coalesce(p->>'amount','') !~ '^-?[1-9][0-9]{0,10}$' then raise exception 'R600 amount';end if;
   amt:=(p->>'amount')::bigint;
   if (op='offer' and amt<=0) or
    (case when op='offer' then amt else amt+coalesce((select (x#>>'{data,amount}')::bigint from jsonb_array_elements(t->'rounds') x
      where x->>'action'='offer' and x#>>'{data,partner}'=partner::text order by (x->>'rev')::int desc limit 1),(b->>'total')::bigint) end)
      +coalesce((select sum((x#>>'{data,amount}')::bigint) from jsonb_array_elements(t->'notes') x
      where x->>'action'='addendum' and x#>>'{data,partner}'=partner::text),0)<=0 then raise exception 'R600 amount';end if;
  end if;
  if op in ('matrix','recommend','award') then
   m:=matrix600(t,p->'weights',p->'marks',day);
   if op<>'matrix' then
    perform gewerkora_admin_security.require_fresh();
    if lastrow->>'action' is distinct from 'matrix' or lastrow#>'{data,ranking}' is distinct from m
     or lastrow#>'{data,weights}' is distinct from p->'weights' or lastrow#>'{data,bids}' is distinct from t->'bids'
     or lastrow#>'{data,notes}' is distinct from t->'notes' or m#>>'{0,partner}' is distinct from partner::text
     then raise exception 'R600 matrix';end if;
   end if;
  end if;
  if op in ('offer','matrix') then
   memo:=jsonb_build_object('partner',case when op='offer' then partner end,'note',why,'amount',amt,
    'weights',case when op='matrix' then p->'weights' end,'ranking',m,'bids',t->'bids','lines',t->'lines','notes',t->'notes','audit',p->>'audit');
   insert into rounds600 values(l,v+1,a,j,op,memo,now());
  elsif op in ('award','addendum') then
   perform public.gw_hub480(op,jsonb_build_object('lot',l,'partner',partner,'rev',p->>'noteRev','audit',nullif(p->>'audit','0'),
    'amount',amt,'note',why,'confirm','yes'));
   if op='award' then
    select x into strict t from jsonb_array_elements(lots600(a,j)) x where x->>'id'=l::text;
    insert into editions600 values(a,gen_random_uuid(),1,j,'document','Vergabeprotokoll',left('Testvergabe · '||(t->>'title'),180),
     'Interne Testentscheidung · '||(m#>>'{0,name}')||' · '||(m#>>'{0,points}')||' Punkte · '||why,
     jsonb_build_object('lot',t,'ranking',m),'approved',why,null,null,null,now());
   end if;
  else
   perform public.gw_desk220(op,jsonb_build_object('section','tender','confirm','yes','ref',l,'partner',partner,
    'rev',p->>'audit','target',p->>'amount','note',why));
  end if;
  return jsonb_build_object('saved',true);
 end if;
 raise exception 'R600 input';
end $$;
create function public.gw_studio600(op text,p jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $$ select gewerkora_erp.studio600(op,p) $$;
revoke all on function gewerkora_erp.library600(uuid,uuid),gewerkora_erp.lots600(uuid,uuid),gewerkora_erp.matrix600(jsonb,jsonb,jsonb,date),gewerkora_erp.studio600(text,jsonb),public.gw_studio600(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.studio600(text,jsonb),public.gw_studio600(text,jsonb) to authenticated;
notify pgrst,'reload schema';
