-- R31–40: scoped workflows on the append-only cockpit journal.
create function gewerkora_erp.can_review40(a uuid,j uuid) returns boolean language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select coalesce(access26(a,j,1,1)='direct' and access26(a,j,32,10)='direct' and
 exists(select from team26 t where t.uid=a and t.cfg->>'finance28'='true')
 and not is_pilot_case(j) and not exists(select from case_list_disposition where job_id=j and state<>'active'),false)
$$;
create function gewerkora_erp.run40(a uuid,op text,p jsonb) returns jsonb language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare own boolean:=exists(select from gewerkora_v2.owner_identity where user_id=a);
 k text:=p->>'kind';j uuid:=nullif(p->>'job','')::uuid;v jsonb:=p->'data';i uuid:=coalesce((p->>'item')::uuid,gen_random_uuid());
 r cockpit_events;t uuid;due date;key text;country text;outcome text;today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 if a is null or not exists(select from gewerkora_v2.settings where singleton and staging_enabled) or op is null then raise exception 'Testzugriff erforderlich';end if;
 if op='queue' and not own then
 return (select coalesce(jsonb_agg(jsonb_build_object('item',item,'title',data->>'title','note',data->>'note','due',data->>'due','cents',data->>'cents','ver',ver,'job',job) order by created),'[]')
 from cockpit_latest x where kind='change40' and data->>'state'='Offen' and actor<>a and data->>'person'=a::text and can_review40(a,job));end if;
 if not own and op in ('learn','submit_learning') then
 if not exists(select from team26 u join gewerkora_v2.staff_members m on m.user_id=u.uid and m.active where u.uid=a and u.cfg->>'enabled'='true') then raise exception 'Kein Lernzugriff';end if;
 if op='learn' then
 return (select coalesce(jsonb_agg(jsonb_build_object('item',item,'title',data->>'title','note',data->>'note','due',data->>'due','topic',data->>'topic','submission',data->>'submission','ver',ver) order by created),'[]')
 from cockpit_latest where kind='learn40' and data->>'state'='Offen' and data->>'person'=a::text);end if;
 perform pg_advisory_xact_lock(hashtext(i::text));
 select * into r from cockpit_latest where item=i and kind='learn40' and data->>'state'='Offen' and data->>'person'=a::text;
 if not found or r.ver is distinct from (p->>'ver')::int or r.data ? 'submission' or coalesce(length(trim(p->>'proof')),0) not between 5 and 1000 then raise exception 'Lernnachweis oder Version prüfen';end if;
 insert into cockpit_events(item,ver,kind,actor,data) values(i,r.ver+1,r.kind,a,r.data||jsonb_build_object('submission',trim(p->>'proof')));
 return '{"submitted":true}';
 end if;
 if not own and op<>'review' then raise exception 'Kein Zugriff';end if;
 if own and op='search' then
 select * into r from cockpit_latest where item=i and kind='watch40' and data->>'state'='Offen';
 if not found then raise exception 'Aktiver Suchauftrag fehlt';end if;
 key:=lower(trim(r.data->>'term'));country:=r.data->>'country';
 return (with hits as (
 select distinct on (lower(split_part(btrim(source_url),'#',1))) id,title,region,deadline,source_url,source_updated_at,lat,lon
 from gewerkora_v2.jobs where kind='information' and status='open' and (deadline is null or deadline>=today)
 and country=any(country_codes) and source_url ~ '^https://[^[:space:]]+$'
 and strpos(lower(concat_ws(' ',title,region,performance_city)),key)>0
 order by lower(split_part(btrim(source_url),'#',1)),source_updated_at desc nulls last,id
 ),ranked as (select *,case when r.data->>'km' is not null then
 6371*acos(least(1::float8,greatest(-1::float8,sin(radians((r.data->>'lat')::float8))*sin(radians(lat))+cos(radians((r.data->>'lat')::float8))*cos(radians(lat))*cos(radians(lon-(r.data->>'lon')::float8))))) end distance
 from hits where r.data->>'km' is null or (lat between -90 and 90 and lon between -180 and 180))
 select coalesce(jsonb_agg(z),'[]') from (select *,coalesce(source_updated_at>r.created,false) fresh from ranked where distance is null or distance<=(r.data->>'km')::int order by fresh desc,deadline nulls last,id limit 100) z);
 end if;
 if own and op='health' then
 return jsonb_build_object('time',now(),'journal',(select count(*) from cockpit_events),
 'tables',(select count(*) from pg_class where relnamespace='gewerkora_erp'::regnamespace and relkind='r'),
 'without_rls',(select count(*) from pg_class where relnamespace='gewerkora_erp'::regnamespace and relkind='r' and not relrowsecurity),
 'direct',(select count(*) from pg_class where relnamespace='gewerkora_erp'::regnamespace and relkind='r' and (has_table_privilege('anon',oid,'SELECT,INSERT,DELETE,UPDATE') or has_table_privilege('authenticated',oid,'SELECT,INSERT,DELETE,UPDATE'))),
 'sessions',(select count(*) from pg_stat_activity where datname=current_database()),
 'sources',(select count(distinct source_url) from gewerkora_v2.jobs where kind='information' and status='open' and (deadline is null or deadline>=today) and country_codes && array['DEU','AUT','CHE','FRA','NLD','BEL','LUX','POL','CZE','DNK']::text[] and source_url like 'https://%'));
 end if;
 if op not in ('create','finish','review') then raise exception 'Unbekannte Aktion';end if;
 if op<>'create' then
 select * into r from cockpit_latest where item=i;
 if not found or r.kind not like '%40' or r.data->>'state'<>'Offen' or r.ver is distinct from (p->>'ver')::int then raise exception 'Vorgang nicht mehr offen';end if;
 j:=r.job;k:=r.kind;t:=r.task;
 end if;
 perform pg_advisory_xact_lock(hashtext(i::text));
 if exists(select from cockpit_events where item=i and ver>coalesce(r.ver,0)) then raise exception 'Version prüfen';end if;
 if j is not null then
 perform 1 from gewerkora_v2.jobs where id=j and kind in ('request','direct','sos') for update;
 if not found or is_pilot_case(j) or exists(select from case_list_disposition where job_id=j and state<>'active') then raise exception 'Aktive Testakte erforderlich';end if;
 end if;
 if op='create' then
 if k is null or k not in ('part40','change40','quality40','staff40','learn40','branch40','watch40','campaign40','file40','call40','expense40','drill40') or jsonb_typeof(v) is distinct from 'object' or length(v::text)>5000 or coalesce(length(trim(v->>'title')),0) not between 2 and 120 or coalesce(length(trim(v->>'note')),0) not between 4 and 1500 then raise exception 'Titel und Beschreibung prüfen';end if;
 v:=(v-'result'-'proof'-'reviewer'-'submission')||'{"state":"Offen"}';
 due:=(v->>'due')::date;
 if due is null then raise exception 'Frist fehlt';end if;
 if k in ('part40','change40','quality40','call40','file40') and j is null then raise exception 'Akte fehlt';end if;
 if k in ('change40','part40','quality40') and (process_state(j)->>'closed')::boolean then raise exception 'Auftrag abgeschlossen';end if;
 if k in ('expense40','change40','part40','campaign40') and (coalesce(v->>'cents','') !~ '^-?[0-9]{1,11}$' or (v->>'cents')::bigint<0 and k<>'change40') then raise exception 'Centbetrag prüfen';end if;
 if k in ('staff40','learn40','change40') and not exists(select from team26 where uid=(v->>'person')::uuid) then raise exception 'Person fehlt';end if;
 if k='change40' and (v->>'person'=a::text or not can_review40((v->>'person')::uuid,j)) then raise exception 'Zugewiesene zweite Person mit Finanzrecht und direktem Zugriff auf Schritte 1 und 32 erforderlich';end if;
 if k='staff40' and nullif(v->>'handover','') is not null and (v->>'person'=v->>'handover' or not exists(select from team26 where uid=(v->>'handover')::uuid)) then raise exception 'Übergabe prüfen';end if;
 if k='campaign40' and (v->>'adA' is not distinct from v->>'adB' or (select count(distinct ad->>'id') from jsonb_array_elements((select snapshot->'ads' from marketing_versions order by rev desc limit 1)) ad where ad->>'id' in (v->>'adA',v->>'adB'))<>2) then raise exception 'Zwei aktuelle Anzeigen auswählen';end if;
 if k='branch40' and not exists(select from partner_master where id=(v->>'partner')::uuid) then raise exception 'Betrieb fehlt';end if;
 if k='file40' and not exists(select from case_file_archive where job_id=j and id=(v->>'file')::uuid) then raise exception 'Datei gehört nicht zur Akte';end if;
 if k='watch40' then
 if coalesce(v->>'country','') not in ('DEU','AUT','CHE','FRA','NLD','BEL','LUX','POL','CZE','DNK') or coalesce(length(trim(v->>'term')),0) not between 2 and 80 then raise exception 'Land und Suchwort prüfen';end if;
 if nullif(v->>'km','') is null then v:=v-'km'-'lat'-'lon';
 elsif not coalesce((v->>'km')::int between 1 and 500 and (v->>'lat')::float8 between -90 and 90 and (v->>'lon')::float8 between -180 and 180,false) then raise exception 'Mittelpunkt und Radius prüfen';end if;
 end if;
 if k='expense40' then
 perform pg_advisory_xact_lock(hashtext('expense40'));
 if coalesce(length(trim(v->>'reference')),0)<2 or exists(select from cockpit_latest where kind=k and data->>'state'<>'Verworfen' and lower(trim(data->>'reference'))=lower(trim(v->>'reference'))) then raise exception 'Lieferant und Belegnummer eindeutig angeben';end if;
 end if;
 if k in ('part40','change40','quality40','call40') and not (process_state(j)->>'closed')::boolean then
 insert into gewerkora_v2.case_tasks(job_id,created_by,title,due_on) values(j,a,'Prüfen · '||left(v->>'title',90),due) returning id into t;
 end if;
 else
 outcome:=p->>'state';
 if coalesce(length(trim(p->>'proof')),0) not between 5 and 1000 then raise exception 'Nachweis erforderlich';end if;
 if op='review' then
 if own or k<>'change40' or r.actor=a or r.data->>'person' is distinct from a::text or not can_review40(a,j) or coalesce(outcome,'') not in ('Freigegeben','Abgelehnt') then raise exception 'Prüfrecht fehlt';end if;
 elsif not own or coalesce(outcome,'') not in ('Erledigt','Verworfen') or (k='change40' and outcome<>'Verworfen') then raise exception 'Freigabe gesperrt';end if;
 v:=r.data||jsonb_build_object('state',outcome,'proof',trim(p->>'proof'),'reviewer',a);
 end if;
 insert into cockpit_events(item,ver,kind,job,actor,data,task) values(i,coalesce(r.ver,0)+1,k,j,a,v,t);
 if t is not null and op<>'create' then update gewerkora_v2.case_tasks set done_at=now() where id=t and job_id=j;end if;
 return jsonb_build_object('item',i,'task',t);
