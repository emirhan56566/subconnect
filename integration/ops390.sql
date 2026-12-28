-- R351–390. Internal testing only. No outbound provider, new schedules or automatic permission grants.
create table gewerkora_erp.ops390(
 id bigint generated always as identity primary key,
 kind text not null check(kind in ('permit','handover','route','done','alias','capacity','score','check','archive')),
 ref text not null, rev int not null, actor uuid not null, at_time timestamptz not null default now(),
 data jsonb not null, unique(kind,ref,rev));
create view gewerkora_erp.current390 with (security_invoker=true) as
 select distinct on(kind,ref) * from gewerkora_erp.ops390 order by kind,ref,rev desc;
create table gewerkora_erp.scans390(
 id bigint generated always as identity primary key, file_id uuid not null, rev int not null,
 job uuid not null references gewerkora_v2.jobs(id), title text not null, category text not null, body text not null,
 image bytea, source_size int not null, actor uuid not null, at_time timestamptz not null default now(),
 unique(file_id,rev));
create index scans390_job on gewerkora_erp.scans390(job);
alter table gewerkora_erp.ops390 enable row level security;
alter table gewerkora_erp.scans390 enable row level security;
revoke all on gewerkora_erp.ops390,gewerkora_erp.current390,gewerkora_erp.scans390 from public,anon,authenticated,service_role;

create function gewerkora_erp.phase390(n int) returns int language sql immutable set search_path=pg_catalog as $$
 select case when n between 1 and 35 then width_bucket(n,array[1,4,11,14,17,19,22,25,27,32]) end
$$;
create function gewerkora_erp.ready390(person_id uuid) returns boolean language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select exists(select from team26 t join gewerkora_v2.staff_members m on m.user_id=t.uid
 where m.active and t.uid=person_id and t.passed and t.released and t.cfg->>'enabled'='true'
 and (coalesce(t.cfg->>'required','')='' or exists(select from files26 f where f.person=t.uid and f.kind=t.cfg->>'required'
 and f.state='geprüft' and (f.expires is null or f.expires>=(now() at time zone 'Europe/Berlin')::date))))
$$;
create function gewerkora_erp.valid390(person_id uuid,j uuid,n int) returns boolean language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select coalesce(ready390(person_id) and not is_pilot_case(j)
 and not exists(select from case_list_disposition where job_id=j and state<>'active')
 and exists(select from team26 t join current390 x on x.kind='permit' and x.ref=t.uid::text
 where t.uid=person_id and x.data->>'active'='yes' and x.data->>'version'=t.version::text
 and (now() at time zone 'Europe/Berlin')::date between (x.data->>'start')::date and (x.data->>'until')::date
 and (n not between 27 and 31 or t.cfg->>'finance28'='true') and (n<>14 or t.cfg->>'mail29'='true'))
 and access26(person_id,j,n,phase390(n)) in ('direct','approve','submit'),false)
$$;

