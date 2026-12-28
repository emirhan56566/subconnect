-- CRM for internal test buyers. R190 remains the source of customer numbers and document links.
create table gewerkora_erp.cards550(
 actor uuid not null, code text not null, category text not null, segment text not null,
 people jsonb not null, sites jsonb not null, parent text, primary key(actor,code),check(parent<>code));
create table gewerkora_erp.notes550(
 id uuid primary key default gen_random_uuid(), actor uuid not null, code text not null,
 at timestamptz not null default clock_timestamp(), channel text not null, body text not null,
 due date, done timestamptz,check(done is null or due is not null));
create index notes550_code on gewerkora_erp.notes550(actor,code,at desc);
alter table gewerkora_erp.cards550 enable row level security;
alter table gewerkora_erp.notes550 enable row level security;
create policy restricted on gewerkora_erp.cards550 for all using(false) with check(false);
create policy restricted on gewerkora_erp.notes550 for all using(false) with check(false);
revoke all on gewerkora_erp.cards550,gewerkora_erp.notes550 from public,anon,authenticated,service_role;

create function gewerkora_erp.buyers550(a uuid)
returns table(code text,root text,rev int,saved timestamptz,d jsonb)
language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select m.code,coalesce(c.parent,m.code),m.rev,m.saved,
 jsonb_build_object('name',m.data->>'name','person',m.data->>'person','address',m.data->>'address',
 'email',m.data->>'email','phone',m.data->>'phone','vat',m.data->>'vat','billing',m.data->>'billing',
 'site',m.data->>'site','category',coalesce(c.category,'Offen'),'segment',coalesce(c.segment,'Unbewertet'),
 'people',coalesce(c.people,'[]'),'sites',coalesce(c.sites,'[]'))
 from (select distinct on(code) * from master190 where owner_id=a and kind='buyer' order by code,rev desc)m
 left join cards550 c on c.actor=a and c.code=m.code
 where not exists(select from links190 l where l.owner_id=a and l.kind='buyer' and l.code=m.code and is_pilot_case(l.job))
$$;

create function gewerkora_erp.keys550(d jsonb) returns text[] language sql immutable set search_path=pg_catalog as $$
 with vals as (
 select 'Name' k, d->>'name' v
 union all select 'USt-ID', d->>'vat'
 union all select 'Adresse',d->>'address'
 union all select 'E-Mail',d->>'email'
 union all select 'Telefon',d->>'phone'
 union all select 'E-Mail',x->>'email' from jsonb_array_elements(d->'people') x
 union all select 'Telefon',x->>'phone' from jsonb_array_elements(d->'people') x
 ), norm as (
 select k,case when k='Telefon' then regexp_replace(regexp_replace(v,'[^0-9]','','g'),'^(0049|49|0)','')
 else lower(regexp_replace(btrim(v),'\s+',' ','g')) end val from vals
 )
 select coalesce(array_agg(distinct k||':'||val),'{}') from norm where val<>'' and (k<>'Telefon' or length(val)>=6)
$$;

create function gewerkora_erp.valid550(d jsonb) returns void language plpgsql set search_path=pg_catalog as $$
declare x jsonb;
begin
 if jsonb_typeof(d) is distinct from 'object' or length(d::text)>40000 or
 nullif(btrim(d->>'name'),'') is null or coalesce(d->>'category','') not in ('Privat','Geschäft','Offen')
 or coalesce(d->>'segment','') not in ('Unbewertet','Interessent','Neukunde','Stammkunde','A','B','C','Inaktiv')
 or (d-array['name','person','email','phone','vat','address','billing','site','category','segment','people','sites'])<>'{}'::jsonb
 or exists(select from jsonb_each(d-array['people','sites']) where jsonb_typeof(value)<>'string' or length(value::text)>2002)
 or jsonb_typeof(d->'people') is distinct from 'array' or jsonb_typeof(d->'sites') is distinct from 'array'
 or jsonb_array_length(d->'people')>30 or jsonb_array_length(d->'sites')>30
 then raise exception 'R550 fields';end if;
 for x in select value from jsonb_array_elements(d->'people') loop
  if jsonb_typeof(x)<>'object' or nullif(btrim(x->>'name'),'') is null or
  x-array['name','role','phone','email']<>'{}'::jsonb or exists(select from jsonb_each(x) where jsonb_typeof(value)<>'string' or length(value::text)>502)
  then raise exception 'R550 person';end if;
 end loop;
 for x in select value from jsonb_array_elements(d->'sites') loop
  if jsonb_typeof(x)<>'object' or nullif(btrim(x->>'address'),'') is null or
  x-array['label','address']<>'{}'::jsonb or exists(select from jsonb_each(x) where jsonb_typeof(value)<>'string' or length(value::text)>1002)
  then raise exception 'R550 site';end if;
 end loop;
 if exists(select from jsonb_array_elements((d->'people')||jsonb_build_array(d)) e
 where coalesce(e->>'email','')<>'' and e->>'email' !~ '^[^@[:space:]]+@[^@[:space:]]+[.][^@[:space:]]+$')
 then raise exception 'R550 email';end if;
