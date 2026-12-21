-- R43. Extend the existing ERP directory. All writes below are staging only.
create table gewerkora_erp.directory55(
 partner uuid primary key references gewerkora_erp.partner_master(id),
 trade text not null,region text not null,source text not null,slots int not null check(slots between 0 and 999),
 valid date not null,verified boolean not null default false,blocked boolean not null default false,
 account uuid unique,version int not null default 1,created timestamptz not null default now());
create table gewerkora_erp.requests55(
 account uuid primary key,company text not null,trade text not null,region text not null,
 created timestamptz not null default now(),partner uuid references gewerkora_erp.directory55(partner) unique);
create table gewerkora_erp.events55(
 id bigint generated always as identity primary key, actor uuid not null,action text not null,object_id uuid,at_time timestamptz default clock_timestamp());
create function gewerkora_erp.directory_run55(a uuid,op text,p jsonb) returns jsonb language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare v jsonb;namekey text;webkey text;id55 uuid;src text;num int:=0;old directory55;acct uuid;
begin
 if op='import' then
 if jsonb_typeof(p->'rows') is distinct from 'array' or jsonb_array_length(p->'rows') not between 1 and 200 or p->>'rights' is distinct from 'true' then raise exception 'Quelle und Nutzungsrechte bestätigen';end if;
 perform pg_advisory_xact_lock(hashtext('directory55'));
 for v in select value from jsonb_array_elements(p->'rows') loop
 num:=num+1;namekey:=lower(regexp_replace(trim(v->>'name'),'[[:space:]]+',' ','g'));
 webkey:=lower(split_part(regexp_replace(coalesce(trim(v->>'website'),''),'^https://(www\.)?','','i'),'/',1));
 src:=trim(v->>'source');
 if coalesce(length(namekey),0) not between 2 and 160 or coalesce(length(src),0) not between 3 and 250
 or coalesce(length(trim(v->>'region')),0) not between 2 and 100 or coalesce(length(trim(v->>'trade')),0) not between 2 and 120
 or (coalesce(trim(v->>'website'),'')<>'' and trim(v->>'website') !~* '^https://[a-z0-9.-]+\.[a-z]{2,}(/[^[:space:]]*)?$')
 or coalesce(v->>'slots','') !~ '^[0-9]{1,3}$' or (v->>'valid')::date is null then raise exception 'Zeile % prüfen',num;end if;
 -- R44. Same business name or host requires manual resolution.
 select id into id55 from partner_master where lower(regexp_replace(trim(name),'[[:space:]]+',' ','g'))=namekey or
 (webkey<>'' and lower(split_part(regexp_replace(website,'^https?://(www\.)?','','i'),'/',1))=webkey) limit 1;
 if found then
 if (v->>'existing')::uuid is distinct from id55 or exists(select from directory55 where partner=id55) or not exists(select from partner_master where id=id55 and lower(regexp_replace(trim(name),'[[:space:]]+',' ','g'))=namekey) then raise exception 'Dublettenverdacht in Zeile % · Import zurückgesetzt',num;end if;
 else
 if nullif(v->>'existing','') is not null then raise exception 'Bestand geändert';end if;
 insert into partner_master(name,name_key,website,web_key,created_by) values(trim(v->>'name'),namekey,coalesce(trim(v->>'website'),''),webkey,a) returning id into id55;
 end if;
 insert into directory55(partner,trade,region,source,slots,valid) values(id55,trim(v->>'trade'),trim(v->>'region'),src,(v->>'slots')::int,(v->>'valid')::date);
 insert into events55(actor,action,object_id) values(a,op,id55);
 end loop;return jsonb_build_object('count',num);
 elsif op='research' then
 return (select coalesce(jsonb_agg(x),'[]') from (select distinct c.name,c.website from gewerkora_v2.case_candidates c
 where not is_pilot_case(c.job_id) and not exists(select from partner_master m where lower(trim(m.name))=lower(trim(c.name))) order by 1 limit 200)x);
 elsif op in ('verify','block','connect','disconnect','renew') then
 select * into old from directory55 where partner=(p->>'partner')::uuid for update;
 if not found or old.version is distinct from (p->>'version')::int then raise exception 'Bestand neu laden';end if;
 if op='verify' then
 if old.valid<(now() at time zone 'Europe/Berlin')::date or p->>'confirmed' is distinct from 'true' then raise exception 'Gültigen Nachweis prüfen';end if;
 update directory55 set verified=true,blocked=false where partner=old.partner;
 elsif op='renew' then
 update directory55 set valid=(p->>'valid')::date,slots=(p->>'slots')::int,verified=false where partner=old.partner;
 elsif op='block' then update directory55 set blocked=true,verified=false where partner=old.partner;
 elsif op='disconnect' then
 update requests55 set partner=null where partner=old.partner;
 update directory55 set account=null,verified=false where partner=old.partner;
 else
 -- R45. Only a confirmed tester can request access. An owner must assign them separately.
 select account into acct from requests55 where account=(p->>'account')::uuid and partner is null for update;
 if acct is null or old.account is not null or old.blocked or p->>'confirmed' is distinct from 'true' or not exists(select from gewerkora_v2.cloud_testers where user_id=acct) then raise exception 'Antrag und Identität prüfen';end if;
 update requests55 set partner=old.partner where account=acct;
 update directory55 set account=acct,verified=false where partner=old.partner;
 end if;
 update directory55 set version=version+1 where partner=old.partner;
 insert into events55(actor,action,object_id) values(a,op,old.partner);return '{"ok":true}';
 end if;
 raise exception 'Unbekannte Verzeichnisaktion';
