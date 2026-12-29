-- Internal reminders, immutable notes, idempotency keys and source links.
create table gewerkora_erp.control_events620(
 id bigint generated always as identity primary key, actor uuid not null, job uuid not null references gewerkora_v2.jobs(id),
 kind text not null, ref text not null, event text not null, payload jsonb not null, request uuid, created timestamptz not null default now(),unique(actor,request));
create index control620_stream on gewerkora_erp.control_events620(actor,kind,ref,id);
alter table gewerkora_erp.control_events620 enable row level security;
create policy no_direct_access on gewerkora_erp.control_events620 for all using(false) with check(false);
revoke all on gewerkora_erp.control_events620 from public,anon,authenticated,service_role;
revoke all on sequence gewerkora_erp.control_events620_id_seq from public,anon,authenticated,service_role;

create function gewerkora_erp.control620(op text,p jsonb) returns jsonb language plpgsql security definer
 set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=auth.uid();j uuid:=(p->>'job')::uuid;day date:=(now() at time zone 'Europe/Berlin')::date;
 b bills100;m post29;item jsonb;outcome jsonb;key620 text;reason text:=btrim(coalesce(p->>'note',''));due620 date:=nullif(p->>'due','')::date;
 adr text:=lower(btrim(p->>'address'));pid uuid:=(p->>'parent')::uuid;msg uuid:=(p->>'msg')::uuid;bill bigint:=(p->>'bill')::bigint;
 request620 uuid:=(p->>'request')::uuid;v bigint;k text;detail jsonb;state620 text;count620 int:=0;
