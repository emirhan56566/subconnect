-- R401–430 · staging only. Ordinary roles can never set a digest or overwrite an original.
create table gewerkora_erp.vault430 (
 id uuid primary key default gen_random_uuid(), actor uuid not null, job uuid,
 kind text not null check(kind in ('invoice','cancel','credit','incoming','contract','offer','proof','photo','file','xml')),
 title text not null, bill bigint references gewerkora_erp.bills100, evt bigint unique references gewerkora_erp.events100,
 receipt bigint unique references gewerkora_erp.audit220, attachment uuid unique,
 mime text not null, digest text check(digest ~ '^[0-9a-f]{64}$'), size_bytes bigint check(size_bytes>0),
 source text not null check(source in ('bucket','xml','legacy','attachment')),
 created timestamptz not null default now(), sealed timestamptz,
 check ((digest is null)=(size_bytes is null) and (sealed is null)=(digest is null))
);
create index vault430_actor on gewerkora_erp.vault430(actor,created desc);
create index vault430_job on gewerkora_erp.vault430(job,bill);
create index vault430_sha on gewerkora_erp.vault430(actor,digest);
create unique index vault430_bill on gewerkora_erp.vault430(bill) where kind='invoice';
create unique index vault430_upload on gewerkora_erp.vault430(actor,job,digest) where source='bucket' and bill is null;
create table gewerkora_erp.log430 (
 id bigint generated always as identity primary key, actor uuid not null, file_id uuid not null references gewerkora_erp.vault430,
 action text not null, at_time timestamptz not null default now(), review_on date, hold boolean, note text
);
create index log430_file on gewerkora_erp.log430(file_id,id desc);
create index log430_actor on gewerkora_erp.log430(actor,id desc);
alter table gewerkora_erp.vault430 enable row level security;
alter table gewerkora_erp.log430 enable row level security;
revoke all on gewerkora_erp.vault430,gewerkora_erp.log430 from public,anon,authenticated,service_role;

create function gewerkora_erp.lock430() returns trigger language plpgsql set search_path=pg_catalog as $$
begin
 if tg_table_name='vault430' and tg_op='UPDATE' then
  if old.digest is null and new.digest is not null and
     (to_jsonb(new)-'digest'-'sealed'-'size_bytes')=(to_jsonb(old)-'digest'-'sealed'-'size_bytes') then return new;end if;
 end if;
 raise exception 'R430 immutable';
end $$;
create trigger frozen430 before update or delete on gewerkora_erp.vault430 for each row execute function gewerkora_erp.lock430();
create trigger journal430 before update or delete on gewerkora_erp.log430 for each row execute function gewerkora_erp.lock430();

-- The ledger entry reserves a permanent document ID in the same transaction, including peer approvals.
create function gewerkora_erp.capture430() returns trigger language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare q bills100%rowtype;
begin
 if new.op in ('approve','credit','cancel') then
  select * into strict q from bills100 where id=new.bill;
  insert into vault430(actor,job,bill,evt,kind,title,mime,source,created)
  values(q.actor,q.job,new.bill,new.id,case when new.op='approve' then 'invoice' else new.op end,
    case when new.op='approve' then q.num else new.payload->>'number' end,'application/pdf','bucket',new.at);
 end if;
 return new;
end $$;
create trigger capture430 after insert on gewerkora_erp.events100 for each row execute function gewerkora_erp.capture430();
insert into gewerkora_erp.vault430(actor,job,bill,kind,title,mime,source,digest,size_bytes,sealed,created)
select q.actor,q.job,q.id,'invoice',q.num,'application/pdf',case when q.legacy is null then 'bucket' else 'legacy' end,
 encode(sha256(l.pdf),'hex'),octet_length(l.pdf),case when l.pdf is not null then now() end,
 coalesce((select min(at) from gewerkora_erp.events100 e where e.bill=q.id and e.op in ('approve','import')),q.updated)
 from gewerkora_erp.bills100 q left join gewerkora_erp.invoice_trials83 l on l.id=q.legacy and l.actor=q.actor
 where q.state in ('approved','sent','cancelled');