end $$;

create function gewerkora_erp.crm550(op text,p jsonb) returns jsonb language plpgsql security definer
 set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=auth.uid(); c text:=nullif(p->>'code',''); src text:=p->>'source'; j uuid:=(p->>'job')::uuid;
 today date:=(now() at time zone 'Europe/Berlin')::date; d jsonb; x jsonb; key_list text[]; v int; original jsonb;
 msg text:=btrim(p->>'body'); mode550 text:=p->>'channel'; result jsonb; dup jsonb; ids text[]; keys_seen text[]:='{}';
 summary550 jsonb:='[]'; newcount int:=0; row_no int:=0; assigned text; job_data jsonb; dt date;
begin
 if a is null or a is distinct from owner350() or jsonb_typeof(p) is distinct from 'object' or octet_length(p::text)>1000000
 then raise exception 'R550 owner' using errcode='42501';end if;
 perform gewerkora_admin_security.require_lease();
 if op not in ('list','detail','export') then perform pg_advisory_xact_lock(hashtextextended(a::text,190));end if;
 if j is not null then
  if op not in ('list','link') or not internal540(j) then raise exception 'R550 scope';end if;
  select b.root into assigned from links190 l join buyers550(a)b on b.code=l.code where l.owner_id=a and l.kind='buyer' and l.job=j;
  if op='list' then
   select jsonb_build_object('id',z.id,'title',z.title,'number',case_number_info(j)->>'order_number',
    'code',assigned,'linked',exists(select from links190 where owner_id=a and job=j and kind='buyer'),
    'contact',context190(j)->'buyer') into job_data from gewerkora_v2.jobs z where z.id=j;
  end if;
 end if;
 if op in ('list','export') then
  with b as materialized (select * from buyers550(a)), pool as (
   select b.root,min(n.due) filter(where n.done is null) due,count(n.id) filter(where n.due is not null and n.done is null) reminders
   from b left join notes550 n on n.code=b.code and n.actor=a group by b.root
  ), results as (
   select b.code,b.root,b.rev,b.d,b.saved,pool.due,pool.reminders,
    (select count(distinct l.job) from links190 l join b other on other.code=l.code
     where l.owner_id=a and l.kind='buyer' and other.root=b.root and not is_pilot_case(l.job)
     and not exists(select from case_list_disposition where job_id=l.job and state='trash')
     and exists(select from case_numbers where kind='order' and job_id=l.job)) orders
   from b join pool using(root) join b parent on parent.code=b.root
  )
  select jsonb_build_object('today',today,'job',job_data,'rows',coalesce(jsonb_agg(to_jsonb(r) order by due nulls last,saved desc,code),'[]')) into result from results r;
  return result;
 end if;
 if op in ('preview','import','save') then
  if op='save' then
   if c is not null then
    select rev into v from buyers550(a) where code=c and root=c;
    if not found or v is distinct from (p->>'rev')::int then raise exception 'R550 conflict';end if;
    select data into original from master190 where owner_id=a and code=c and rev=v and kind='buyer';
   end if;
   p:=p||jsonb_build_object('rows',jsonb_build_array(p->'d'));
  elsif c is not null or jsonb_typeof(p->'rows') is distinct from 'array' or jsonb_array_length(p->'rows') not between 1 and 100
   or (op='import' and p->>'confirm' is distinct from 'yes') then raise exception 'R550 import';end if;
  for d in select value from jsonb_array_elements(p->'rows') loop
   row_no:=row_no+1;
   perform valid550(d);key_list:=keys550(d);
   select coalesce(jsonb_agg(distinct b.root),'[]') into dup from buyers550(a)b
    where b.root is distinct from c and keys550(b.d)&&key_list;
   if keys_seen&&keys550(d) then dup:=dup||'["CSV"]'::jsonb;end if;
   if op='save' and dup<>'[]' and p->>'separate' is distinct from 'yes' then return jsonb_build_object('duplicates',dup);end if;
   summary550:=summary550||jsonb_build_object('row',row_no,'skip',dup<>'[]','duplicates',dup);
   if op<>'save' and dup<>'[]' then continue;end if;
   keys_seen:=keys_seen||keys550(d);
   if op='preview' then continue;end if;
   x:=public.gw_master190('save',null,jsonb_build_object('kind','buyer','code',c,'rev',coalesce(v,0),'separate','yes',
    'data',coalesce(original,'{}')||(d-array['people','sites','segment','category'])));
   if x->>'saved' is distinct from 'true' then raise exception 'R550 not saved';end if;
   insert into cards550(actor,code,category,segment,people,sites)
   values(a,x->>'code',d->>'category',d->>'segment',d->'people',d->'sites')
   on conflict(actor,code) do update set category=excluded.category,segment=excluded.segment,people=excluded.people,sites=excluded.sites;
   newcount:=newcount+1;
  end loop;
  if op='import' and (select jsonb_agg(z->'skip') from jsonb_array_elements(summary550)z) is distinct from p->'skip'
  then raise exception 'R550 preview changed';end if;
  return jsonb_build_object('saved',newcount,'code',x->>'code','result',summary550);
 end if;
 select rev into v from buyers550(a) where code=c and root=c;
 if not found then raise exception 'R550 customer';end if;
 select array_agg(b.code) into ids from buyers550(a)b where b.root=c;

 if op='detail' then
  with jobs as materialized (
   select z.id,z.title,z.region,z.status,z.created_at,case_number_info(z.id) numbers,internal540(z.id) active,l.code,
    exists(select from case_numbers where kind='order' and job_id=z.id) is_order,
    case when z.currency='EUR' then z.budget_cents end budget
   from links190 l join gewerkora_v2.jobs z on z.id=l.job
   where l.owner_id=a and l.kind='buyer' and l.code=any(ids) and not is_pilot_case(z.id)
    and not exists(select from case_list_disposition where job_id=z.id and state='trash')
  ), bills as (
   select b.* from bills100 b join jobs z on z.id=b.job where z.is_order and b.actor=a and b.state='sent'
    and coalesce(b.delivery280,'delivered')='delivered' and not b.dispute
    and b.doc->>'recipient190'='buyer' and b.doc->>'number190'=any(ids)
  ), activity as (
   select id::text,code,at,channel,body,due,done from notes550 where actor=a and code=any(ids)
   union all select null,code,saved,'Stammdaten','Version '||rev,null,null from master190
     where owner_id=a and code=any(ids) and kind='buyer'
   union all select null,jobs.code,h.recorded_at,'Kontaktänderung',jobs.title,null,null
     from gewerkora_admin_security.case_contact_history h join jobs on jobs.id=h.job_id
   union all select null,jobs.code,m.created_at,case when m.from_owner then 'Nachricht ausgehend' else 'Nachricht eingehend' end,
    left(m.body,1500),null,null from gewerkora_v2.customer_messages m join jobs on jobs.id=m.job_id
   union all select null,jobs.code,jobs.created_at,case when is_order then 'Auftrag' else 'Anfrage' end,jobs.title,null,null from jobs
  )
  select jsonb_build_object('today',today,'code',c,
   'available',(select coalesce(jsonb_agg(jsonb_build_object('id',z.id,'title',z.title,
     'number',case_number_info(z.id)->>'order_number') order by z.created_at desc),'[]')
     from case_numbers n join gewerkora_v2.jobs z on z.id=n.job_id
     where n.kind='order' and internal540(z.id) and not exists(select from links190 l where l.owner_id=a and l.job=z.id and l.kind='buyer')),
   'members',(select jsonb_agg(to_jsonb(t) order by t.code=c desc,t.code) from buyers550(a)t where t.root=c),
   'jobs',coalesce((select jsonb_agg(to_jsonb(z) order by created_at desc) from jobs z),'[]'),
   'history',coalesce((select jsonb_agg(to_jsonb(h) order by at desc,id) from activity h),'[]'),
   'value',jsonb_build_object('orders',(select count(*) from jobs where is_order),
    'budget',(select sum(budget) from jobs where is_order and status not in ('rejected','cancelled','expired')),
    'known',(select count(budget) from jobs where is_order and status not in ('rejected','cancelled','expired')),
    'bills',(select count(*) from bills),'billed',(select sum(gross-credit) from bills),
    'paid',(select sum(paid) from bills),'open',(select sum(greatest(0,gross-credit-paid)) from bills)),
   'matches',(select coalesce(jsonb_agg(to_jsonb(r)),'[]') from (
     select distinct b.root code,b.d->>'name' name,b.rev, array(select distinct split_part(k,':',1)
     from buyers550(a)t cross join lateral unnest(keys550(t.d)) k where t.root=c and k=any(keys550(b.d))) reasons
     from buyers550(a)b where b.code=b.root and b.root<>c and
     exists(select from buyers550(a)t where t.root=c and keys550(t.d)&&keys550(b.d)))r))
  into result;
  return result;
 end if;
 if v is distinct from (p->>'rev')::int then raise exception 'R550 conflict';end if;
 if op='link' and j is not null and p->>'confirm'='yes' then
  perform 1 from gewerkora_v2.jobs where id=j for update;
  if not internal540(j) or exists(select from links190 where owner_id=a and job=j and kind='buyer') then raise exception 'R550 linked';end if;
  perform public.gw_master190('link',j,jsonb_build_object('code',c,'kind','buyer'));
  insert into notes550(actor,code,channel,body) values(a,c,'Zuordnung',case_number_info(j)->>'order_number');
 elsif op='note' then
  dt:=nullif(p->>'due','')::date;
  if coalesce(mode550,'') not in ('Telefon','E-Mail','Termin','Notiz','Vor Ort') or coalesce(length(msg),0) not between 1 and 2000
   or dt not between today-3650 and today+3650 then raise exception 'R550 note';end if;
  insert into notes550(actor,code,channel,body,due) values(a,c,mode550,msg,dt);
 elsif op='done' then
  update notes550 set done=clock_timestamp() where actor=a and code=any(ids) and id=(p->>'id')::uuid and due is not null and done is null;
  if not found then raise exception 'R550 reminder';end if;
 elsif op='merge' and src<>c and p->>'confirm'=src and coalesce(length(msg),0) between 3 and 300 then
  if not exists(select from buyers550(a)b where b.code=b.root and b.code=src and b.rev=(p->>'version')::int and
   exists(select from buyers550(a)t where t.root=c and keys550(t.d)&&keys550(b.d))) then raise exception 'R550 match';end if;
  insert into cards550(actor,code,category,segment,people,sites,parent)
   select a,b.code,b.d->>'category',b.d->>'segment',b.d->'people',b.d->'sites',c from buyers550(a)b where b.root=src
   on conflict(actor,code) do update set parent=c;
  insert into notes550(actor,code,channel,body) values(a,c,'Zusammenführung',src||' → '||c||' · '||msg);
 else raise exception 'R550 action';end if;
 return '{"saved":true}';
end $$;

create function public.gw_crm550(op text,p jsonb) returns jsonb language sql security invoker
 set search_path=pg_catalog as $$select gewerkora_erp.crm550(op,p)$$;
revoke all on function gewerkora_erp.buyers550(uuid),gewerkora_erp.keys550(jsonb),gewerkora_erp.valid550(jsonb),
 gewerkora_erp.crm550(text,jsonb),public.gw_crm550(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.crm550(text,jsonb),public.gw_crm550(text,jsonb) to authenticated;
notify pgrst,'reload schema';