begin
 if a is null or a is distinct from owner350() or jsonb_typeof(p) is distinct from 'object' or length(p::text)>400000 then raise exception 'R620 session' using errcode='42501';end if;
 perform gewerkora_admin_security.require_lease();
 if j is not null and allowed430(a,j) is not true then raise exception 'R620 scope' using errcode='42501';end if;
 if op='packet' and j is not null then
  return studio600('packet',jsonb_build_object('job',j))||jsonb_build_object(
   'Bearbeitungsverlauf',(select jsonb_agg(to_jsonb(z)-'request' order by z.id) from control_events620 z where z.actor=a and z.job=j),
   'Poststatus',(select jsonb_agg(to_jsonb(z) order by z.id) from trail29 z join post29 y on y.id=z.msg where y.job=j),
   'Postzuordnung',(select jsonb_agg(jsonb_build_object('msg',z.msg,'match',z.matched,'files',z.files)) from intake480 z join post29 y on y.id=z.msg where y.job=j and z.actor=a),
   'Finanzverlauf',(select jsonb_agg(jsonb_build_object('op',z.op,'bill',z.bill,'at',z.at,'rev',z.rev,'amount',z.payload->>'amount','reference',z.payload->>'transaction220','reason',z.payload->>'reason') order by z.id)
    from events100 z join bills100 y on y.id=z.bill where y.job=j and y.actor=a and z.actor=a));
 elsif op='finance' then
  return jsonb_build_object('today',day,'rows',(select coalesce(jsonb_agg(to_jsonb(q) order by q.due,q.id),'[]') from (
   select z.id::text,z.job,z.rev,z.num,z.doc->>'customer' customer,z.doc->>'email' email,z.state,z.delivery280,z.paid,z.credit,z.gross,z.dispute,z.due,z.level,z.finished is not null locked,
   (select coalesce(jsonb_agg(jsonb_build_object('at',e.at,'op',e.op,'amount',e.payload->>'amount','reason',e.payload->>'reason','ref',e.payload->>'transaction220','rev',e.rev) order by e.id desc),'[]') from events100 e where e.bill=z.id and e.actor=a) history,
   (select coalesce(jsonb_agg(jsonb_build_object('id',e.id::text,'at',e.created,'data',e.payload) order by e.id desc),'[]') from control_events620 e where e.actor=a and e.kind='bill' and e.ref=z.id::text) actions
   from bills100 z where z.actor=a and z.state<>'discarded' and (j is null or z.job=j) and allowed430(a,z.job))q),
   'used',(select coalesce(jsonb_agg(z.ref),'[]') from audit220 z where z.actor=a and z.section='finance' and z.action='reconcile'));
 elsif op='mail' then
  return jsonb_build_object('today',day,'rows',(select coalesce(jsonb_agg(to_jsonb(q) order by q.created desc),'[]') from (
   select z.id,z.job,z.kind,z.address,z.subject,z.body,z.created,z.parent,z.attachment,t.due_on,t.done_at,
   (select coalesce(jsonb_agg(jsonb_build_object('id',u.id::text,'state',u.state,'at',u.created,'note',u.note) order by u.id desc),'[]') from trail29 u where u.msg=z.id) history,
   (select coalesce(jsonb_agg(jsonb_build_object('id',e.id::text,'at',e.created,'data',e.payload,'event',e.event) order by e.id desc),'[]') from control_events620 e where e.actor=a and e.kind='mail' and e.ref=z.id::text) actions,
   (select jsonb_build_object('match',i.matched,'files',i.files) from intake480 i where i.actor=a and i.msg=z.id) origin
   from post29 z left join gewerkora_v2.case_tasks t on t.id=z.task and t.job_id=z.job where (j is null or z.job=j) and allowed430(a,z.job))q),
   'pending',(select count(*) from intake480 i where i.actor=a and i.msg is null));
 elsif op='compose' and j is not null then
  return jsonb_build_object('addresses',(select coalesce(jsonb_agg(distinct lower(btrim(contact_email))),'[]') from gewerkora_v2.request_contacts where job_id=j and contact_email is not null),
  'files',(select coalesce(jsonb_agg(jsonb_build_object('id',f.id,'name',f.filename)),'[]') from case_file_archive f
    where f.job_id=j and f.category='email_attachment' and (select e.kind from case_file_events e where e.file_id=f.id order by e.id desc limit 1)='reviewed'),
  'templates',(select coalesce(jsonb_agg(jsonb_build_object('doc',e.doc,'title',e.title,'body',e.body,'rev',e.rev)),'[]') from editions600 e where e.actor=a and e.kind='template' and e.state='approved'
   and not exists(select from editions600 x where x.doc=e.doc and x.rev>e.rev)));
 end if;
 if p->>'confirm' is distinct from 'yes' then raise exception 'R620 confirm';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw620:'||a,0));
 if op='batch' then
  perform gewerkora_admin_security.require_fresh();
  if jsonb_typeof(p->'items') is distinct from 'array' or jsonb_array_length(p->'items') not between 1 and 25
   or exists(select from jsonb_array_elements(p->'items') x group by x->>'bill' having count(*)>1)
   or exists(select from jsonb_array_elements(p->'items') x group by btrim(x->>'ref') having count(*)>1) then raise exception 'R620 duplicate';end if;
  perform pg_advisory_xact_lock(hashtextextended(a::text,220));
  for item in select x from jsonb_array_elements(p->'items') x order by x->>'bill' loop
   select * into strict b from bills100 z where z.id=(item->>'bill')::bigint and z.actor=a;
   if allowed430(a,b.job) is not true or (j is not null and b.job<>j) or b.state<>'sent' or b.delivery280='sent' or b.dispute or b.finished is not null
    or b.rev is distinct from (item->>'rev')::int or b.num is null or b.num is distinct from item->>'num'
    or (item->>'amount')::bigint is distinct from b.gross-b.paid-b.credit or b.gross-b.paid-b.credit not between 1 and 999999999
    or (item->>'date')::date is null or (item->>'date')::date>day or coalesce(length(trim(item->>'ref')),0) not between 1 and 160
    or exists(select from audit220 z where z.actor=a and z.section='finance' and z.action='reconcile' and z.ref=btrim(item->>'ref'))
    then raise exception 'R620 changed';end if;
   perform public.gw_desk220('reconcile',jsonb_build_object('section','finance','confirm','yes','amount',item->>'amount','date',item->>'date','ref',item->>'ref',
     'items',jsonb_build_array(jsonb_build_object('bill',b.id,'rev',b.rev,'num',b.num,'cents',item->>'amount'))));
   count620:=count620+1;
  end loop;
  return jsonb_build_object('applied',count620);
 end if;
 if j is null or (process_state(j)->>'closed')::boolean then raise exception 'R620 closed';end if;
 if bill is not null then
  select * into strict b from bills100 z where z.actor=a and z.job=j and z.id=bill;
  if b.rev is distinct from (p->>'billRev')::int or b.state='discarded' then raise exception 'R620 changed';end if;
 end if;
 if op='draft' then
  if request620 is null or adr is null or exists(select from control_events620 e where e.actor=a and e.request=request620) then raise exception 'R620 duplicate';end if;
  if pid is not null and bill is not null then raise exception 'R620 input';end if;
  if pid is not null then
   if not exists(select from post29 z where z.id=pid and z.job=j and z.address=adr) then raise exception 'R620 contact';end if;
  elsif bill is not null then
   if lower(btrim(b.doc->>'email')) is distinct from adr or b.state<>'sent' or b.delivery280='sent' or b.dispute or b.finished is not null or b.gross<=b.paid+b.credit then raise exception 'R620 changed';end if;
  elsif not exists(select from gewerkora_v2.request_contacts c where c.job_id=j and lower(btrim(c.contact_email))=adr) then raise exception 'R620 contact';end if;
  outcome:=public.gw_post29(j,'out',jsonb_build_object('address',adr,'subject',p->>'subject','body',p->>'body','parent',pid,
    'confirmed',true,'file',nullif(p->>'file',''),'due',due620));
  msg:=(outcome->>'id')::uuid;
  insert into control_events620(actor,job,kind,ref,event,payload,request) values(a,j,'mail',msg::text,'draft',jsonb_build_object('bill',bill,'num',b.num,'billRev',b.rev),request620);
  return outcome;
 elsif op='state' then
  select * into strict m from post29 z where z.job=j and z.id=msg for update;
  state620:=p->>'state';
  if state620 in ('Intern geprüft','Testversand') then
   perform gewerkora_admin_security.require_fresh();
   select e.payload into detail from control_events620 e where e.actor=a and e.kind='mail' and e.ref=msg::text and e.event='draft';
   if detail->>'bill' is not null and not exists(select from bills100 z where z.actor=a and z.job=j and z.id=(detail->>'bill')::bigint and z.rev=(detail->>'billRev')::int
    and not z.dispute and z.finished is null and z.gross>z.paid+z.credit and z.state='sent') then raise exception 'R620 changed';end if;
  end if;
  return public.gw_post29(j,'state',jsonb_build_object('confirmed',true,'id',msg,'rev',p->>'rev','state',state620,'note',reason));
 elsif op='track' then
  if (msg is null)=(bill is null) or length(reason) not between 3 and 500 or due620<day or due620>day+730
    or coalesce(p->>'flag','') not in ('Normal','Wichtig','Warten','Erledigt') then raise exception 'R620 input';end if;
  if msg is not null and not exists(select from post29 z where z.id=msg and z.job=j) then raise exception 'R620 scope';end if;
  k:=case when msg is null then 'bill' else 'mail' end;key620:=coalesce(msg::text,bill::text);
  select coalesce(max(e.id),0) into v from control_events620 e where e.kind=k and e.ref=key620 and e.actor=a;
  if v is distinct from (p->>'rev')::bigint then raise exception 'R620 changed';end if;
  insert into control_events620(actor,job,kind,ref,event,payload) values(a,j,k,key620,'track',jsonb_build_object('flag',p->>'flag','due',case when p->>'flag'<>'Erledigt' then due620 end,'note',reason));
  return jsonb_build_object('saved',true);
 end if;
 raise exception 'R620 input';
end $$;
create function public.gw_control620(op text,p jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $$ select gewerkora_erp.control620(op,p) $$;
revoke all on function gewerkora_erp.control620(text,jsonb),public.gw_control620(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.control620(text,jsonb),public.gw_control620(text,jsonb) to authenticated;
notify pgrst,'reload schema';
