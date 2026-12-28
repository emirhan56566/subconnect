-- R431–480. Only internal staging. No outgoing provider, grant, payment or publication.
create table gewerkora_erp.intake480(
 id uuid primary key default gen_random_uuid(), actor uuid not null, ref text not null,
 address text not null, subject text not null, body text, files jsonb not null,
 created timestamptz not null default now(), msg uuid unique references gewerkora_erp.post29(id) on delete cascade,
 lot uuid, partner uuid, matched text, unique(actor,ref),
 foreign key(lot,partner) references gewerkora_erp.invites55(lot,partner));
create index intake480_pending on gewerkora_erp.intake480(actor,created) where msg is null;
create index intake480_lot on gewerkora_erp.intake480(lot,partner);
create table gewerkora_erp.notes480(
 id bigint generated always as identity primary key, actor uuid not null, kind text not null,
 ref text not null, data jsonb not null, created timestamptz not null default now());
create index notes480_ref on gewerkora_erp.notes480(actor,kind,ref,id desc);
create table gewerkora_erp.watch480(
 actor uuid not null, item text not null, label text not null, job uuid, lot uuid, partner uuid,
 since timestamptz default now(), primary key(actor,item));
do $$ declare t text;
begin
 foreach t in array array['intake480','notes480','watch480'] loop
  execute format('alter table gewerkora_erp.%I enable row level security',t);
  execute format('revoke all on gewerkora_erp.%I from public,anon,authenticated,service_role',t);
 end loop;
end $$;

create function gewerkora_erp.mail480(u uuid,j uuid) returns boolean language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select coalesce(valid390(u,j,14) and access26(u,j,1,1)='direct' and access26(u,j,3,1)='direct',false)
$$;

-- An email address can help route a message, never authenticate a sender.
create function gewerkora_erp.match480(a uuid,adr text,sub text) returns table(job uuid,lot uuid,partner uuid,exact boolean)
language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 with contacts as (
 select job_id j,null::uuid l,null::uuid b from gewerkora_v2.request_contacts where lower(trim(contact_email))=adr
 union select link.job,null,null from links190 link join lateral
 (select data from master190 m where m.owner_id=a and m.code=link.code order by rev desc limit 1) m on true
 where link.owner_id=a and lower(trim(m.data->>'email'))=adr
 union select t.job,t.id,i.partner from invites55 i join lots55 t on t.id=i.lot
 join auth.users u on u.id=i.recipient join directory55 d on d.partner=i.partner and d.account=i.recipient
 where lower(u.email)=adr and u.email_confirmed_at is not null and u.deleted_at is null
 and t.actor=a and t.cancelled is null and d.verified and not d.blocked
 ), codes as (
 select distinct job_id from case_numbers where upper(code)=any(regexp_split_to_array(upper(sub),'[^A-Z0-9-]+'))
 )
 select j,l,b,(select count(*)=1 from codes) and exists(select from codes where job_id=j)
 from contacts where allowed430(a,j) and (not exists(select from codes) or exists(select from codes where job_id=j))
$$;

-- The existing R350 timer supplies the clock. Only show current, actionable reminders.
create function gewerkora_erp.pending480(a uuid) returns table(item text,label text,job uuid,lot uuid,partner uuid)
language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 with clock as (select (now() at time zone 'Europe/Berlin')::date d),
 openlots as (
  select l.* from lots55 l,clock where l.actor=a and l.cancelled is null and l.deadline>=d and allowed430(a,l.job) and not coalesce((process_state(l.job)->>'closed')::boolean,false)
  and not exists(select from (select action from audit220 where actor=a and section='tender' and ref=l.id::text order by id desc limit 1) e where action='recommend')
 )
 select 'reply/'||t.id||'/'||i.partner,'Seit 48 Stunden ohne Antwort · '||t.title||' · '||m.name,t.job,t.id,i.partner
 from openlots t join invites55 i on i.lot=t.id join partner_master m on m.id=i.partner
 where i.state='Offen' and i.answered is null and t.created<=now()-interval '48 hours'
 and not exists(select from intake480 x join notes480 n on n.kind='response' and n.actor=a and n.ref=x.msg::text
  where x.actor=a and x.lot=t.id and x.partner=i.partner)
 union all select 'deadline/'||t.id,'Frist bis morgen · '||t.title,t.job,t.id,null from openlots t,clock where t.deadline<=d+1
 union all select 'new/'||j.id,'Anfrage seit 24 Stunden offen · '||coalesce(j.title,'Ohne Titel'),j.id,null,null
 from gewerkora_v2.jobs j join marketing_sources s on s.job=j.id
 where allowed430(a,j.id) and j.created_at<=now()-interval '24 hours'
 and not coalesce((process_state(j.id)->>'closed')::boolean,false)
 and not exists(select from case_numbers where job_id=j.id and kind='order')
 and not exists(select from post29 m where m.job=j.id and m.kind='out' and exists(
 select from trail29 y where y.msg=m.id and y.state='Testzustellung'))
 and not exists(select from lots55 l where l.job=j.id)
 and not exists(select from jsonb_array_elements((select snapshot->'leads' from marketing_versions order by rev desc limit 1)) v
 where v->>'job'=j.id::text and v->>'status' in ('Qualifiziert','Gewonnen','Verloren'))
