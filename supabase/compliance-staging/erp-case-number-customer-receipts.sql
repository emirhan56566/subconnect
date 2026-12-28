CREATE OR REPLACE FUNCTION public.gw_v310_customer(p_actor uuid, p_action text, p_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare own boolean;target uuid;jid uuid;m uuid;q text;pg int;phone text;stage_label text;
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Test access required';end if;
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Invalid data';end if;
 own:=exists(select 1 from owner_identity where user_id=p_actor);
 if p_action='profile' then
 return (select jsonb_build_object('email',u.email,'display_name',coalesce(c.display_name,''),'phone',coalesce(c.phone,'')) from auth.users u left join customer_profiles c on c.user_id=u.id where u.id=p_actor);
 elsif p_action='save_profile' then
 phone:=btrim(coalesce(p_data->>'phone',''));
 if length(phone)>40 or (phone<>'' and phone!~'^[0-9+() /.-]{3,40}$') then raise exception 'Invalid phone';end if;
 insert into customer_profiles(user_id,display_name,phone) values(p_actor,btrim(p_data->>'display_name'),phone) on conflict(user_id) do update set display_name=excluded.display_name,phone=excluded.phone,updated_at=now();
 return '{"ok":true}';
 elsif p_action='my_requests' then
 pg:=greatest(1,least(10000,coalesce((p_data->>'page')::int,1)));
 return (with matched as(select j.id,j.title,j.kind,j.status,j.region,j.created_at,d.trade,d.postal_code,gewerkora_erp.case_number_info(j.id) numbers,(select count(*) from customer_messages m where m.job_id=j.id and m.from_owner and m.read_at is null) unread from test_request_details d join jobs j on j.id=d.job_id where d.actor=p_actor),rows as(select * from matched order by created_at desc,id limit 40 offset (pg-1)*40) select jsonb_build_object('total',(select count(*) from matched),'page',pg,'items',coalesce((select jsonb_agg(to_jsonb(x)) from rows x),'[]')));
 elsif p_action='access_list' then
 perform require_owner(p_actor);
 return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select t.user_id,u.email,p.display_name,c.name company_name,c.review_status,(select count(*) from test_request_details where actor=t.user_id) requests from cloud_testers t join auth.users u on u.id=t.user_id left join customer_profiles p on p.user_id=t.user_id left join companies c on c.user_id=t.user_id order by t.created_at desc limit 200)x);
 elsif p_action in ('enable','disable') then
 perform require_owner(p_actor);
 if p_action='enable' then
 select id into strict target from auth.users where lower(email)=lower(btrim(p_data->>'email')) and email_confirmed_at is not null and not coalesce(is_anonymous,false);
 if exists(select 1 from owner_identity where user_id=target) or exists(select 1 from staff_members where user_id=target) then raise exception 'Separate customer account required';end if;
 perform pg_advisory_xact_lock(hashtext('gw310_test_access'));
 if (select count(*) from cloud_testers)>=200 and not exists(select 1 from cloud_testers where user_id=target) then raise exception 'Test limit';end if;
 insert into cloud_testers(user_id) values(target) on conflict do nothing;
 else
 target:=(p_data->>'user_id')::uuid;
 if exists(select 1 from basic_entitlements where user_id=target and origin='verified_billing') then raise exception 'Billing account protected';end if;
 update basic_entitlements set valid_until=now() where user_id=target and origin='staging_test';
 delete from cloud_testers where user_id=target;
 end if;
 insert into audit_log(actor,action,entity_id) values(p_actor,'customer.'||p_action,target);return '{"ok":true}';
 end if;
 jid:=nullif(p_data->>'job_id','')::uuid;
 if own and p_action='request' and jid is not null and not exists(select 1 from test_request_details where job_id=jid) then return '{"legacy":true}';end if;
 if jid is null or not exists(select 1 from test_request_details d where d.job_id=jid and (own or d.actor=p_actor)) then raise exception 'Request unavailable';end if;
 if p_action='request' then
 update customer_messages set read_at=now() where job_id=jid and from_owner<>own and read_at is null;
 return (select jsonb_build_object('job',jsonb_build_object('id',j.id,'title',j.title,'kind',j.kind,'status',j.status,'region',j.region,'description',j.public_description,'budget_cents',j.budget_cents,'created_at',j.created_at,'trade',d.trade,'postal_code',d.postal_code,'requested_start',d.requested_start,'urgency',d.urgency,'latest_start_local',d.latest_start_local)||gewerkora_erp.case_number_info(j.id),'messages',coalesce((select jsonb_agg(to_jsonb(x)) from (select id,from_owner,body,created_at from customer_messages where job_id=jid order by created_at desc limit 100)x),'[]')) from jobs j join test_request_details d on d.job_id=j.id where j.id=jid);
 elsif p_action='send' then
 if not exists(select 1 from jobs where id=jid and status not in ('rejected','expired','released')) then raise exception 'Request closed';end if;
 if (select count(*) from customer_messages where job_id=jid)>=200 then raise exception 'Message limit';end if;
 insert into customer_messages(job_id,sender,from_owner,body) values(jid,p_actor,own,btrim(p_data->>'body')) returning id into m;
 insert into audit_log(actor,action,entity_id) values(p_actor,'customer.message',jid);return jsonb_build_object('id',m);
 else raise exception 'Unknown customer action';end if;
end $function$;
CREATE OR REPLACE FUNCTION public.gw_v35_track_request(p_actor uuid, p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Tester not allowed';end if;
 return coalesce((select jsonb_build_object('status',j.status)||gewerkora_erp.case_number_info(j.id) from test_request_details d join jobs j on j.id=d.job_id where d.job_id=p_id and (d.actor=p_actor or exists(select 1 from owner_identity where user_id=p_actor))),'{}');
end $function$;
CREATE OR REPLACE FUNCTION public.gw_v35_test_request(p_actor uuid, p_email text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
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
 return gewerkora_erp.numbered_receipt(jsonb_build_object('id',jid));
end $function$;
CREATE OR REPLACE FUNCTION public.gw_v3_premium_request(p_actor uuid, p_kind text, p_title text, p_sector text, p_region text, p_description text, p_budget bigint, p_name text, p_email text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare jid uuid;
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Tester not allowed';end if;
 if not exists(select 1 from auth.users where id=p_actor and email=p_email and email_confirmed_at is not null) then raise exception 'Verified email required';end if;
 jid:=submit_guest(p_kind,p_title,p_sector,p_region,p_description,p_budget,p_name,p_email);
 insert into audit_log(actor,action,entity_id) values(p_actor,'premium.request',jid);
 return gewerkora_erp.numbered_receipt(jsonb_build_object('id',jid));
end $function$;