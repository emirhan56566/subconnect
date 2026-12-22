-- Non-binding real inquiry intake, separate from the fictional public test route.
-- Activation requires the existing authenticated owner lease and an approved public privacy notice.
create table gewerkora_erp.pilot_intake_releases(
 id bigint generated always as identity primary key,
 enabled boolean not null,
 privacy_notice text not null check(length(btrim(privacy_notice)) between 100 and 12000),
 actor_id uuid not null references auth.users(id),
 created_at timestamptz not null default now()
);
create table gewerkora_erp.pilot_intake_log(
 job_id uuid primary key references gewerkora_v2.jobs(id),
 release_id bigint not null references gewerkora_erp.pilot_intake_releases(id),
 code_hash bytea not null unique,
 payload_hash bytea not null,
 email_hash bytea not null,
 created_at timestamptz not null default now()
);
alter table gewerkora_erp.pilot_intake_releases enable row level security;
alter table gewerkora_erp.pilot_intake_log enable row level security;
revoke all on gewerkora_erp.pilot_intake_releases,gewerkora_erp.pilot_intake_log from public,anon,authenticated,service_role;
create index gw_pilot_intake_time on gewerkora_erp.pilot_intake_log(created_at desc);
create index gw_pilot_intake_email_time on gewerkora_erp.pilot_intake_log(email_hash,created_at desc);
create function gewerkora_erp.pilot_intake_owner_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); r gewerkora_erp.pilot_intake_releases%rowtype;
begin
 select * into r from gewerkora_erp.pilot_intake_releases order by id desc limit 1;
 return jsonb_build_object('enabled',coalesce(r.enabled,false),'revision',coalesce(r.id,0)::text,'privacy_notice',coalesce(r.privacy_notice,''),'inquiries',(select count(*) from gewerkora_erp.pilot_intake_log),'contracts_enabled',false,'invoice_issuance_enabled',false);
end $gw$;
create function gewerkora_erp.pilot_intake_owner_write(p_expected bigint,p_enabled boolean,p_notice text,p_approved boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); r gewerkora_erp.pilot_intake_releases%rowtype; rev bigint;
begin
 perform pg_advisory_xact_lock(hashtextextended('gw-pilot-intake',0));
 select * into r from gewerkora_erp.pilot_intake_releases order by id desc limit 1;
 if coalesce(r.id,0) is distinct from p_expected then raise exception 'Release changed' using errcode='40001';end if;
 if p_enabled is null or p_approved is distinct from true or length(btrim(coalesce(p_notice,''))) not between 100 and 12000 then raise exception 'Explicit approved privacy notice required';end if;
 if p_enabled and not exists(select 1 from gewerkora_v2.settings s cross join gewerkora_billing.compliance_profile c cross join gewerkora_billing.issuer_profile i where s.singleton and s.staging_enabled and c.singleton and c.trade_registered and not c.legal_release_enabled and i.singleton and not i.issuance_enabled and length(btrim(coalesce(i.legal_name,'')))>0 and length(btrim(coalesce(i.street_address,'')))>0 and length(btrim(coalesce(i.city,'')))>0 and length(btrim(coalesce(i.billing_email,'')))>0) then raise exception 'Business profile and intake safeguards required';end if;
 insert into gewerkora_erp.pilot_intake_releases(enabled,privacy_notice,actor_id) values(p_enabled,btrim(p_notice),auth.uid()) returning id into rev;
 insert into gewerkora_v2.audit_log(actor,action,entity_id) values(auth.uid(),case when p_enabled then 'erp.pilot_intake.enabled' else 'erp.pilot_intake.disabled' end,auth.uid());
 return jsonb_build_object('recorded',true,'enabled',p_enabled,'revision',rev::text);