-- Evaluate both paths on the current rule result. Never materialize personal messages after rights are withdrawn.
create function gewerkora_erp.routes390(spec jsonb default null) returns table(
 item bigint,jobid uuid,ruleid bigint,revision int,person uuid,branch text,minutes int,done boolean,stepno int)
 language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 with routes as (
 select ref::bigint rid,data d from current390 where spec is null and kind='route' and data->>'active'='yes'
 union all select (spec->>'rule')::bigint,spec where spec is not null
 ), signals as (
 select i.*,r.d,case i.trigger_key when 'intake' then 1 when 'duplicate' then 3 when 'missing' then 3 when 'sos' then 1
 when 'waiting' then 32 when 'late' then 32 when 'reply' then 15 when 'offer' then 17 when 'evidence' then 26
 when 'document' then 26 when 'mail' then 14 when 'invoice' then 27 when 'approval' then 28 when 'failed' then 29
 when 'dunning' then 30 when 'refund' then 30 when 'settled' then 31 else 32 end n
 from inbox350 i join routes r on r.rid=i.rule_id join rules350 k on k.id=r.rid
 where i.state='open' and i.job is not null and k.enabled and not (select stopped from switch350)
 ), matched as (
 select s.*,case when s.escalated is not null then 'escalation'
 when ((s.d->>'priority'='all' or s.d->>'priority'=s.priority)
 and (s.d->>'timing'='all' or s.due_on<=(now() at time zone 'Europe/Berlin')::date)) then 'yes' else 'no' end path
 from signals s
 ), target as (
 select m.*,case when path='yes' then coalesce(nullif(d->>'target','')::uuid,
 (select g.person from assign26 g where g.job=m.job and g.phase in(0,phase390(n)) order by g.phase desc limit 1))
 else nullif(d->>'fallback','')::uuid end dest from matched m
 ), coverage as (
 select t.*,case when ready390(t.dest) and (now() at time zone 'Europe/Berlin')::date::text between
 m.cfg->>'start' and m.cfg->>'end' and (m.cfg->>'deputy') ~* '^[a-f0-9]{8}(-[a-f0-9]{4}){3}-[a-f0-9]{12}$'
 then (m.cfg->>'deputy')::uuid end deputy from target t left join team26 m on m.uid=t.dest
 ), eligible as (
 select t.*,case when deputy is not null and valid390(deputy,job,n) then deputy
 when deputy is null and valid390(dest,job,n) then dest
 when path='yes' and valid390(nullif(d->>'fallback','')::uuid,job,n) then nullif(d->>'fallback','')::uuid end recipient from coverage t
 )
 select e.id,e.job,e.rule_id,e.rev,e.recipient,case when e.recipient is null then 'owner'
 when e.deputy=e.recipient then 'deputy' when e.recipient<>e.dest or e.dest is null then 'fallback' else e.path end,(e.d->>'minutes')::int,
 exists(select from current390 c where c.kind='done' and c.ref=e.id::text and c.data->>'version'=e.rev::text),e.n from eligible e
$$;

-- Duplicates are consolidated at read time. Both company histories stay intact.
create or replace function gewerkora_erp.hold55(pid uuid) returns boolean language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select exists(select from cockpit_latest where data->>'partner'=pid::text and
 ((kind='branch40' and data->>'state'='Offen' and (data->>'topic'='Reklamation' or (data->>'topic' in ('Versicherung','Zertifikat') and data->>'due'<to_char(now() at time zone 'Europe/Berlin','YYYY-MM-DD'))))
 or (kind='partner' and data->>'state'<>'Verworfen' and data->>'blocked'='Ja')))
 or exists(select from (select distinct on(entry_id) payload from partner_master_entries where master_id=pid and kind='certificate' order by entry_id,id desc)x where x.payload->>'active'<>'false' and nullif(x.payload->>'expires_on','')::date<current_date)
 or exists(select from current390 c where c.ref=pid::text and ((c.kind='alias' and c.data->>'canonical'<>'')
 or (c.kind='check' and c.data->>'state'='blocked')))
$$;
create function gewerkora_erp.files390() returns table(
 ref text,job uuid,stamp bigint,changed timestamptz,title text,category text,body text,state text,bytes int,source_size int)
 language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select 's:'||file_id,job,id,at_time,title,category,body,'scan',coalesce(octet_length(image),0)+octet_length(body),source_size from scans390
 union all select 'd:'||document_id,job_id,id,created_at,title,kind,body,state,octet_length(body),null from order_doc_versions
 union all select 'b:'||id,job,rev::bigint,updated,coalesce(num,'Testentwurf '||id),'Testrechnung',
 concat_ws(E'\n',doc->>'customer',doc->>'destination',doc->>'project',doc->>'reference',doc->>'order',num),state,octet_length((doc-'logo')::text),null
 from bills100 where actor=auth.uid() and state<>'discarded'
$$;