insert into gewerkora_erp.vault430(actor,job,bill,evt,kind,title,mime,source,created)
 select q.actor,q.job,q.id,e.id,e.op,e.payload->>'number','application/pdf','bucket',e.at
 from gewerkora_erp.events100 e join gewerkora_erp.bills100 q on q.id=e.bill where e.op in ('cancel','credit');

-- Resolve imported originals where they already live. No copy to object storage.
create function gewerkora_erp.index430() returns trigger language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare bin bytea;
begin
 if tg_table_name='audit220' then
  bin:=convert_to(new.payload->>'xml','UTF8');
  insert into vault430(actor,kind,title,receipt,mime,source,created,digest,size_bytes,sealed)
   values(new.actor,'xml',new.payload->>'number',new.id,'application/xml','xml',new.created,encode(sha256(bin),'hex'),octet_length(bin),now());
 else
  insert into vault430(actor,job,kind,title,attachment,mime,source,created,digest,size_bytes,sealed)
   values(new.actor_id,new.job_id,'file',new.filename,new.id,new.mime,'attachment',new.created_at,encode(sha256(new.bytes),'hex'),octet_length(new.bytes),now());
 end if;
 return new;
end $$;
insert into gewerkora_erp.vault430(actor,kind,title,receipt,mime,source,created,digest,size_bytes,sealed)
 select actor,'xml',payload->>'number',id,'application/xml','xml',created,
 encode(sha256(convert_to(payload->>'xml','UTF8')),'hex'),octet_length(payload->>'xml'),now()
 from gewerkora_erp.audit220 where section='finance' and action='receive';
insert into gewerkora_erp.vault430(actor,job,kind,title,attachment,mime,source,created,digest,size_bytes,sealed)
 select actor_id,job_id,'file',filename,id,mime,'attachment',created_at,encode(sha256(bytes),'hex'),octet_length(bytes),now() from gewerkora_erp.case_file_archive;
create trigger protect_xml430 before update or delete on gewerkora_erp.audit220 for each row when(old.action='receive' and old.section='finance') execute function gewerkora_erp.lock430();
create trigger protect_file430 before update or delete on gewerkora_erp.case_file_archive for each row execute function gewerkora_erp.lock430();
create trigger incoming430 after insert on gewerkora_erp.audit220 for each row when(new.action='receive' and new.section='finance') execute function gewerkora_erp.index430();
create trigger attachment430 after insert on gewerkora_erp.case_file_archive for each row execute function gewerkora_erp.index430();

create function gewerkora_erp.guard430() returns trigger language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
begin
 if tg_table_name='bills100' then
  if (new.delivery280='queued' and old.delivery280 is distinct from 'queued' or new.state='sent' and old.state<>'sent')
    and not exists(select from vault430 where bill=new.id and kind='invoice' and sealed is not null)
    then raise exception 'R430 pending';end if;
  if new.replaces is not null and tg_op='INSERT' and exists(select from bills100
    where actor=new.actor and replaces=new.replaces and state<>'discarded') then raise exception 'Version changed';end if;
 else
  if exists(select from vault430 where actor=new.actor_id and digest=encode(sha256(new.bytes),'hex') and source='bucket')
   then raise exception 'File already archived';end if;
 end if;
 return new;
end $$;
create trigger guard430 before insert or update on gewerkora_erp.bills100 for each row execute function gewerkora_erp.guard430();
create trigger duplicate430 before insert on gewerkora_erp.case_file_archive for each row execute function gewerkora_erp.guard430();

create function gewerkora_erp.allowed430(a uuid,j uuid) returns boolean language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select a is not null and a=owner350() and exists(select from gewerkora_v2.jobs where id=j and kind in ('request','direct','sos'))
 and not is_pilot_case(j) and not exists(select from case_list_disposition where job_id=j and state<>'active')
$$;
-- Only the server-side storage worker can commit a checked, private object.
create function public.gw_store430(a uuid,f uuid,j uuid,k text,label text,m text,h text,n integer)
 returns jsonb language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare u vault430%rowtype; dup boolean;
