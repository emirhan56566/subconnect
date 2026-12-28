create table gewerkora_v2.test_request_details(
 job_id uuid primary key references gewerkora_v2.jobs(id) on delete cascade,
 actor uuid not null references auth.users(id) on delete cascade,
 trade text not null, postal_code text not null, customer_type text not null default '', requested_start text not null default '', urgency text not null default '', latest_start_local text not null default '',
 created_at timestamptz not null default now()
);
alter table gewerkora_v2.test_request_details enable row level security;
revoke all on gewerkora_v2.test_request_details from public,anon,authenticated;
grant select,insert on gewerkora_v2.test_request_details to service_role;
grant select(email_confirmed_at) on auth.users to service_role;
create function public.gw_v35_test_request(p_actor uuid,p_email text,p_data jsonb) returns jsonb language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare jid uuid; trade_name text; sector_name text; phone text; description text; budget bigint; result jsonb;
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Tester not allowed';end if;
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Invalid request';end if;
 trade_name:=p_data->>'trade';
 if trade_name is null or trade_name not in ('Rohbau','Trockenbau','Malerarbeiten','Fliesen & Boden','Elektro','Sanitär & Heizung','Klima & Lüftung','Tiefbau & Glasfaser','Photovoltaik','Dach & Fassade','Gerüstbau','Gebäudereinigung','Hausmeisterservice','Leckageortung & Trocknung','Sanierung','Abbruch & Entsorgung','Garten & Landschaft','Sonstige') or coalesce(p_data->>'zip','') !~ '^[0-9]{5}$' then raise exception 'Invalid trade or postcode';end if;
 if p_data->>'kind' not in ('request','sos') or coalesce(length(btrim(p_data->>'name')),0) not between 1 and 120 or coalesce(length(btrim(p_data->>'title')),0) not between 1 and 120 or coalesce(length(btrim(p_data->>'description')),0) not between 1 and 1600 then raise exception 'Invalid fields';end if;
 phone:=nullif(btrim(p_data->>'phone'),'');
 if phone is not null and (length(phone)>40 or phone !~ '^[0-9+() /.-]{3,40}$') then raise exception 'Invalid phone';end if;
 if p_data->>'kind'='sos' and (phone is null or coalesce(p_data->>'urgency','') not in ('Heute','Innerhalb von 24 Stunden','Innerhalb von 48 Stunden','Innerhalb einer Woche')) then raise exception 'Invalid SOS fields';end if;
 budget:=(p_data->>'budget_cents')::bigint;
 if budget is not null and budget not between 1 and 10000000000 then raise exception 'Invalid budget';end if;
 sector_name:=case trade_name when 'Gebäudereinigung' then 'cleaning' when 'Hausmeisterservice' then 'services' when 'Garten & Landschaft' then 'garden' when 'Sonstige' then 'other' else 'construction' end;
 description:='Gewerk: '||trade_name||E'\n'||(p_data->>'description');
 result:=public.gw_v3_premium_request(p_actor,p_data->>'kind',p_data->>'title',sector_name,'PLZ '||(p_data->>'zip'),description,budget,p_data->>'name',p_email);
 jid:=(result->>'id')::uuid;
 update request_contacts set contact_phone=phone where job_id=jid;
 insert into test_request_details(job_id,actor,trade,postal_code,customer_type,requested_start,urgency,latest_start_local) values(jid,p_actor,trade_name,p_data->>'zip',left(coalesce(p_data->>'customer_type',''),80),left(coalesce(p_data->>'start',''),80),left(coalesce(p_data->>'urgency',''),80),left(coalesce(p_data->>'deadline',''),40));
 return jsonb_build_object('id',jid);
end $$;
revoke all on function public.gw_v35_test_request(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.gw_v35_test_request(uuid,text,jsonb) to service_role;
create function public.gw_v35_track_request(p_actor uuid,p_id uuid) returns jsonb language plpgsql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Tester not allowed';end if;
 return coalesce((select jsonb_build_object('status',j.status) from test_request_details d join jobs j on j.id=d.job_id where d.job_id=p_id and (d.actor=p_actor or exists(select 1 from owner_identity where user_id=p_actor))),'{}');
end $$;
revoke all on function public.gw_v35_track_request(uuid,uuid) from public,anon,authenticated;
grant execute on function public.gw_v35_track_request(uuid,uuid) to service_role;
create function public.gw_v35_owner_request_details(p_actor uuid) returns jsonb language plpgsql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
begin
 perform require_owner(p_actor);
 return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select d.job_id,d.trade,d.postal_code,d.customer_type,d.requested_start,d.urgency,d.latest_start_local,c.contact_phone from test_request_details d join request_contacts c on c.job_id=d.job_id order by d.created_at desc limit 200)x);
end $$;
revoke all on function public.gw_v35_owner_request_details(uuid) from public,anon,authenticated;
grant execute on function public.gw_v35_owner_request_details(uuid) to service_role;