-- Recheck linked number and application-calculated totals at the transition, including peer approval.
create function gewerkora_erp.bill390() returns trigger language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare line jsonb; net bigint; amount bigint:=0; side text; linked text;
begin
 if old.num is not null and old.num is distinct from new.num then raise exception 'R390 number';end if;
 if new.state is not distinct from old.state or new.state not in ('review','approved') then return new;end if;
 if new.actor is distinct from owner350() or owner350() is null then raise exception 'R390 test';end if;
 side:=new.doc->>'recipient190';
 if side in ('buyer','supplier') then
 select code into linked from links190 where owner_id=new.actor and job=new.job and kind=side;
 if nullif(new.doc->>'number190','') is distinct from linked then raise exception 'R390 link';end if;
 end if;
 if new.state='approved' and (old.state<>'review' or new.doc is distinct from old.doc or new.num is null) then raise exception 'R390 review';end if;
 if coalesce(jsonb_array_length(new.doc->'lines'),0) not between 1 and 60 or
 nullif(trim(new.doc->>'destination'),'') is null or nullif(trim(new.doc->>'customer'),'') is null
 or (new.doc->>'due')::date<(new.doc->>'date')::date then raise exception 'R390 bill';end if;
 for line in select * from jsonb_array_elements(new.doc->'lines') loop
 if coalesce(line->>'tax','') not in ('0','7','19') or coalesce((line->>'qty')::numeric,0)<=0 or
 coalesce((line->>'price')::numeric,-1)<0 then raise exception 'R390 bill';end if;
 net:=round((line->>'qty')::numeric*(line->>'price')::numeric*100);
 amount:=amount+net+round(net*(line->>'tax')::numeric/100);
 end loop;
 if amount is distinct from new.gross or amount<1 then raise exception 'R390 amount';end if;
 return new;
end $$;
create trigger verify390 before update of num,doc,state on gewerkora_erp.bills100 for each row execute function gewerkora_erp.bill390();


create function public.gw_ops390(op text,p jsonb) returns jsonb language plpgsql security definer
 set search_path=pg_catalog,gewerkora_erp as $$
declare
 a uuid:=auth.uid(); boss uuid:=owner350(); own boolean:=coalesce(a=boss,false);
 dt date:=(now() at time zone 'Europe/Berlin')::date;
 k text; refkey text; j uuid; u uuid; dst uuid; src uuid; alt uuid; f uuid; x jsonb; y jsonb;
 ver int; v int; note text; img bytea; filebody text; item_id bigint; teamv bigint;