begin
 if a is null or a is distinct from owner350() or h is null or h !~ '^[0-9a-f]{64}$' or n not between 1 and 12582912
  or not exists(select from storage.objects o join storage.buckets b on b.id=o.bucket_id where not b.public and b.id='gw-vault430'
   and o.name=a::text||'/'||h and (o.metadata->>'size')::bigint=n)
  then raise exception 'R430 storage';end if;
 perform pg_advisory_xact_lock(hashtextextended(a::text||h,0));
 select exists(select from vault430 where actor=a and digest=h) into dup;
 if f is not null then
  select * into strict u from vault430 where id=f and actor=a and bill is not null and source='bucket' for update;
  if u.digest is not null and u.digest<>h then raise exception 'R430 immutable';end if;
  if u.digest is null then update vault430 set sealed=now(),size_bytes=n,digest=h where id=f;end if;
 else
  if allowed430(a,j) is not true or k not in ('incoming','contract','offer','proof','photo','file')
   or m not in ('image/jpeg','image/png','application/pdf') or length(trim(label)) not between 1 and 160 then raise exception 'R430 input';end if;
  select * into u from vault430 where actor=a and job=j and digest=h order by created limit 1;
  if u.id is null then
   insert into vault430(actor,job,kind,title,mime,source,digest,size_bytes,sealed)
   values(a,j,k,trim(label),m,'bucket',h,n,now()) returning * into u;
  end if;
 end if;
 insert into log430(actor,file_id,action) values(a,u.id,case when dup then 'reused' else 'sealed' end);
 return jsonb_build_object('id',u.id,'duplicate',dup,'digest',h,'size',n,'test_only',true);
end $$;
revoke all on function public.gw_store430(uuid,uuid,uuid,text,text,text,text,integer) from public,anon,authenticated;
grant execute on function public.gw_store430(uuid,uuid,uuid,text,text,text,text,integer) to service_role;


create function public.gw_vault430(op text,p jsonb default '{}') returns jsonb
 language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=auth.uid(); f uuid:=(p->>'id')::uuid; j uuid:=(p->>'job')::uuid;
 u vault430%rowtype; q bills100%rowtype; bin bytea; r jsonb; z jsonb; d date; h text:=p->>'digest';
