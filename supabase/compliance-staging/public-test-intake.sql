-- Code-free fictional guest request transport; does not release real customer intake.
create table gewerkora_erp.public_test_intake_log(
 code_hash bytea primary key check(octet_length(code_hash)=32),
 payload_hash bytea not null check(octet_length(payload_hash)=32),
 job_id uuid not null unique references gewerkora_v2.jobs(id),
 created_at timestamptz not null default now()
);
alter table gewerkora_erp.public_test_intake_log enable row level security;
revoke all on gewerkora_erp.public_test_intake_log from public,anon,authenticated,service_role;
create trigger immutable_public_test_intake before update or delete on gewerkora_erp.public_test_intake_log for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_v2.public_test_intake(p_data jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare owner_id uuid; code text; h bytea; ph bytea; old gewerkora_erp.public_test_intake_log%rowtype; j uuid; result jsonb; payload jsonb;
begin
 if current_setting('role',true) is distinct from 'service_role' then raise exception 'Service only' using errcode='42501';end if;
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) or not exists(select 1 from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled) or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test intake unavailable';end if;
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 or p_data->'public_test' is distinct from 'true'::jsonb or exists(select 1 from jsonb_object_keys(p_data) k where k not in ('public_test','code','kind','trade','zip','title','customer_type','start','urgency','deadline','description','budget_cents','name','email','phone')) then raise exception 'Invalid test data';end if;
 if coalesce(p_data->>'name','') !~ '^TEST-[A-Za-z0-9 _.-]{1,114}$' or lower(coalesce(p_data->>'email','')) !~ '^[a-z0-9._+-]{1,64}@example[.]invalid$' or coalesce(p_data->>'phone','') !~ '^(0{6,15})?$' then raise exception 'Fictional contacts required';end if;
 code:=coalesce(p_data->>'code','');
 if code !~ '^[a-f0-9]{64}$' then raise exception 'Invalid test tracking key';end if;
 h:=sha256(convert_to(code,'UTF8'));ph:=sha256(convert_to((p_data-'code')::text,'UTF8'));
 perform pg_advisory_xact_lock(hashtextextended('gw-public-test-intake',0));
 select * into old from gewerkora_erp.public_test_intake_log where code_hash=h;
 if found then
 if old.payload_hash is distinct from ph or not exists(select 1 from gewerkora_v2.guest_test_codes where code_hash=h and job_id=old.job_id and revoked_at is null and expires_at>now()) then raise exception 'Test key conflict';end if;
 return jsonb_build_object('id',old.job_id,'guest',true,'test_only',true,'replayed',true);
 end if;
 if (select count(*) from gewerkora_erp.public_test_intake_log where created_at>now()-interval '24 hours')>=5 then raise exception 'Daily public test quota';end if;
 select o.user_id into strict owner_id from gewerkora_v2.owner_identity o join auth.users u on u.id=o.user_id where o.singleton and u.email_confirmed_at is not null and u.deleted_at is null and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until<=now());
 insert into gewerkora_v2.guest_test_codes(code_hash,purpose,created_by) values(h,'request',owner_id);
 payload:=(p_data-'public_test')||jsonb_build_object('title',left('[TEST] '||coalesce(p_data->>'title',''),120));
 result:=public.gw_v311_intake(null,'submit_guest',payload);
 j:=(result->>'id')::uuid;
 if j is null or not exists(select 1 from gewerkora_v2.jobs where id=j and status='pending' and published_at is null and published_by is null) then raise exception 'Pending request expected';end if;
 insert into gewerkora_erp.public_test_intake_log(code_hash,payload_hash,job_id) values(h,ph,j);
 insert into gewerkora_v2.case_notes(job_id,body,actor) values(j,'Öffentliche fiktive Testanfrage ohne vorher ausgegebenen Gastcode. Keine echte Kundenanfrage.',owner_id);
 return jsonb_build_object('id',j,'guest',true,'test_only',true,'replayed',false);