begin
 if a is null or boss is null or op is null or jsonb_typeof(p) is distinct from 'object' or length(p::text)>(case when op='scan' then 1100000 else 54000 end)
 then raise exception 'R390 session' using errcode='42501';end if;
 if own then perform gewerkora_admin_security.require_lease();
 elsif op not in ('inbox','done') or staff_actor() is distinct from a or not ready390(a) then raise exception 'R390 role' using errcode='42501';end if;
 if op not in ('home','rights','inbox','preview','partners','files','file','changes','finance') then
  if p->>'confirm' is distinct from 'yes' then raise exception 'R390 confirm';end if;
  perform pg_advisory_xact_lock(hashtextextended('gewerkora:workflow350',0));
  perform pg_advisory_xact_lock(hashtextextended('gw:ops390',0));
 end if;
 if op='home' then
 return jsonb_build_object('today',dt,'people',coalesce((select jsonb_agg(jsonb_build_object(
 'uid',t.uid,'name',m.display_name,'role',t.cfg->>'role','active',m.active,'ready',ready390(t.uid),'version',t.version,
 'deputy',t.cfg->>'deputy','start',t.cfg->>'start','end',t.cfg->>'end','permit',e.data,'rev',coalesce(e.rev,0),
 'assigned',coalesce((select jsonb_agg(jsonb_build_object('job',g.job,'phase',g.phase,'due',g.due) order by g.job,g.phase) from assign26 g where g.person=t.uid),'[]')) order by m.display_name)
 from team26 t join gewerkora_v2.staff_members m on m.user_id=t.uid left join current390 e on e.kind='permit' and e.ref=t.uid::text),'[]'),
 'jobs',coalesce((select jsonb_agg(jsonb_build_object('id',q.id,'label',concat_ws(' · ',q.code,q.title),'region',q.region,'lat',q.lat,'lon',q.lon,'code',q.code) order by q.created_at desc)
 from (select b.id,b.title,b.region,b.lat,b.lon,b.created_at,(select n.code from case_numbers n where n.job_id=b.id order by n.kind='order' desc limit 1) code
 from gewerkora_v2.jobs b where b.kind in ('request','direct','sos') and not is_pilot_case(b.id)
 and not exists(select from case_list_disposition c where c.job_id=b.id and c.state<>'active') order by b.created_at desc limit 1500) q),'[]'),
 'rules',(select jsonb_agg(jsonb_build_object('id',r.id,'title',r.title,'trigger',r.trigger_key,'enabled',r.enabled,'route',c.data,'rev',coalesce(c.rev,0)) order by r.id)
 from rules350 r left join current390 c on c.kind='route' and c.ref=r.id::text),
 'minutes',(select coalesce(sum((data->>'minutes')::int),0) from ops390 where kind='done'),
 'stopped',(select stopped from switch350));
 elsif op='inbox' then
 return jsonb_build_object('rows',coalesce((select jsonb_agg(jsonb_build_object('id',q.item,'version',q.revision,'job',q.jobid,
 'code',(select n.code from case_numbers n where n.job_id=q.jobid order by n.kind='order' desc limit 1),
 'label',q.title,'due',q.due_on,'step',q.stepno,'path',q.branch,'name',q.display_name,'done',q.done,'rev',coalesce(q.ack,0)) order by q.due_on,q.item)
 from (select r.*,i.title,i.due_on,m.display_name,o.rev ack from routes390() r join inbox350 i on i.id=r.item
 left join gewerkora_v2.staff_members m on m.user_id=r.person left join current390 o on o.kind='done' and o.ref=r.item::text
 where own or (r.person=a and not r.done) order by i.due_on limit 500)q),'[]'));
 elsif op='changes' then
 return jsonb_build_object('rows',coalesce((select jsonb_agg(to_jsonb(q)) from
 (select e.kind,e.ref,e.rev,e.at_time,e.data from ops390 e where e.kind=p->>'kind' and e.ref=p->>'ref' order by e.id desc limit 50)q),'[]'));
 elsif op='partners' then
 return jsonb_build_object('rows',coalesce((select jsonb_agg(to_jsonb(q) order by q.name) from (
 select m.id,m.name,m.website,m.name_key,m.web_key,d.trade,d.region,d.slots,d.valid,d.verified,d.blocked,hold55(m.id) as held,
 (select count(*) from invites55 i where i.partner=m.id) invites,
 (select count(*) from invites55 i where i.partner=m.id and i.answered is not null) answered,
 (select count(*) from invites55 i where i.partner=m.id and i.state='Angebot') bids,
 (select round(avg(extract(epoch from i.answered-l.created)/3600)::numeric,1) from invites55 i join lots55 l on l.id=i.lot where i.partner=m.id and i.answered>=l.created) hours,
 (select jsonb_agg(to_jsonb(z)) from
 (select l.trade,l.title,i.total,i.answered from invites55 i join lots55 l on l.id=i.lot where i.partner=m.id and i.state='Angebot' order by i.answered desc limit 24)z) prices,
 (select jsonb_agg(jsonb_build_object('name',z.payload->>'name','expires',z.payload->>'expires_on')) from
 (select distinct on(t.entry_id) t.payload from partner_master_entries t where t.master_id=m.id and t.kind='certificate' order by t.entry_id,t.id desc)z
 where z.payload->>'active' is distinct from 'false') certs,
 (select jsonb_agg(jsonb_build_object('kind',e.kind,'rev',e.rev,'ref',e.ref,'data',e.data)) from current390 e where e.ref=m.id::text or e.ref like m.id::text||'/%') entries
 from partner_master m left join directory55 d on d.partner=m.id order by m.name,m.id limit 1500)q),'[]'));
 elsif op='files' then
 return jsonb_build_object('rows',coalesce((select jsonb_agg(to_jsonb(q)) from (
 with heads as (select distinct on (h.ref) h.* from files390() h order by h.ref,h.stamp desc)
 select h.ref,h.stamp,h.title,h.state,h.category,h.changed,h.job,h.bytes,h.source_size,(select max(vf.rev) from scans390 vf where h.ref='s:'||vf.file_id) as "fileRev",e.data as archive,coalesce(e.rev,0) rev,
 count(*) over() as total from heads h left join current390 e on e.kind='archive' and e.ref=h.ref
 where h.state<>'deleted' and (nullif(p->>'job','') is null or h.job=(p->>'job')::uuid)
 and (coalesce(p->>'archived','no')='all' or coalesce(e.data->>'state','active')=coalesce(p->>'archived','active'))
 and (coalesce(p->>'q','')='' or position(lower(p->>'q') in lower(concat_ws(' ',h.title,h.category,h.body)))>0)
 order by h.changed desc,h.ref limit 60 offset greatest(0,coalesce((p->>'offset')::int,0)))q),'[]'));
 elsif op='file' then
 refkey:=p->>'ref';
 if (select h.state from files390() h where h.ref=refkey order by h.stamp desc limit 1)='deleted' then raise exception 'R390 deleted';end if;
 return jsonb_build_object('versions',coalesce((select jsonb_agg(to_jsonb(q)) from
 (select * from files390() h where h.ref=refkey and h.state<>'deleted' order by h.stamp desc limit 12)q),'[]'),
 'image',(select replace(encode(image,'base64'),E'\n','') from scans390 where 's:'||file_id=refkey order by rev desc limit 1));
 elsif op='finance' then
 return jsonb_build_object('company',exists(select from master190 m where owner_id=a and m.kind='company' and
 m.data->>'regime' in ('small','regular','other') and nullif(m.data->>'valid','')::date<=dt and coalesce(nullif(m.data->>'taxNumber',''),nullif(m.data->>'vat','')) is not null),
 'rows',coalesce((select jsonb_agg(to_jsonb(q)) from (select b.id,b.job,b.num,b.state,b.updated,b.gross,b.paid,b.credit,b.due,b.dispute,b.delivery280,b.finished is not null finished,
 b.doc->>'customer' customer,coalesce(nullif(trim(b.doc->>'destination'),''),'')<>'' address_ok,
 b.doc->>'number190' cno, b.replaces,exists(select from events100 e where e.bill=b.id and e.op='cancel') cancel_record
 from bills100 b where b.actor=a and b.state<>'discarded' order by b.updated desc limit 500)q),'[]'));
 end if;

 j:=nullif(p->>'job','')::uuid;u:=nullif(p->>'person','')::uuid;
 if j is not null and (not exists(select from gewerkora_v2.jobs where id=j and kind in ('request','direct','sos'))
 or is_pilot_case(j) or exists(select from case_list_disposition where job_id=j and state<>'active')) then raise exception 'R390 job';end if;
 if op='rights' then
 if j is null or not exists(select from team26 where uid=u) then raise exception 'R390 job';end if;
 return jsonb_build_object('rights',(select jsonb_agg(jsonb_build_object('n',n,'phase',phase390(n),'right',coalesce(access26(u,j,n,phase390(n)),'none'),
 'route',valid390(u,j,n)) order by n) from generate_series(1,35) n));
 elsif op='done' then
 item_id:=(p->>'item')::bigint;
 select jsonb_build_object('version',r.revision,'minutes',r.minutes,'rule',r.ruleid) into x from routes390() r where r.item=item_id and r.person=a and not r.done and r.revision=(p->>'version')::int;
 if x is null then raise exception 'R390 changed';end if;
 k:='done';refkey:=item_id::text;
 elsif op='permit' then
 if p->>'active' not in ('yes','no') or p->>'active' is null or u is null then raise exception 'R390 field';end if;
 select t.version into teamv from team26 t where t.uid=u for update;
 if teamv is null or teamv is distinct from (p->>'version')::bigint then raise exception 'R390 changed';end if;
 if p->>'active'='yes' and (not ready390(u) or (p->>'start')::date is null or (p->>'until')::date is null
 or (p->>'until')::date not between greatest(dt,(p->>'start')::date) and dt+366) then raise exception 'R390 period';end if;
 k:='permit';refkey:=u::text;x:=jsonb_build_object('active',p->>'active','version',teamv,'start',p->>'start','until',p->>'until');
 elsif op='handover' then
 dst:=nullif(p->>'target','')::uuid;
 if u is null or dst is null or u=dst or u=boss or dst=boss or not ready390(dst) or coalesce(length(trim(p->>'reason')),0) not between 4 and 250
 then raise exception 'R390 target';end if;
 perform 1 from gewerkora_v2.staff_members where user_id in (u,dst) order by user_id for update;
 perform 1 from team26 where uid in (u,dst) order by uid for update;
 if not ready390(dst) or not exists(select from team26 where uid=u and version=(p->>'version')::bigint) then raise exception 'R390 changed';end if;
 perform 1 from assign26 g where g.person=u for update;
 select coalesce(jsonb_agg(jsonb_build_object('job',g.job,'phase',g.phase,'due',g.due) order by g.job,g.phase),'[]') into y from assign26 g where g.person=u;
 if y is distinct from p->'assigned' or y='[]' or exists(select from assign26 g where g.person=u and (is_pilot_case(g.job) or exists(select from case_list_disposition c where c.job_id=g.job and c.state<>'active')))
 then raise exception 'R390 changed';end if;
 if exists(select from bills100 b where b.state='review' and b.doc->>'reviewer'=u::text) then raise exception 'R390 pending';end if;
 update assign26 g set person=dst where g.person=u;
 if exists(select from jsonb_array_elements(y) s where not exists(select from generate_series(1,35) n where ((s->>'phase')::int in(0,phase390(n)))
 and access26(dst,(s->>'job')::uuid,n,phase390(n)) in ('direct','approve','submit'))) then raise exception 'R390 target';end if;
 if p->>'leave'='yes' then update gewerkora_v2.staff_members set active=false where user_id=u and active;end if;
 k:='handover';refkey:=u::text;
 x:=jsonb_build_object('target',dst,'reason',p->>'reason','leave',coalesce(p->>'leave','no'),'assignments',y);
 elsif op in ('route','preview') then
 item_id:=(p->>'rule')::bigint;dst:=nullif(p->>'target','')::uuid;alt:=nullif(p->>'fallback','')::uuid;
 if not exists(select from rules350 where id=item_id and trigger_key not in ('certificate','daily','weekly','budget','marketing'))
 or coalesce(p->>'active','') not in ('yes','no') or coalesce(p->>'priority','') not in ('normal','high','urgent','all')
 or coalesce(p->>'timing','') not in ('all','due') or coalesce((p->>'minutes')::int,-1) not between 0 and 180
 or (dst is not null and not exists(select from team26 where uid=dst)) or (alt is not null and not exists(select from team26 where uid=alt)) then raise exception 'R390 field';end if;
 k:='route';refkey:=item_id::text;
 x:=jsonb_build_object('rule',item_id,'active',p->>'active','priority',p->>'priority','timing',p->>'timing','target',dst,'fallback',alt,'minutes',(p->>'minutes')::int);
 if op='preview' then return jsonb_build_object('preview',x,'rows',coalesce((select jsonb_agg(to_jsonb(r)) from routes390(x) r),'[]'));end if;
 if p->>'active'='yes' and ((select stopped from switch350) or not exists(select from rules350 where id=item_id and enabled)) then raise exception 'R390 paused';end if;


 elsif op in ('alias','capacity','score','check') then
 src:=(p->>'partner')::uuid;note:=trim(p->>'note');
 if not exists(select from partner_master where id=src) or coalesce(length(note),0) not between 3 and 350 then raise exception 'R390 field';end if;
 k:=op;refkey:=src::text;
 if op='alias' then
 dst:=nullif(p->>'canonical','')::uuid;
 if dst is not null then
  perform 1 from directory55 where partner in (src,dst) order by partner for update;
  if src=dst or not exists(select from partner_master b join partner_master c on c.id=dst where b.id=src and
    (lower(trim(b.name))=lower(trim(c.name)) or nullif(b.name_key,'')=c.name_key or nullif(b.web_key,'')=c.web_key))
  or exists(select from directory55 where partner=src and account is not null)
  or exists(select from current390 where kind='alias' and ((ref=dst::text and data->>'canonical'<>'') or data->>'canonical'=src::text))
  or exists(select from invites55 i join lots55 l on l.id=i.lot where i.partner=src and i.state='Offen' and l.cancelled is null)
  then raise exception 'R390 duplicate';end if;
 end if;
 x:=jsonb_build_object('canonical',coalesce(dst::text,''),'note',note);
 elsif op='check' then
 if coalesce(p->>'state','') not in ('blocked','reviewed','pending') then raise exception 'R390 field';end if;
 x:=jsonb_build_object('state',p->>'state','note',note);
 elsif op='capacity' then
 if (p->>'day')::date is null or (p->>'day')::date not between dt and dt+365 or coalesce((p->>'slots')::int,-1) not between 0 and 999
 or ((nullif(p->>'lat','') is null)<>(nullif(p->>'lon','') is null)) or abs(nullif(p->>'lat','')::numeric)>90 or abs(nullif(p->>'lon','')::numeric)>180
 or coalesce((p->>'km')::int,-1) not between 1 and 1500 then raise exception 'R390 period';end if;
 refkey:=refkey||'/'||(p->>'day')::date::text;
 x:=jsonb_build_object('day',(p->>'day')::date,'slots',(p->>'slots')::int,'note',note,'km',(p->>'km')::int,'lat',nullif(p->>'lat','')::numeric,'lon',nullif(p->>'lon','')::numeric);
 else
 if j is null or not exists(select from partner_master_links l where l.master_id=src and l.job_id=j union all
 select from invites55 i join lots55 b on b.id=i.lot where b.job=j and i.partner=src and i.state='Angebot')
 or not exists(select from bills100 b where b.job=j and b.actor=a and b.finished is not null and b.state='sent' and b.gross-b.credit=b.paid)
 or coalesce((p->>'score')::int,0) not between 1 and 5 then raise exception 'R390 score';end if;
 refkey:=refkey||'/'||j::text;
 x:=jsonb_build_object('job',j,'score',(p->>'score')::int,'complaint',coalesce(p->>'complaint','no')='yes','note',note);
 end if;
 elsif op='scan' then
 f:=coalesce(nullif(p->>'file','')::uuid,gen_random_uuid());filebody:=trim(p->>'body');
 if j is null or coalesce(length(filebody),0) not between 3 and 48000 or coalesce(length(trim(p->>'title')),0) not between 2 and 150
 or coalesce(p->>'category','') not in ('Angebot','Rechnung','Vertrag','Nachweis','Sonstiges')
 or coalesce((p->>'size')::int,-1) not between 0 and 12582912 then raise exception 'R390 input';end if;
 select coalesce(max(rev),0) into v from scans390 where file_id=f;
 if v is distinct from (p->>'rev')::int or exists(select from scans390 where file_id=f and job<>j)
 or exists(select from current390 where kind='archive' and ref='s:'||f and (data->>'state'='archived' or data->>'hold'='yes')) then raise exception 'R390 changed';end if;
 if nullif(p->>'image','') is not null then
  img:=decode(p->>'image','base64');
  if octet_length(img) not between 12 and 700000 or substring(img from 1 for 3)<>decode('ffd8ff','hex') or right(encode(substring(img from octet_length(img)-1),'hex'),4)<>'ffd9' then raise exception 'R390 image';end if;
 end if;
 if (select coalesce(sum(coalesce(octet_length(image),0)+octet_length(body)),0) from scans390 where job=j)+coalesce(octet_length(img),0)+octet_length(filebody)>8388608 then raise exception 'R390 space';end if;
 insert into scans390(file_id,rev,job,title,category,body,image,source_size,actor) values(f,v+1,j,trim(p->>'title'),p->>'category',filebody,img,(p->>'size')::int,a);
 return jsonb_build_object('saved',true,'file',f,'rev',v+1);
 elsif op='archive' then
 k:='archive';refkey:=p->>'ref';
 select stamp into item_id from files390() d where d.ref=refkey order by d.stamp desc limit 1;
 if item_id is null or item_id is distinct from (p->>'stamp')::bigint or coalesce(p->>'state','') not in ('active','archived')
 or coalesce(length(trim(p->>'note')),0) not between 3 and 350 or nullif(p->>'until','')::date is null or (p->>'until')::date<dt then raise exception 'R390 field';end if;
 x:=jsonb_build_object('stamp',item_id,'state',p->>'state','until',(p->>'until')::date,'hold',case when p->>'hold'='yes' then 'yes' else 'no' end,'note',p->>'note');
 else raise exception 'R390 action';end if;
 select coalesce(max(e.rev),0) into ver from ops390 e where e.kind=k and e.ref=refkey;
 if k<>'handover' and ver is distinct from (p->>'rev')::int then raise exception 'R390 changed';end if;
 insert into ops390(kind,ref,rev,actor,data) values(k,refkey,ver+1,a,x);
 return jsonb_build_object('saved',true,'rev',ver+1);
end $$;
revoke all on sequence gewerkora_erp.ops390_id_seq,gewerkora_erp.scans390_id_seq from public,anon,authenticated,service_role;
revoke all on function gewerkora_erp.phase390(int),gewerkora_erp.ready390(uuid),gewerkora_erp.valid390(uuid,uuid,int),gewerkora_erp.routes390(jsonb),gewerkora_erp.files390(),gewerkora_erp.bill390(),public.gw_ops390(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_ops390(text,jsonb) to authenticated;