$$;
create function gewerkora_erp.tick480() returns trigger language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=owner350();
begin
 if new.stopped or a is null then return new; end if;
 with pending as materialized(select * from pending480(a)),
 removed as (delete from watch480 w where w.actor=a and not exists(select from pending r where r.item=w.item))
 insert into watch480(actor,item,label,job,lot,partner) select a,r.* from pending r
 on conflict(actor,item) do update set label=excluded.label;
 delete from watch480 where actor=a and item='sync-error';
 return new;
exception when others then
 -- A monitoring failure must not roll back normal R350 execution.
 if a is not null then
 insert into watch480(actor,item,label) values(a,'sync-error','Interne Überwachung prüfen · '||sqlstate)
 on conflict(actor,item) do update set label=excluded.label,since=now();
 end if;
 return new;
end $$;
create trigger monitor480 after update of last_tick on gewerkora_erp.switch350 for each row execute function gewerkora_erp.tick480();

create function public.gw_hub480(op text,p jsonb default '{}') returns jsonb language plpgsql security definer
set search_path=pg_catalog,gewerkora_erp as $$
declare
 a uuid:=auth.uid(); boss uuid:=owner350(); j uuid; u uuid; alt uuid; mid uuid; f uuid; x intake480;
 z jsonb; q jsonb; matches jsonb; r text:=trim(p->>'ref'); memo text:=trim(p->>'note');
 rec record; today date:=(now() at time zone 'Europe/Berlin')::date;
 adr text:=lower(trim(p->>'address')); sub text:=trim(p->>'subject'); content text:=trim(p->>'body');
 lastid bigint; latest text; lid uuid; pid uuid;
