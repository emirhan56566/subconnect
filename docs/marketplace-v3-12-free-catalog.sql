-- Staging-only: retire the public catalog subscription without deleting historical records.
CREATE OR REPLACE FUNCTION public.gw_v32_catalog(p_actor uuid, p_page integer, p_filters jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare page_no integer := greatest(1,least(coalesce(p_page,1),10000)); result jsonb;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) or not coalesce(valid_filters(p_filters),false) then raise exception 'Invalid catalog request';end if;
 -- Filter the entire eligible public catalog, then paginate; never include private mediation jobs.
 with matched as materialized (
  select j.id,j.title,j.sector,j.region,j.public_description as description,j.deadline,j.source_url,j.cpv_codes,j.country_codes,j.performance_city as city,j.location_quality,s.name as source,j.published_at
  from jobs j join sources s on s.id=j.source_id
  where j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission and catalog_matches(j,p_filters)
 ), paged as (
  select * from matched order by published_at desc nulls last,id limit 50 offset (page_no-1)*50
 )
 select jsonb_build_object('items',coalesce((select jsonb_agg(to_jsonb(p)-'published_at' order by p.published_at desc nulls last,p.id) from paged p),'[]'::jsonb),
 'total',(select count(*) from matched),'locked',0,'access','free','page',page_no,'page_size',50) into result;
 return result;
end $function$;