end $gw$;
revoke all on function gewerkora_v2.public_test_intake(jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_v2.public_test_intake(jsonb) to service_role;
CREATE OR REPLACE FUNCTION public.gw_v311_intake(p_actor uuid, p_action text, p_data jsonb DEFAULT '{}'::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare own boolean; code text; g guest_test_codes%rowtype; j uuid; tr text; sec text; z text; em text; ph text; n text; b text; k text; budget bigint; purpose_name text; target uuid;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then raise exception 'Staging disabled';end if;
 if jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 then raise exception 'Invalid data';end if;
 own:=exists(select 1 from owner_identity where user_id=p_actor);
 if p_action in ('create_code','codes','revoke_code','contacts','close_contact','link_legacy') then
  perform require_owner(p_actor);
  if p_action='link_legacy' then
   j:=(p_data->>'job_id')::uuid;em:=lower(btrim(coalesce(p_data->>'email','')));
   if coalesce(length(btrim(p_data->>'evidence')),0) not between 10 and 500 then raise exception 'Documented ownership check required';end if;
   select u.id into strict target from auth.users u join cloud_testers t on t.user_id=u.id where lower(u.email)=em and u.email_confirmed_at is not null and not coalesce(u.is_anonymous,false);
   if not exists(select 1 from legacy_links l join jobs x on x.id=l.job_id join request_contacts c on c.job_id=x.id where l.job_id=j and l.reviewed_at is not null and x.kind in ('request','sos') and lower(btrim(c.contact_email))=em) then raise exception 'Reviewed legacy request and matching verified email required';end if;
   if exists(select 1 from test_request_details where job_id=j) then raise exception 'Already linked';end if;
   insert into test_request_details(job_id,actor,trade,postal_code) values(j,target,'','');
   insert into case_notes(job_id,body,actor) values(j,'Kontozuordnung geprüft: '||btrim(p_data->>'evidence'),p_actor);
   insert into audit_log(actor,action,entity_id) values(p_actor,'customer.legacy_link_verified',j);
   return '{"ok":true}';
  elsif p_action='create_code' then
   purpose_name:=p_data->>'purpose';
   if purpose_name is null or purpose_name not in ('request','contact') then raise exception 'Invalid purpose';end if;
   perform pg_advisory_xact_lock(hashtext('gw311_codes'));
   if (select count(*) from guest_test_codes where revoked_at is null and expires_at>now() and used_at is null)>=30 then raise exception 'Code limit';end if;
   code:=replace(gen_random_uuid()::text,'-','')||replace(gen_random_uuid()::text,'-','');
   insert into guest_test_codes(code_hash,purpose,created_by) values(sha256(convert_to(code,'UTF8')),purpose_name,p_actor);
   return jsonb_build_object('code',code,'purpose',purpose_name,'valid_days',7);
  elsif p_action='codes' then
   return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select id,purpose,created_at,expires_at,used_at,revoked_at,job_id from guest_test_codes order by created_at desc limit 100)x);
  elsif p_action='revoke_code' then
   update guest_test_codes set revoked_at=now() where id=(p_data->>'id')::uuid and revoked_at is null;return '{"ok":true}';
  elsif p_action='contacts' then
   return (select coalesce(jsonb_agg(to_jsonb(x)),'[]') from (select id,name,email,body,status,created_at from contact_inbox order by (status='done'),created_at desc limit 100)x);
  else
   update contact_inbox set status='done' where id=(p_data->>'id')::uuid;return '{"ok":true}';
  end if;
 end if;
 if p_action is null or p_action not in ('submit_guest','guest_status','contact') then raise exception 'Unknown action';end if;
 if p_action='submit_guest' and p_actor is null and p_data->'public_test'='true'::jsonb then return gewerkora_v2.public_test_intake(p_data);end if;
 if p_action='contact' and p_actor is not null then
  if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Test access required';end if;
  select email into em from auth.users where id=p_actor and email_confirmed_at is not null;
  if em is null then raise exception 'Verified email required';end if;
  if (select count(*) from contact_inbox where sender=p_actor and created_at>now()-interval '1 day')>=10 then raise exception 'Contact limit';end if;
 else
  code:=lower(btrim(coalesce(p_data->>'code','')));
  if code !~ '^[0-9a-f]{64}$' then raise exception 'Invalid or expired test code';end if;
  select * into g from guest_test_codes where code_hash=sha256(convert_to(code,'UTF8')) and revoked_at is null and expires_at>now() for update;
  if not found then raise exception 'Invalid or expired test code';end if;
  if p_action='guest_status' then
   if g.purpose<>'request' or g.used_at is null or g.job_id is null then raise exception 'Invalid or expired test code';end if;
   return (select jsonb_build_object('id',id,'status',status) from jobs where id=g.job_id);
  end if;
  if g.used_at is not null or g.purpose<>(case when p_action='contact' then 'contact' else 'request' end) then raise exception 'Invalid or expired test code';end if;
  em:=btrim(coalesce(p_data->>'email',''));
 end if;
 n:=btrim(coalesce(p_data->>'name',''));b:=btrim(coalesce(p_data->>'description',''));
 if length(n) not between 1 and 120 or length(em) not between 3 and 254 or em !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or length(b) not between 1 and 1600 then raise exception 'Invalid fields';end if;
 if p_action='contact' then
  insert into contact_inbox(sender,name,email,body) values(p_actor,n,em,b) returning id into j;
  if p_actor is null then update guest_test_codes set used_at=now() where id=g.id;end if;
  return jsonb_build_object('id',j,'contact',true);
 end if;
 tr:=p_data->>'trade';z:=p_data->>'zip';k:=p_data->>'kind';
 if not exists(select 1 from research_terms where trade=tr) or coalesce(z,'')!~'^[0-9]{5}$' or k is null or k not in ('request','sos') or coalesce(length(btrim(p_data->>'title')),0) not between 1 and 120 then raise exception 'Invalid request';end if;
 ph:=nullif(btrim(p_data->>'phone'),'');
 if ph is not null and (length(ph)>40 or ph!~'^[0-9+() /.-]{3,40}$') then raise exception 'Invalid phone';end if;
 if k='sos' and (ph is null or coalesce(p_data->>'urgency','') not in ('Heute','Innerhalb von 24 Stunden','Innerhalb von 48 Stunden','Innerhalb einer Woche')) then raise exception 'Invalid SOS';end if;
 budget:=(p_data->>'budget_cents')::bigint;
 select sector into sec from research_terms where trade=tr;
 j:=submit_guest(k,p_data->>'title',sec,'PLZ '||z,'Gewerk: '||tr||E'\n'||b,budget,n,em);
 update request_contacts set contact_phone=ph where job_id=j;
 insert into test_request_details(job_id,actor,trade,postal_code,customer_type,requested_start,urgency,latest_start_local) values(j,null,tr,z,left(coalesce(p_data->>'customer_type',''),80),left(coalesce(p_data->>'start',''),80),left(coalesce(p_data->>'urgency',''),80),left(coalesce(p_data->>'deadline',''),40));
 update guest_test_codes set used_at=now(),job_id=j,expires_at=now()+interval '30 days' where id=g.id;
 return jsonb_build_object('id',j,'guest',true);
end $function$
;