begin
 if a is null or boss is null or jsonb_typeof(p) is distinct from 'object' or octet_length(p::text)>145000 then raise exception 'R480 access';end if;
 if a=boss then perform gewerkora_admin_security.require_lease();
 elsif op is distinct from 'mine' or staff_actor() is distinct from a or not ready390(a) then raise exception 'R480 access';end if;
 if op='provider' then
 perform gewerkora_admin_security.require_fresh();
 return 'true'::jsonb;
 end if;
 if op='mine' then
 -- Always re-evaluate both permissions and the latest assignment, even after a handover.
 select coalesce(jsonb_agg(to_jsonb(k)),'[]') into z from (
 select m.id,m.job,m.subject,n.data->>'note' note,n.created from post29 m
 join lateral(select * from notes480 where actor=boss and kind='assign' and ref=m.id::text order by id desc limit 1)n on true
 where allowed430(boss,m.job) and mail480(a,m.job) and
 case when mail480((n.data->>'person')::uuid,m.job) and not exists(
 select from team26 t where t.uid=(n.data->>'person')::uuid and today between nullif(t.cfg->>'start','')::date and nullif(t.cfg->>'end','')::date)
 then n.data->>'person' else n.data->>'deputy' end=a::text
 and (select state from trail29 where msg=m.id order by id desc limit 1) in ('Eingang','Geprüft')
 order by n.id desc limit 150) k;
 return jsonb_build_object('test_only',true,'rows',z);
 end if;
 if op='read' then
 return jsonb_build_object('test_only',true,'today',today,'clock',(select jsonb_build_object('paused',stopped,'last',last_tick) from switch350),
 'pending',coalesce((select jsonb_agg(to_jsonb(w)) from (
 select t.*,s.since from pending480(a)t left join watch480 s on s.actor=a and s.item=t.item
 where not (select stopped from switch350)
 union all select item,label,job,lot,partner,since from watch480 where actor=a and item='sync-error')w),'[]'),
 'queue',coalesce((select jsonb_agg(to_jsonb(k)) from (
 select v.id,v.subject,v.address,v.created,v.files,left(v.body,750) preview,v.ref,
 coalesce((select jsonb_agg(to_jsonb(h)) from match480(a,v.address,v.subject)h),'[]') candidates
 from intake480 v where v.actor=a and msg is null order by created limit 100)k),'[]'),
 'linked',coalesce((select jsonb_agg(to_jsonb(k)) from (
 select v.msg,v.lot,v.partner,v.files,v.matched,v.ref from intake480 v join post29 m on m.id=v.msg
 where v.actor=a and allowed430(a,m.job) order by v.created desc limit 500)k),'[]'),
 'notes',coalesce((select jsonb_agg(to_jsonb(n)) from (select id,ref,kind,data,created from notes480 where actor=a order by id desc limit 500)n),'[]'),
 'signature',(select data->>'note' from notes480 where actor=a and kind='signature' order by id desc limit 1));
 end if;
 if op='detail' then
 select * into strict rec from post29 where id=(p->>'id')::uuid;
 if not allowed430(a,rec.job) then raise exception 'R480 access';end if;
 return jsonb_build_object('test_only',true,'body',rec.body,'job',rec.job,
 'people',coalesce((select jsonb_agg(jsonb_build_object('id',s.user_id,'name',s.display_name))
 from gewerkora_v2.staff_members s where s.active and mail480(s.user_id,rec.job)),'[]'),
 'notes',coalesce((select jsonb_agg(to_jsonb(n) order by n.id desc) from notes480 n where actor=a and n.ref=rec.id::text),'[]'));
 end if;
 if p->>'confirm' is distinct from 'yes' then raise exception 'R480 confirm';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw:hub480:'||a,0));
 if op='source' then
 -- A manual test assignment must never overwrite a guest's choice or attach to a pilot.
 j:=(p->>'job')::uuid;f:=(p->>'ad')::uuid;
 perform pg_advisory_xact_lock(64182024);
 if j is null or f is null or allowed430(a,j) is not true or (process_state(j)->>'closed')::boolean
 or not exists(select from case_numbers where job_id=j and kind in ('inquiry','order'))
 or exists(select from marketing_sources where job=j)
 or coalesce(length(memo),0) not between 4 and 500 then raise exception 'R480 conflict';end if;
 select snapshot into strict z from marketing_versions where rev=(p->>'rev')::bigint and rev=(select max(rev) from marketing_versions);
 if not exists(select from jsonb_array_elements(z->'ads') s where s->>'id'=f::text and s->>'status' in ('Online','Freigegeben','Geplant','Entwurf'))
 or exists(select from jsonb_array_elements(z->'leads') s where s->>'job'=j::text and nullif(s->>'ad','') is not null)
 then raise exception 'R480 conflict';end if;
 insert into marketing_sources(job,ad) values(j,f);
 r:=j::text;q:=jsonb_build_object('ad',f,'origin','manual-test');
 elsif op in ('receive','route') then
 if op='receive' then
 if coalesce(length(r),0) not between 3 and 200 or coalesce(length(adr),0)>254 or coalesce(adr,'') !~ '^[^[:space:]<>@]+@[^[:space:]<>@]+[.][^[:space:]<>@]+$'
 or coalesce(length(sub),0) not between 2 and 200 or sub ~ '[[:cntrl:]]' or coalesce(length(content),0) not between 2 and 30000
 or jsonb_typeof(p->'files') is distinct from 'array' or jsonb_array_length(p->'files')>25 then raise exception 'R480 input';end if;
 select * into x from intake480 where actor=a and ref=r;
 if found then
 if x.address<>adr or x.subject<>sub or x.files<>p->'files' or coalesce(x.body,(select body from post29 where id=x.msg)) is distinct from content then raise exception 'R480 conflict';end if;
 return jsonb_build_object('test_only',true,'duplicate',true,'id',x.id,'msg',x.msg);
 end if;
 if exists(select from post29 where ref=r) then raise exception 'R480 conflict';end if;
 if exists(select from jsonb_array_elements(p->'files')v where coalesce(length(v->>'name'),0) not between 1 and 200
 or coalesce(v->>'size','') !~ '^[0-9]{1,9}$' or length(v::text)>1100) then raise exception 'R480 input';end if;
 insert into intake480(actor,ref,address,subject,body,files) values(a,r,adr,sub,content,p->'files') returning * into x;
 else select * into strict x from intake480 where actor=a and id=(p->>'id')::uuid and msg is null for update;end if;
 select coalesce(jsonb_agg(to_jsonb(h)),'[]') into matches from match480(a,x.address,x.subject) h;
 if op='receive' then
 if jsonb_array_length(matches)<>1 or matches->0->>'exact' is distinct from 'true'
 then return jsonb_build_object('test_only',true,'id',x.id,'queued',true);end if;
 q:=matches->0;
 else
 if coalesce(length(memo),0) not between 4 and 500 then raise exception 'R480 confirm';end if;
 select value into q from jsonb_array_elements(matches) where value->>'job'=p->>'job' and coalesce(value->>'lot','')=coalesce(p->>'lot','');
 if q is null then raise exception 'R480 conflict';end if;
 end if;
 j:=(q->>'job')::uuid;
 z:=public.gw_post29(j,'in',jsonb_build_object('ref',x.ref,'address',x.address,'subject',x.subject,'body',x.body,'confirmed',true));
 mid:=(z->>'id')::uuid;
 if mid is null then raise exception 'R480 conflict';end if;
 update intake480 set msg=mid,lot=(q->>'lot')::uuid,partner=(q->>'partner')::uuid,body=null,
 matched=case when op='receive' then 'Kennung und Kontakt' else 'Geprüft · '||memo end where id=x.id;
 return jsonb_build_object('test_only',true,'id',x.id,'msg',mid,'job',j);
 elsif op in ('assign','response','note','attachment') then
 mid:=(p->>'id')::uuid;r:=mid::text;
 select job into strict j from post29 where id=mid for update;
 if not allowed430(a,j) then raise exception 'R480 access';end if;
 if op='assign' then
 u:=(p->>'person')::uuid;alt:=nullif(p->>'deputy','')::uuid;
 if not mail480(u,j) or u is null or (alt is not null and (alt=u or not mail480(alt,j))) then raise exception 'R480 access';end if;
 if coalesce((select max(id) from notes480 where actor=a and kind='assign' and ref=r),0) is distinct from (p->>'rev')::bigint then raise exception 'R480 conflict';end if;
 q:=jsonb_build_object('person',u,'deputy',alt);
 elsif op='response' then
 if not exists(select from intake480 where actor=a and msg=mid and partner is not null)
 or exists(select from notes480 where actor=a and ref=r and kind=op) then raise exception 'R480 conflict';end if;
 elsif op='attachment' then
 f:=(p->>'file')::uuid;
 if not exists(select from vault430 where actor=a and job=j and id=f and sealed is not null)
 or exists(select from notes480 where actor=a and ref=r and kind=op and data->>'file'=f::text) then raise exception 'R480 conflict';end if;
 q:=jsonb_build_object('file',f);memo:='Original verknüpft';
 end if;
 elsif op in ('addendum','award') then
 lid:=(p->>'lot')::uuid;pid:=(p->>'partner')::uuid;r:=lid::text;
 select l.job,i.state,i.valid,i.total,i.prices,l.lines,d.valid as doc_until,d.blocked,d.verified,d.account,i.recipient
 into strict rec from lots55 l join invites55 i on i.lot=l.id join directory55 d on d.partner=i.partner
 where l.actor=a and l.id=lid and i.partner=pid and l.cancelled is null for update of l,i,d;
 if (process_state(rec.job)->>'closed')::boolean or not allowed430(a,rec.job) or rec.state<>'Angebot' or rec.valid is null or rec.valid<today or coalesce(rec.total,0)<=0
 or rec.doc_until<today or not rec.verified or rec.blocked or rec.account is distinct from rec.recipient or hold55(pid)
 or jsonb_array_length(rec.prices) is distinct from jsonb_array_length(rec.lines)
 or coalesce((select max(id) from notes480 where actor=a and ref=r and kind in ('award','addendum')),0) is distinct from (p->>'rev')::bigint
 then raise exception 'R480 conflict';end if;
 select id,action into lastid,latest from audit220 where actor=a and section='tender' and ref=r order by id desc limit 1;
 if lastid is distinct from (p->>'audit')::bigint then raise exception 'R480 conflict';end if;
 if op='award' and (latest is distinct from 'recommend' or (select payload->>'partner' from audit220 where id=lastid) is distinct from pid::text
 or exists(select from notes480 where actor=a and kind=op and ref=r and data->>'audit'=lastid::text))
 then raise exception 'R480 conflict';end if;
 if op='addendum' and coalesce(p->>'amount','') !~ '^-?[1-9][0-9]{0,10}$' then raise exception 'R480 input';end if;
 q:=jsonb_build_object('partner',pid,'total',rec.total,'audit',lastid,'amount',case when op='addendum' then (p->>'amount')::bigint end);
 elsif op='signature' then r:='owner';
 else raise exception 'R480 input';end if;
 if coalesce(length(memo),0) not between 3 and 900 then raise exception 'R480 input';end if;
 insert into notes480(actor,kind,ref,data) values(a,op,r,coalesce(q,'{}')||jsonb_build_object('note',memo)) returning id into lastid;
 return jsonb_build_object('test_only',true,'revision',lastid);
exception when no_data_found or unique_violation then raise exception 'R480 conflict';
end $$;
revoke all on function gewerkora_erp.mail480(uuid,uuid),gewerkora_erp.match480(uuid,text,text),gewerkora_erp.pending480(uuid),gewerkora_erp.tick480(),public.gw_hub480(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_hub480(text,jsonb) to authenticated;
notify pgrst,'reload schema';