CREATE OR REPLACE FUNCTION public.gw_v3_catalog(p_actor uuid DEFAULT NULL::uuid, p_page integer DEFAULT 1, p_query text DEFAULT ''::text, p_sector text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
 select public.gw_v32_catalog(p_actor,p_page,jsonb_build_object('query',left(coalesce(p_query,''),100),'sector',left(coalesce(p_sector,''),100)))
$function$;

CREATE OR REPLACE FUNCTION public.gw_v32_account(p_actor uuid, p_action text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare result jsonb; f jsonb; own boolean; eid uuid;
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Tester not allowed';end if;
 select exists(select 1 from owner_identity where user_id=p_actor) into own;
 if p_action='account' then return jsonb_build_object('catalog_access','free','owner',own);end if;
 if p_action in ('subscribers','grant_test_basic','revoke_test_basic') then raise exception 'Subscription retired';end if;
 if p_action='delete_search' then delete from saved_searches where id=(p_data->>'id')::uuid and user_id=p_actor;return '{"ok":true}';end if;
 if p_action='searches' then select coalesce(jsonb_agg(to_jsonb(x)-'user_id'),'[]') into result from (select * from saved_searches where user_id=p_actor order by created_at desc limit 20)x;return result;end if;
 if p_action='save_search' then
 f:=p_data->'filters';if not coalesce(valid_filters(f),false) then raise exception 'Invalid filters';end if;
 if not exists(select 1 from jsonb_each_text(f) x where x.key in ('sector','query','cpv','country','city','radius') and coalesce(x.value,'')<>'') then raise exception 'At least one filter';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw_search:'||p_actor,0));
 if (select count(*) from saved_searches where user_id=p_actor)>=20 then raise exception 'Search limit';end if;
 insert into saved_searches(user_id,name,filters) values(p_actor,left(p_data->>'name',80),f) returning id into eid;return jsonb_build_object('id',eid);
 end if;
 if p_action='tender_alerts' then
 select coalesce(jsonb_agg(to_jsonb(x)),'[]') into result from (select a.id,a.created_at,a.read_at,j.title,j.region,j.deadline,j.source_url,s.name as source from tender_alerts a join jobs j on j.id=a.job_id join sources s on s.id=j.source_id where a.user_id=p_actor and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission order by a.created_at desc limit 100)x;return result;
 end if;
 if p_action='read_tender_alert' then update tender_alerts set read_at=now() where id=(p_data->>'id')::uuid and user_id=p_actor;return '{"ok":true}';end if;
 raise exception 'Unknown action';
end $function$;

CREATE OR REPLACE FUNCTION public.gw_v34_customer(p_actor uuid, p_action text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare out jsonb; target uuid;
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Tester not allowed';end if;
 if p_action='remove_favorite' then
 delete from favorites where user_id=p_actor and job_id=(p_data->>'id')::uuid;return '{"ok":true}';
 end if;
 if p_action='add_favorite' then
 target:=(p_data->>'id')::uuid;
 if not exists(select 1 from jobs j join sources s on s.id=j.source_id where j.id=target and j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission) then raise exception 'Unavailable';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw_fav:'||p_actor,0));
 if (select count(*) from favorites where user_id=p_actor)>=200 then raise exception 'Favorite limit';end if;
 insert into favorites(user_id,job_id) values(p_actor,target) on conflict do nothing;
 return '{"ok":true}';
 end if;
 if p_action='favorites' then
 select coalesce(jsonb_agg(to_jsonb(x)),'[]') into out from (select j.id,j.title,j.region,j.sector,j.public_description description,j.deadline,j.source_url,j.cpv_codes,s.name source from favorites f join jobs j on j.id=f.job_id join sources s on s.id=j.source_id where f.user_id=p_actor and j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission order by f.created_at desc limit 200)x;
 return out;end if;
 if p_action='alert_count' then return jsonb_build_object('unread',(select count(*) from tender_alerts a join jobs j on j.id=a.job_id join sources s on s.id=j.source_id where a.user_id=p_actor and a.read_at is null and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission));end if;
 raise exception 'Unknown action';
end $function$;

CREATE OR REPLACE FUNCTION public.gw_v34_alert_preferences(p_actor uuid, p_action text, p_data jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Tester not allowed';end if;
 if p_action='set_alert_preferences' then
 if jsonb_typeof(p_data->'email_digest_requested') is distinct from 'boolean' then raise exception 'Invalid preference';end if;
 insert into alert_preferences(user_id,email_digest_requested) values(p_actor,(p_data->>'email_digest_requested')::boolean)
 on conflict(user_id) do update set email_digest_requested=excluded.email_digest_requested,updated_at=now();
 end if;
 if p_action not in ('alert_preferences','set_alert_preferences') then raise exception 'Unknown action';end if;
 return jsonb_build_object('email_digest_requested',coalesce((select email_digest_requested from alert_preferences where user_id=p_actor),false),'email_delivery_enabled',false,'catalog_access','free');
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_v2.generate_tender_alerts()
 RETURNS integer
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare n int;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then return 0;end if;
 insert into tender_alerts(user_id,job_id)
 select distinct a.user_id,j.id from saved_searches a join jobs j on j.kind='information' and j.status='open' and j.deadline>now() and j.published_at>=a.created_at join sources s on s.id=j.source_id
 where a.enabled and public.gw_v2_cloud_allowed(a.user_id) and s.enabled and s.allow_display and not s.allow_commission and catalog_matches(j,a.filters) and not exists(select 1 from tender_alerts old where old.user_id=a.user_id and old.job_id=j.id)
 order by a.user_id,j.id limit 1000 on conflict(user_id,job_id) do nothing;
 get diagnostics n=row_count;return n;
end $function$;

CREATE OR REPLACE FUNCTION public.gw_mail_route(p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare q gewerkora_mail.outbox%rowtype; j gewerkora_v2.jobs%rowtype; buyer uuid; buyer_company uuid; supplier uuid; actor uuid; msgid uuid; tuser uuid; roles jsonb:='[]'; k text;
begin
 select * into q from gewerkora_mail.outbox where id=p_id and state='processing';
 if not found or not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) then return jsonb_build_object('status','blocked');end if;
 if q.job_id is null then
  return jsonb_build_object('status',case when q.event_key like 'routing-smoke-v1/%' then 'fixture' else 'blocked' end);
 end if;
 select * into j from gewerkora_v2.jobs where id=q.job_id;
 if not found then return jsonb_build_object('status','blocked');end if;
 k:=q.event_kind;
 if k in ('internal_sos','internal_request') then
  if (k='internal_sos' and j.kind='sos') or (k='internal_request' and j.kind='request') then
   return jsonb_build_object('status','resolved','targets',jsonb_build_array(jsonb_build_object('role',case when k='internal_sos' then 'team_sos' else 'team_intake' end)));
  end if;
  return jsonb_build_object('status','blocked');
 end if;
 if k in ('invoice_issued','payment_confirmed') then return jsonb_build_object('status','blocked');end if;
 if k in ('customer_message','internal_message','company_message','offer_received','tender_alert') then
  if q.event_key !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then return jsonb_build_object('status','blocked');end if;
  msgid:=q.event_key::uuid;
 end if;
 if k='tender_alert' then
  select a.user_id into tuser from gewerkora_v2.tender_alerts a join gewerkora_v2.alert_preferences p on p.user_id=a.user_id
   where a.id=msgid and a.job_id=j.id and p.email_digest_requested and j.kind='information' and j.status='open' and j.deadline>now()
   and public.gw_v2_cloud_allowed(a.user_id);
  if tuser is not null and public.gw_v2_cloud_allowed(tuser) then
   return jsonb_build_object('status','resolved','targets',jsonb_build_array(jsonb_build_object('role','tender_subscriber','user_id',tuser)));
  end if;return jsonb_build_object('status','blocked');
 end if;
 if k in ('internal_message','company_message') then
  if k='internal_message' and (exists(select 1 from gewerkora_v2.customer_messages m where m.id=msgid and m.job_id=j.id and not m.from_owner)
      or exists(select 1 from gewerkora_v2.messages m where m.id=msgid and m.job_id=j.id and m.recipient_company is null)) then
   return jsonb_build_object('status','resolved','targets',jsonb_build_array(jsonb_build_object('role','team_support')));
  elsif k='company_message' then
   select c.user_id into supplier from gewerkora_v2.messages m join gewerkora_v2.companies c on c.id=m.recipient_company
    where m.id=msgid and m.job_id=j.id and c.review_status='approved' and c.user_id<>m.sender
    and exists(select 1 from gewerkora_v2.owner_identity oi where oi.user_id=m.sender)
    and (c.id=j.company_id or exists(select 1 from gewerkora_v2.offers o where o.job_id=j.id and o.company_id=c.id));
   if supplier is not null and public.gw_v2_cloud_allowed(supplier) then
    return jsonb_build_object('status','resolved','targets',jsonb_build_array(jsonb_build_object('role','supplier','user_id',supplier)));
   end if;
  end if;return jsonb_build_object('status','blocked');
 end if;
 if j.kind not in ('request','sos','direct') then return jsonb_build_object('status','blocked');end if;
 select d.actor into actor from gewerkora_v2.test_request_details d where d.job_id=j.id;
 if j.company_id is not null then
  select c.user_id into buyer_company from gewerkora_v2.companies c where c.id=j.company_id and c.review_status='approved';
  if buyer_company is null or (actor is not null and actor<>buyer_company) then return jsonb_build_object('status','blocked');end if;
  buyer:=buyer_company;
 else buyer:=actor;end if;
 if buyer is null or not public.gw_v2_cloud_allowed(buyer) then return jsonb_build_object('status','blocked');end if;
 if (k='request_received' and j.kind<>'request') or (k='sos_received' and j.kind<>'sos') then return jsonb_build_object('status','blocked');end if;
 if k='customer_message' and not exists(select 1 from gewerkora_v2.customer_messages m where m.id=msgid and m.job_id=j.id and m.from_owner and m.sender<>buyer) then return jsonb_build_object('status','blocked');end if;
 if k='offer_received' and not exists(select 1 from gewerkora_v2.offers o where o.id=msgid and o.job_id=j.id) then return jsonb_build_object('status','blocked');end if;
 if k='case_completed' and not exists(select 1 from gewerkora_v2.case_work w where w.job_id=j.id and w.stage='done') then return jsonb_build_object('status','blocked');end if;
 if k not in ('request_received','sos_received','status_changed','customer_message','offer_received','case_completed','mediation_confirmed') then return jsonb_build_object('status','blocked');end if;
 roles:=jsonb_build_array(jsonb_build_object('role','buyer','user_id',buyer));
 if k='mediation_confirmed' then
  select c.user_id into supplier from gewerkora_v2.awards a join gewerkora_v2.offers o on o.id=a.offer_id and o.job_id=a.job_id join gewerkora_v2.companies c on c.id=o.company_id
  where a.job_id=j.id and a.approved_at is not null and a.buyer_confirmed_at is not null and a.supplier_confirmed_at is not null
   and j.status in ('contracted','paid','released') and c.review_status='approved' and c.user_id<>buyer;
  if supplier is null or not public.gw_v2_cloud_allowed(supplier) then return jsonb_build_object('status','blocked');end if;
  roles:=roles||jsonb_build_array(jsonb_build_object('role','supplier','user_id',supplier));
 end if;
 return jsonb_build_object('status','resolved','targets',roles);
end $function$;

CREATE OR REPLACE FUNCTION public.gw_v34_cockpit(p_actor uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
begin
 perform require_owner(p_actor);
 return jsonb_build_object(
 'catalog',(select count(*) from jobs j join sources s on s.id=j.source_id where j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display),
 'with_cpv',(select count(*) from jobs where kind='information' and status='open' and deadline>now() and cardinality(cpv_codes)>0),
 'with_location',(select count(*) from jobs where kind='information' and status='open' and deadline>now() and lat is not null and lon is not null),
 'centers',(select count(*) from city_centers),
 'pending_premium',(select count(*) from jobs where kind in ('direct','request','sos') and status='pending'),
 'pending_sos',(select count(*) from jobs where kind='sos' and status='pending'),
 'pending_companies',(select count(*) from companies where review_status='pending'),
 'pending_awards',(select count(*) from jobs where kind in ('direct','request','sos') and status='selection'),
 'commission_by_status',(select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select status,currency,count(*) as count,sum(amount_cents) as cents from commissions group by status,currency)x),
 'sources',(select coalesce(jsonb_agg(to_jsonb(x) order by x.name),'[]') from (select s.name,s.enabled,count(j.id) filter(where j.status='open' and j.deadline>now()) as active from sources s left join jobs j on j.source_id=s.id group by s.id,s.name,s.enabled)x),
 'runs',(select coalesce(jsonb_agg(to_jsonb(x) order by x.created_at desc),'[]') from (select source,created_at,outcome,imported from international_runs order by created_at desc limit 15)x),
 'alerts',(select count(*) from tender_alerts),
 'searches',(select count(*) from saved_searches));
end $function$;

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
 -- Access to a test account is independent of historical subscription records.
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

CREATE OR REPLACE FUNCTION public.gw_v3_set_price(p_actor uuid, p_price integer)
 RETURNS jsonb LANGUAGE plpgsql SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
begin
 raise exception 'Subscription retired';
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_v2.basic_active(p_actor uuid) RETURNS boolean LANGUAGE sql STABLE SET search_path TO 'pg_catalog', 'gewerkora_v2' AS $function$ select false $function$;

-- Preserve historical tables and restrict legacy mutation paths. No new public grants.
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON gewerkora_v2.basic_entitlements, gewerkora_v2.catalog_settings FROM PUBLIC, anon, authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.gw_v3_set_price(uuid,integer) FROM PUBLIC, anon, authenticated, service_role;
REVOKE EXECUTE ON FUNCTION gewerkora_v2.basic_active(uuid) FROM PUBLIC, anon, authenticated, service_role;