begin
 if a is null or a is distinct from owner350() then raise exception 'R430 access' using errcode='42501';end if;
 perform gewerkora_admin_security.require_lease();
 if p is null or length(p::text)>3000 then raise exception 'R430 input';end if;
 if op='pending' then
  return jsonb_build_object('test_only',true,'ids',coalesce((select jsonb_agg(x.id) from
    (select id from vault430 where actor=a and sealed is null and bill is not null order by created limit 12)x),'[]'));
 elsif op='correct' then
  if p->>'confirm' is distinct from 'yes' or length(trim(coalesce(p->>'reason',''))) not between 3 and 500 then raise exception 'R100 reason';end if;
  select * into strict q from bills100 where id=(p->>'bill')::bigint and job=j and actor=a;
  if q.paid<>0 then raise exception 'R280 refund';end if;
  perform finance100(j,'cancel',q.id,(p->>'rev')::int,jsonb_build_object('confirm','yes','reason',p->>'reason'));
  r:=finance100(j,'replace',q.id,q.rev+1,'{"confirm":"yes"}');
  return r||jsonb_build_object('saved','correct','previous',q.id);
 elsif op='list' then
  select coalesce(jsonb_agg(x order by x.created desc,x.title),'[]') into r from (
   select v.id,v.job,v.kind,v.title,v.bill,v.evt,v.mime,v.digest,v.size_bytes,v.source,v.created,v.sealed,
    b.num,b.replaces,b.state,b.doc->>'customer' customer,
    case when v.kind='invoice' then b.gross when v.evt is not null then -(e.payload->>'amount')::bigint end cents,
    case when v.kind='invoice' then b.gross-b.credit-b.paid end balance,
    m.review_on,coalesce(m.hold,false) hold
   from vault430 v left join bills100 b on b.id=v.bill and b.actor=a left join events100 e on e.id=v.evt
    left join lateral (select * from log430 l where l.file_id=v.id and l.action='policy' order by l.id desc limit 1) m on true
   where v.actor=a and (j is null or v.job=j)
  )x;
  return jsonb_build_object('test_only',true,'rows',r,'jobs',coalesce((select jsonb_agg(jsonb_build_object('id',t.id,'title',t.title) order by t.title)
   from gewerkora_v2.jobs t where allowed430(a,t.id)),'[]'),
   'stats',(select jsonb_build_object('used',coalesce(sum(bytes),0),'count',count(*),
     'recent',coalesce(sum(bytes) filter(where first_at>=now()-interval '30 days'),0),
     'avoided',coalesce(sum(bytes*(refs-1)),0)) from
    (select digest,max(size_bytes) bytes,min(sealed) first_at,count(*) refs from vault430 where actor=a and digest is not null group by digest) x),
   'log',coalesce((select jsonb_agg(t) from (select file_id,action,at_time,note from log430 where actor=a order by id desc limit 80)t),'[]'),
   'links',coalesce((select jsonb_agg(jsonb_build_object('id',b.id,'job',b.job,'state',b.state,'num',b.num,'replaces',b.replaces))
    from bills100 b where b.actor=a and b.state<>'discarded' and b.replaces is not null and (j is null or b.job=j)),'[]'));
 elsif op='check' then
  if allowed430(a,j) is not true or h is null or h !~ '^[0-9a-f]{64}$' then raise exception 'R430 input';end if;
  select * into u from vault430 where actor=a and digest=h order by (job=j) desc nulls last limit 1;
  return jsonb_build_object('test_only',true,'actor',a,'same',case when u.job=j then u.id end,'exists',u.id is not null,
   'external',coalesce(u.source<>'bucket',false));
 end if;
 select * into u from vault430 where id=f and actor=a;
 if not found then raise exception 'R430 access' using errcode='42501';end if;
 if op='policy' then
  d:=(p->>'review')::date;
  if d is null or d<current_date or length(trim(coalesce(p->>'note',''))) not between 3 and 300 or jsonb_typeof(p->'hold') is distinct from 'boolean'
   then raise exception 'R430 input';end if;
  insert into log430(actor,file_id,action,review_on,hold,note) values(a,f,op,d,(p->>'hold')::boolean,trim(p->>'note'));
 elsif op in ('qr','resend') then
  if op='resend' and (u.kind<>'invoice' or u.sealed is null or p->>'confirm' is distinct from 'yes' or
   not exists(select from bills100 where id=u.bill and state='sent' and delivery280='delivered' and actor=a for update))
   then raise exception 'R430 resend';end if;
  insert into log430(actor,file_id,action) values(a,f,op);
 elsif op in ('fetch','seal','backup') then
  if u.bill is not null then select * into strict q from bills100 where id=u.bill and actor=a;end if;
  if u.source='xml' then select convert_to(payload->>'xml','UTF8') into strict bin from audit220 where id=u.receipt and actor=a;
  elsif u.source='legacy' then select pdf into strict bin from invoice_trials83 where id=q.legacy and actor=a;
  elsif u.source='attachment' then select bytes into strict bin from case_file_archive where id=u.attachment and actor_id=a;
  end if;
  if u.source<>'bucket' and encode(sha256(bin),'hex') is distinct from u.digest then raise exception 'R430 integrity';end if;
  if u.sealed is null then
   if u.bill is null or u.source<>'bucket' or q.state not in ('approved','sent','cancelled') then raise exception 'R430 pending';end if;
   -- Supply only frozen fields. No live customer, account or payment data.
   z:=jsonb_build_object('doc',q.doc,'num',q.num,'gross',q.gross,'replaces',q.replaces,'created',u.created,'id',u.id,
     'event',(select jsonb_build_object('op',e.op,'payload',e.payload-'doc') from events100 e where e.bill=q.id and e.id=u.evt and e.op in ('cancel','credit')));
  end if;
  if op<>'seal' then insert into log430(actor,file_id,action) values(a,f,op);end if;
  return jsonb_build_object('test_only',true,'actor',a,'id',f,'digest',u.digest,'mime',u.mime,'seed',z,'data',encode(bin,'base64'));
 else raise exception 'R430 input';end if;
 return jsonb_build_object('test_only',true,'saved',op);
end $$;
revoke all on function public.gw_vault430(text,jsonb) from public,anon,service_role;
grant execute on function public.gw_vault430(text,jsonb) to authenticated;
revoke all on function gewerkora_erp.capture430(),gewerkora_erp.index430(),gewerkora_erp.guard430(),gewerkora_erp.lock430(),
 gewerkora_erp.allowed430(uuid,uuid) from public,anon,authenticated,service_role;
notify pgrst,'reload schema';