end $$;
revoke all on function gewerkora_erp.directory_run55(uuid,text,jsonb) from public,anon,authenticated;
-- R49/R50. Take immutable snapshots. No public catalog entry or mail is generated.
create table gewerkora_erp.lots55(
 id uuid primary key default gen_random_uuid(),job uuid not null references gewerkora_v2.jobs(id),
 title text not null,trade text not null,region text not null,deadline date not null,lines jsonb not null,
 actor uuid not null,created timestamptz not null default now(),cancelled timestamptz);
create table gewerkora_erp.invites55(
 lot uuid references gewerkora_erp.lots55(id),partner uuid references gewerkora_erp.directory55(partner),
 recipient uuid not null,seen timestamptz,answered timestamptz,state text not null default 'Offen',
 prices jsonb,total bigint,valid date,offer uuid,primary key(lot,partner),unique(lot,recipient));
do $$ declare t text;
begin
 foreach t in array array['directory55','requests55','events55','lots55','invites55'] loop
 execute format('alter table gewerkora_erp.%I enable row level security',t);
 execute format('revoke all on gewerkora_erp.%I from public,anon,authenticated',t);
 end loop;
end $$;
create function gewerkora_erp.hold55(pid uuid) returns boolean language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select exists(select from cockpit_latest where data->>'partner'=pid::text and
 ((kind='branch40' and data->>'state'='Offen' and (data->>'topic'='Reklamation' or (data->>'topic' in ('Versicherung','Zertifikat') and data->>'due'<to_char(now() at time zone 'Europe/Berlin','YYYY-MM-DD'))))
 or (kind='partner' and data->>'state'<>'Verworfen' and data->>'blocked'='Ja')))
 or exists(select from (select distinct on(entry_id) payload from partner_master_entries where master_id=pid and kind='certificate' order by entry_id,id desc)x where x.payload->>'active'<>'false' and nullif(x.payload->>'expires_on','')::date<current_date)
$$;
create function gewerkora_erp.tender55(a uuid,op text,p jsonb) returns jsonb language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare own boolean:=exists(select from gewerkora_v2.owner_identity where user_id=a);
 today date:=(clock_timestamp() at time zone 'Europe/Berlin')::date; d directory55;l lots55;i invites55;v jsonb;
 id55 uuid:=(p->>'id')::uuid;pid uuid; j uuid;counter int:=0;amount bigint:=0;price bigint;cid uuid;oid uuid;