end $$;
create function public.gw_suite40(p_op text,p_data jsonb default '{}') returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
begin
 if exists(select from gewerkora_v2.owner_identity where user_id=auth.uid()) then
 perform gewerkora_admin_security.require_lease();
 if p_op in ('create','finish') then perform gewerkora_admin_security.require_fresh();end if;
 end if;
 return gewerkora_erp.run40(auth.uid(),p_op,p_data);
end $$;
create function gewerkora_erp.guard40() returns trigger language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
begin
 if old.done_at is null and new.done_at is not null and exists(select from cockpit_latest where task=new.id and kind in ('change40','part40','quality40','call40') and data->>'state'='Offen') then raise exception 'Zuerst in Unternehmenssteuerung oder Nachtragsprüfung abschließen';end if;
 return new;
end $$;
create trigger suite40_guard before update of done_at on gewerkora_v2.case_tasks for each row execute function gewerkora_erp.guard40();
revoke all on function gewerkora_erp.can_review40(uuid,uuid),gewerkora_erp.run40(uuid,text,jsonb),gewerkora_erp.guard40(),public.gw_suite40(text,jsonb) from public,anon,authenticated;
grant execute on function public.gw_suite40(text,jsonb) to authenticated;

-- Applies only to new reservations in the staging outbox.
create function gewerkora_erp.contact_guard40() returns trigger language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
begin
 if exists(select from post29 m join cockpit_latest c on c.job=m.job where m.id=new.msg and c.kind='consent' and c.data->>'channel'='E-Mail' and c.data->>'state' in ('Widerspruch','Widerrufen')) then
 raise exception 'E-Mail für diese Testakte gesperrt';end if;
 return new;
end $$;
revoke all on function gewerkora_erp.contact_guard40() from public,anon,authenticated;
create trigger contact_guard40 before insert on gewerkora_erp.delivery29 for each row execute function gewerkora_erp.contact_guard40();