end $gw$;
revoke all on function gewerkora_erp.pilot_intake_owner_read(),gewerkora_erp.pilot_intake_owner_write(bigint,boolean,text,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.pilot_intake_owner_read(),gewerkora_erp.pilot_intake_owner_write(bigint,boolean,text,boolean) to authenticated;
create function public.gw_erp_pilot_intake_owner_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.pilot_intake_owner_read() $gw$;
create function public.gw_erp_pilot_intake_owner_write(p_expected bigint,p_enabled boolean,p_notice text,p_approved boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.pilot_intake_owner_write(p_expected,p_enabled,p_notice,p_approved) $gw$;
revoke all on function public.gw_erp_pilot_intake_owner_read(),public.gw_erp_pilot_intake_owner_write(bigint,boolean,text,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_pilot_intake_owner_read(),public.gw_erp_pilot_intake_owner_write(bigint,boolean,text,boolean) to authenticated;

create function gewerkora_erp.pilot_intake_public(p_action text,p_data jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare r gewerkora_erp.pilot_intake_releases%rowtype; old gewerkora_erp.pilot_intake_log%rowtype; a uuid; j uuid; code text; h bytea; ph bytea; eh bytea; em text; result jsonb;
begin
 if current_setting('role',true) is distinct from 'service_role' then raise exception 'Service only' using errcode='42501';end if;
 select * into r from gewerkora_erp.pilot_intake_releases order by id desc limit 1;
 if p_action='status' then return jsonb_build_object('enabled',coalesce(r.enabled,false),'revision',coalesce(r.id,0)::text,'privacy_notice',case when r.enabled then r.privacy_notice else '' end,'nonbinding',true);end if;
 if p_action<>'submit' or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>10000 or exists(select 1 from jsonb_object_keys(p_data) k where k not in ('privacy_ack','release_revision','code','kind','trade','zip','title','customer_type','start','urgency','deadline','description','budget_cents','name','email','phone','website_hp')) then raise exception 'Invalid inquiry';end if;
 if p_data->'privacy_ack' is distinct from 'true'::jsonb or coalesce(p_data->>'website_hp','')<>'' then raise exception 'Invalid inquiry';end if;
 code:=coalesce(p_data->>'code','');em:=lower(btrim(coalesce(p_data->>'email','')));
 if code !~ '^[a-f0-9]{64}$' or em !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' or length(em)>254 or em ~ '\.invalid$' then raise exception 'Invalid contact';end if;
 h:=sha256(convert_to(code,'UTF8'));ph:=sha256(convert_to((p_data-'code')::text,'UTF8'));eh:=sha256(convert_to(em,'UTF8'));
 perform pg_advisory_xact_lock(hashtextextended('gw-pilot-intake',0));
 select * into old from gewerkora_erp.pilot_intake_log where code_hash=h;
 if found then
  if old.payload_hash is distinct from ph or not exists(select 1 from gewerkora_v2.guest_test_codes where code_hash=h and job_id=old.job_id and revoked_at is null and expires_at>now()) then raise exception 'Tracking key conflict';end if;
  return jsonb_build_object('id',old.job_id,'guest',true,'pilot',true,'replayed',true);
 end if;
 select * into r from gewerkora_erp.pilot_intake_releases order by id desc limit 1;
 if r.enabled is distinct from true or r.id::text is distinct from p_data->>'release_revision' or not exists(select 1 from gewerkora_v2.settings s cross join gewerkora_billing.compliance_profile c cross join gewerkora_billing.issuer_profile i where s.singleton and s.staging_enabled and c.singleton and not c.legal_release_enabled and i.singleton and not i.issuance_enabled) then raise exception 'Intake unavailable or notice changed';end if;
 if (select count(*) from gewerkora_erp.pilot_intake_log where created_at>now()-interval '24 hours')>=100 or (select count(*) from gewerkora_erp.pilot_intake_log where email_hash=eh and created_at>now()-interval '24 hours')>=5 then raise exception 'Inquiry rate limit';end if;
 select o.user_id into strict a from gewerkora_v2.owner_identity o join auth.users u on u.id=o.user_id where o.singleton and u.email_confirmed_at is not null and u.deleted_at is null and not coalesce(u.is_anonymous,false) and (u.banned_until is null or u.banned_until<=now());
 insert into gewerkora_v2.guest_test_codes(code_hash,purpose,created_by) values(h,'request',a);
 result:=public.gw_v311_intake(null,'submit_guest',(p_data-'privacy_ack'-'release_revision'-'website_hp')||jsonb_build_object('email',em));
 j:=(result->>'id')::uuid;
 if j is null or not exists(select 1 from gewerkora_v2.jobs where id=j and status='pending' and published_at is null and published_by is null) then raise exception 'Private pending inquiry expected';end if;
 insert into gewerkora_erp.pilot_intake_log(job_id,release_id,code_hash,payload_hash,email_hash) values(j,r.id,h,ph,eh);
 insert into gewerkora_v2.case_notes(job_id,body,actor) values(j,'Echte unverbindliche Anfrage im Pilotbetrieb. Nur interne Bearbeitung; keine Veröffentlichung, kein Vertragsabschluss oder Rechnungsversand.',a);
 return jsonb_build_object('id',j,'guest',true,'pilot',true);
end $gw$;
revoke all on function gewerkora_erp.pilot_intake_public(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.pilot_intake_public(text,jsonb) to service_role;
create function public.gw_pilot_intake_public(p_action text,p_data jsonb default '{}'::jsonb) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.pilot_intake_public(p_action,p_data) $gw$;
revoke all on function public.gw_pilot_intake_public(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_pilot_intake_public(text,jsonb) to service_role;

-- Real pilot inquiries are never offered on the test marketplace or turned into test invoices.
create function gewerkora_erp.guard_pilot_job() returns trigger language plpgsql security definer set search_path=pg_catalog as $gw$
begin
 if exists(select 1 from gewerkora_erp.pilot_intake_log where job_id=new.id) and (new.status not in ('pending','rejected') or new.published_at is not null or new.published_by is not null or new.company_id is not null) then raise exception 'Pilot inquiry is internal only' using errcode='23514';end if;
 return new;
end $gw$;
revoke all on function gewerkora_erp.guard_pilot_job() from public,anon,authenticated,service_role;
create trigger gw_pilot_job_private before update on gewerkora_v2.jobs for each row execute function gewerkora_erp.guard_pilot_job();
create function gewerkora_erp.guard_pilot_test_invoice() returns trigger language plpgsql security definer set search_path=pg_catalog as $gw$
begin
 if exists(select 1 from gewerkora_erp.pilot_intake_log where job_id=new.job_id) then raise exception 'Real inquiry cannot receive a fictional invoice' using errcode='23514';end if;
 return new;
end $gw$;
revoke all on function gewerkora_erp.guard_pilot_test_invoice() from public,anon,authenticated,service_role;
create trigger gw_pilot_no_test_invoice before insert on gewerkora_erp.case_invoices for each row execute function gewerkora_erp.guard_pilot_test_invoice();