begin
 if a is null or op is null or p is null or length(p::text)>260000 or not exists(select from gewerkora_v2.settings where singleton and staging_enabled) then raise exception 'Nur Testbetrieb';end if;
 if not own then
 if not exists(select from gewerkora_v2.cloud_testers b join auth.users u on u.id=b.user_id where b.user_id=a and u.email_confirmed_at is not null)
 or not coalesce(public.gw_v2_cloud_allowed(a),false) or exists(select from gewerkora_v2.staff_members where user_id=a) then raise exception 'Bestätigtes Testkonto erforderlich';end if;
 if op='request' then
 if p->>'confirmed' is distinct from 'on' or coalesce(length(trim(p->>'company')),0) not between 2 and 160 or coalesce(length(trim(p->>'trade')),0) not between 2 and 120 or coalesce(length(trim(p->>'region')),0) not between 2 and 100 then raise exception 'Profil prüfen';end if;
 insert into requests55(account,company,trade,region) values(a,trim(p->>'company'),trim(p->>'trade'),trim(p->>'region'));
 return '{"ok":true}';end if;
 select * into d from directory55 where account=a for share;
 if op='portal' then
 return jsonb_build_object('request',exists(select from requests55 where account=a),'company',(select name from partner_master where id=d.partner),
 'enabled',coalesce(d.verified and not d.blocked and d.valid>=today and not hold55(d.partner),false),
 'items',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'trade',x.trade,'region',x.region,'title',x.title,'lines',x.lines,'deadline',x.deadline,
 'state',case when x.cancelled is not null then 'Zurückgezogen' when b.state='Offen' and x.deadline<today then 'Abgelaufen' else b.state end,'total',b.total,'seen',b.seen,'prices',b.prices,'valid',b.valid) order by x.created desc),'[]')
 from invites55 b join lots55 x on b.lot=x.id where b.recipient=a and b.partner=d.partner and d.verified and not d.blocked and d.valid>=today and not hold55(d.partner) and not is_pilot_case(x.job) and not exists(select from case_list_disposition where job_id=x.job and state<>'active')));
 end if;
 if op not in ('bid','decline','seen') or d.partner is null or d.blocked or not d.verified or d.valid<today or hold55(d.partner) then raise exception 'Kein Bieterzugriff';end if;
 select x.* into l from lots55 x join invites55 b on b.lot=x.id where x.id=id55 and b.partner=d.partner and b.recipient=a and x.cancelled is null for update of x;
 if not found or is_pilot_case(l.job) or exists(select from case_list_disposition where job_id=l.job and state<>'active') then raise exception 'Keine aktive Einladung';end if;
 select * into strict i from invites55 where lot=id55 and partner=d.partner for update;
 update invites55 set seen=coalesce(seen,now()) where lot=id55 and partner=d.partner;
 if op='seen' then return '{"ok":true}';end if;
 perform 1 from gewerkora_v2.jobs where id=l.job for update;
 if i.state<>'Offen' or l.deadline<today or (process_state(l.job)->>'closed')::boolean then raise exception 'Angebotsphase beendet';end if;
 if op='decline' then update invites55 set state='Abgesagt',answered=now() where lot=id55 and partner=d.partner;
 else
 -- R51/R52. Only fully priced gross bids. Recompute amounts from the released quantities.
 if jsonb_typeof(p->'prices') is distinct from 'array' or jsonb_array_length(p->'prices')<>jsonb_array_length(l.lines) or not coalesce((p->>'valid')::date between l.deadline and today+730,false) then raise exception 'Alle Preise und Gültigkeit prüfen';end if;
 for v in select value from jsonb_array_elements(l.lines) loop
 if coalesce(p->'prices'->>counter,'') !~ '^[1-9][0-9]{0,8}$' then raise exception 'Positive Einzelpreise in Cent erforderlich';end if;
 price:=(p->'prices'->>counter)::bigint;amount:=amount+round(price*(v->>'qty')::numeric);counter:=counter+1;
 end loop;
 if amount not between 1 and 99999999999 then raise exception 'Gesamtsumme prüfen';end if;
 select candidate_id into cid from partner_master_links where master_id=d.partner and job_id=l.job limit 1;
 if cid is null then
 insert into gewerkora_v2.case_candidates(job_id,name,website,status,created_by) select l.job,name,website,'interested',l.actor from partner_master where id=d.partner returning id into cid;
 insert into partner_master_links(candidate_id,master_id,job_id,actor_id) values(cid,d.partner,l.job,l.actor);end if;
 oid:=gen_random_uuid();
 insert into received_offers(id,job_id,candidate_id,reference,received_on,valid_until,amount_cents,basis,description,source_note,actor_id)
 values(oid,l.job,cid,'TEST-'||left(id55::text,8)||'-'||left(d.partner::text,8),today,(p->>'valid')::date,amount,'gross',l.title,'Testportal · '||id55,l.actor);
 update invites55 set state='Angebot',answered=now(),prices=p->'prices',valid=(p->>'valid')::date,total=amount,offer=oid where lot=id55 and partner=d.partner;
 end if;
 insert into events55(actor,action,object_id) values(a,op,id55);return jsonb_build_object('total',amount);
 end if;
 if op='overview' then
 return jsonb_build_object('partners',(select coalesce(jsonb_agg((to_jsonb(g)-'account')||jsonb_build_object('account',g.account is not null,'name',m.name,'website',m.website,'hold',hold55(g.partner)) order by m.name),'[]') from directory55 g join partner_master m on m.id=g.partner),
 'masters',(select coalesce(jsonb_agg(jsonb_build_object('id',id,'name',name,'website',website)),'[]') from partner_master),
 'requests',(select coalesce(jsonb_agg(to_jsonb(q)||jsonb_build_object('email',u.email)),'[]') from requests55 q join auth.users u on u.id=q.account where q.partner is null),
 'jobs',(select coalesce(jsonb_agg(jsonb_build_object('id',x.id,'title',x.title,'region',x.region,'text',left(x.public_description,5000)) order by x.created_at desc),'[]') from gewerkora_v2.jobs x where x.kind in ('direct','sos','request') and not is_pilot_case(x.id) and not exists(select from case_list_disposition where job_id=x.id and state<>'active')),
 'lots',(select coalesce(jsonb_agg((to_jsonb(x)-'actor')||jsonb_build_object('bids',(select jsonb_agg((to_jsonb(z)-'recipient')||jsonb_build_object('name',m.name)) from invites55 z join partner_master m on m.id=z.partner where z.lot=x.id)) order by x.created desc),'[]') from lots55 x where not is_pilot_case(x.job)));
 elsif op='publish' then
 j:=(p->>'job')::uuid;
 perform 1 from gewerkora_v2.jobs where id=j and kind in ('direct','request','sos') for update;
 if not found or is_pilot_case(j) or exists(select from case_list_disposition where job_id=j and state<>'active') or (process_state(j)->>'closed')::boolean then raise exception 'Aktive Testakte erforderlich';end if;
 if p->>'confirmed' is distinct from 'on' or not coalesce((p->>'deadline')::date between today and today+365,false) or coalesce(length(trim(p->>'title')),0) not between 3 and 150 or coalesce(length(trim(p->>'region')),0) not between 2 and 100 or coalesce(length(trim(p->>'trade')),0) not between 2 and 120 or jsonb_typeof(p->'lines') is distinct from 'array' or jsonb_array_length(p->'lines') not between 1 and 100 or jsonb_typeof(p->'partners') is distinct from 'array' or jsonb_array_length(p->'partners') not between 1 and 30 then raise exception 'Akte, Freigabe, Frist, Positionen und Bieter prüfen';end if;
 for v in select value from jsonb_array_elements(p->'lines') loop
 if jsonb_typeof(v->'name') is distinct from 'string' or coalesce(length(trim(v->>'name')),0) not between 3 and 150 or coalesce(v->>'unit','') not in ('m²','m³','m','Stk','h','psch') or coalesce(v->>'qty','') !~ '^[0-9]{1,6}(\.[0-9]{1,3})?$' or (v->>'qty')::numeric<=0 then raise exception 'Position prüfen';end if;
 end loop;
 if (select count(distinct lower(trim(value->>'name'))) from jsonb_array_elements(p->'lines'))<>jsonb_array_length(p->'lines') then raise exception 'Doppelte Position';end if;
 if exists(select from lots55 where job=j and lower(title)=lower(trim(p->>'title')) and cancelled is null and deadline>=today) then raise exception 'Ausschreibung bereits offen';end if;
 insert into lots55(job,title,trade,region,deadline,lines,actor)
 values(j,trim(p->>'title'),trim(p->>'trade'),trim(p->>'region'),(p->>'deadline')::date,(select jsonb_agg(jsonb_build_object('name',trim(value->>'name'),'unit',value->>'unit','qty',(value->>'qty')::numeric) order by n) from jsonb_array_elements(p->'lines') with ordinality t(value,n)),a) returning id into id55;
 for pid in select value::uuid from jsonb_array_elements_text(p->'partners') order by 1 loop
 select * into d from directory55 where partner=pid for share;
 if not found or d.account is null or d.blocked or not d.verified or d.valid<today or d.slots<1 or hold55(pid) or not exists(select from regexp_split_to_table(d.trade,',') g where lower(trim(g))=lower(trim(p->>'trade'))) or not exists(select from gewerkora_v2.cloud_testers where user_id=d.account) or exists(select from gewerkora_v2.test_request_details where job_id=j and actor=d.account) then raise exception 'Bieter nicht geeignet oder identisch mit Auftraggeber';end if;
 -- R54. The invitation is also the recipient-scoped portal notification.
 insert into invites55(lot,partner,recipient) values(id55,pid,d.account);
 end loop;
 elsif op='cancel' then
 update lots55 set cancelled=now() where id=id55 and cancelled is null and not exists(select from invites55 where lot=id55 and state='Angebot');
 if not found then raise exception 'Nur ohne eingegangenes Angebot zurückziehbar';end if;
 else return directory_run55(a,op,p);end if;
 insert into events55(actor,action,object_id) values(a,op,id55);return jsonb_build_object('id',id55);
end $$;
create function public.gw_tender55(p_op text,p_data jsonb default '{}') returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
begin
 if exists(select from gewerkora_v2.owner_identity where user_id=auth.uid()) then
 perform gewerkora_admin_security.require_lease();
 if p_op not in ('overview','research') then perform gewerkora_admin_security.require_fresh();end if;
 end if;
 return gewerkora_erp.tender55(auth.uid(),p_op,p_data);
end $$;
revoke all on function gewerkora_erp.hold55(uuid),gewerkora_erp.tender55(uuid,text,jsonb),public.gw_tender55(text,jsonb) from public,anon,authenticated;
grant execute on function public.gw_tender55(text,jsonb) to authenticated;
