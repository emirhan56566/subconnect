-- Internal data-subject request register. No public submissions or automatic disclosure.
create table gewerkora_privacy.rights_versions(
 id bigint generated always as identity primary key,
 request_id uuid not null,
 request_kind text not null check(request_kind in ('access','rectification','erasure','restriction','portability','objection','withdrawal')),
 source text not null check(source in ('zoho','contact','other')),
 reference text not null check(length(btrim(reference)) between 1 and 120),
 job_id uuid,
 received_on date not null,
 identity_state text not null check(identity_state in ('pending','verified','not_required','unresolved')),
 status text not null check(status in ('open','review','resolved')),
 retention_state text not null check(retention_state in ('pending','no_hold','hold','not_applicable')),
 external_state text not null check(external_state in ('pending','checked','not_applicable')),
 extension_reason text check(extension_reason in ('complexity','volume')),
 extension_notice_on date,
 response_on date,
 outcome text check(outcome in ('fulfilled','partial','refused','withdrawn')),
 actor_id uuid not null references auth.users(id),
 created_at timestamptz not null default now(),
 check((extension_reason is null)=(extension_notice_on is null)),
 check((status='resolved')=(response_on is not null and outcome is not null)),
 check(status='resolved' or (response_on is null and outcome is null))
);
create index gw_rights_latest on gewerkora_privacy.rights_versions(request_id,id desc);
alter table gewerkora_privacy.rights_versions enable row level security;
revoke all on gewerkora_privacy.rights_versions from public,anon,authenticated,service_role;
create trigger gw_rights_immutable before update or delete on gewerkora_privacy.rights_versions for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_privacy.rights_deadline(p_received date,p_extended boolean) returns date
language sql immutable set search_path=pg_catalog as $gw$
select (p_received+case when p_extended then interval '3 months' else interval '1 month' end)::date
$gw$;
revoke all on function gewerkora_privacy.rights_deadline(date,boolean) from public,anon,authenticated,service_role;
create function gewerkora_privacy.rights_record(p_id uuid,p_expected bigint,p_data jsonb,p_actor uuid) returns jsonb
language plpgsql set search_path=pg_catalog as $gw$
declare r gewerkora_privacy.rights_versions%rowtype; n gewerkora_privacy.rights_versions%rowtype; today date:=(now() at time zone 'Europe/Berlin')::date; rev bigint;
begin
 if p_actor is null or p_id is null or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>4000 then raise exception 'Invalid request';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-rights:'||p_id,0));
 select * into r from gewerkora_privacy.rights_versions where request_id=p_id order by id desc limit 1;
 if coalesce(r.id,0) is distinct from p_expected then raise exception 'Request changed' using errcode='40001';end if;
 if r.status='resolved' then raise exception 'Closed request; record new follow-up separately';end if;
 if r.id is null then
  n.request_kind:=p_data->>'kind';n.source:=p_data->>'source';n.reference:=btrim(p_data->>'reference');n.received_on:=(p_data->>'received_on')::date;n.job_id:=nullif(p_data->>'job_id','')::uuid;
  if n.received_on is null or n.received_on>today or n.received_on<today-interval '10 years' then raise exception 'Invalid receipt date';end if;
  if n.job_id is not null and not exists(select 1 from gewerkora_v2.jobs j where j.id=n.job_id and j.kind in ('request','sos','direct')) then raise exception 'Unknown case';end if;
  n.identity_state:='pending';n.status:='open';n.retention_state:='pending';n.external_state:='pending';
 else
  n:=r;n.identity_state:=p_data->>'identity_state';n.status:=p_data->>'status';n.retention_state:=p_data->>'retention_state';n.external_state:=p_data->>'external_state';
  if n.status not in ('review','resolved') or n.status is null then raise exception 'Invalid status';end if;
  if p_data->>'extension_reason' is not null and p_data->>'extension_reason'<>'' then
   if r.extension_reason is not null then
    if r.extension_reason is distinct from p_data->>'extension_reason' or r.extension_notice_on is distinct from (p_data->>'extension_notice_on')::date then raise exception 'Extension already recorded';end if;
   else
    n.extension_reason:=p_data->>'extension_reason';n.extension_notice_on:=(p_data->>'extension_notice_on')::date;
    if n.extension_notice_on is null or n.extension_notice_on<n.received_on or n.extension_notice_on>today or n.extension_notice_on>gewerkora_privacy.rights_deadline(n.received_on,false) or p_data->'notice_confirmed' is distinct from 'true'::jsonb then raise exception 'Timely extension notice required';end if;
   end if;
  end if;
  if n.status='resolved' then
   n.response_on:=(p_data->>'response_on')::date;n.outcome:=p_data->>'outcome';
   if n.response_on is null or n.response_on<n.received_on or n.response_on>today or n.outcome is null or p_data->'response_confirmed' is distinct from 'true'::jsonb or n.identity_state='pending' or n.retention_state='pending' or n.external_state='pending' then raise exception 'Complete actual review and response before closing';end if;
   if n.outcome in ('fulfilled','partial') and n.identity_state not in ('verified','not_required') then raise exception 'Identity review required';end if;
  end if;
 end if;
 insert into gewerkora_privacy.rights_versions(request_id,request_kind,source,reference,job_id,received_on,identity_state,status,retention_state,external_state,extension_reason,extension_notice_on,response_on,outcome,actor_id)
 values(p_id,n.request_kind,n.source,n.reference,n.job_id,n.received_on,n.identity_state,n.status,n.retention_state,n.external_state,n.extension_reason,n.extension_notice_on,n.response_on,n.outcome,p_actor) returning id into rev;
 return jsonb_build_object('recorded',true,'request_id',p_id,'revision',rev::text,'external_action',false);
end $gw$;
revoke all on function gewerkora_privacy.rights_record(uuid,bigint,jsonb,uuid) from public,anon,authenticated,service_role;
create function gewerkora_privacy.rights_write(p_id uuid,p_expected bigint,p_data jsonb,p_confirm boolean) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 if p_confirm is distinct from true then raise exception 'Confirmation required';end if;
 return gewerkora_privacy.rights_record(p_id,p_expected,p_data,auth.uid());
end $gw$;
create function gewerkora_privacy.rights_read() returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 return (with latest as materialized(select distinct on(request_id) * from gewerkora_privacy.rights_versions order by request_id,id desc),
 rows as materialized(select *,gewerkora_privacy.rights_deadline(received_on,extension_reason is not null) due_on from latest)
 select jsonb_build_object('scope','internal_register','total',count(*),'open',count(*) filter(where status<>'resolved'),'due',count(*) filter(where status<>'resolved' and due_on<=(now() at time zone 'Europe/Berlin')::date),'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by (x.status='resolved'),x.due_on,x.request_id),'[]'::jsonb) from (select request_id,id::text revision,request_kind,source,reference,job_id,received_on,identity_state,status,retention_state,external_state,extension_reason,extension_notice_on,response_on,outcome,due_on from rows order by (status='resolved'),due_on,request_id limit 100)x)) from rows);
end $gw$;
-- A narrow, count-only case inventory; deliberately excludes content, credentials and unrelated records.
create function gewerkora_privacy.case_inventory(p_job uuid) returns jsonb
language sql stable set search_path=pg_catalog as $gw$
select jsonb_build_object(
 'case_exists',exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')),
 'contact',(select count(*) from gewerkora_v2.request_contacts where job_id=p_job)+(select count(*) from gewerkora_admin_security.case_contact_history where job_id=p_job),
 'messages',(select count(*) from gewerkora_v2.customer_messages where job_id=p_job)+(select count(*) from gewerkora_v2.messages where job_id=p_job)+(select count(*) from gewerkora_v2.case_notes where job_id=p_job),
 'tasks',(select count(*) from gewerkora_v2.case_tasks where job_id=p_job),
 'documents',(select count(*) from gewerkora_erp.documents where job_id=p_job),
 'finance',(select count(*) from gewerkora_erp.fee_plans where job_id=p_job)+(select count(*) from gewerkora_erp.case_invoices where job_id=p_job)+(select count(*) from gewerkora_billing.fee_drafts where job_id=p_job)+(select count(*) from gewerkora_v2.commissions where job_id=p_job),
 'offers_awards',(select count(*) from gewerkora_v2.offers where job_id=p_job)+(select count(*) from gewerkora_v2.awards where job_id=p_job),
 'mail',(select count(*) from gewerkora_mail.outbox where job_id=p_job),
 'support',(select count(*) from gewerkora_erp.support_tickets where job_id=p_job),
 'codes',(select count(*) from gewerkora_v2.guest_test_codes where job_id=p_job)+(select count(*) from gewerkora_erp.pilot_intake_log where job_id=p_job)+(select count(*) from gewerkora_erp.public_test_intake_log where job_id=p_job),
 'audit',(select count(*) from gewerkora_v2.audit_log where entity_id=p_job)+(select count(*) from gewerkora_erp.workspace_events where entity_id=p_job)+(select count(*) from gewerkora_admin_security.approval_intents where target_id=p_job)+(select count(*) from gewerkora_admin_security.approval_events where target_id=p_job),
 'external_review_required',true,'complete_inventory',false)
$gw$;
revoke all on function gewerkora_privacy.case_inventory(uuid) from public,anon,authenticated,service_role;
create function gewerkora_privacy.case_inventory_read(p_job uuid) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); r jsonb;
begin
 r:=gewerkora_privacy.case_inventory(p_job);
 if r->'case_exists' is distinct from 'true'::jsonb then raise exception 'Unknown case';end if;
 return r;
end $gw$;
revoke all on function gewerkora_privacy.rights_read(),gewerkora_privacy.rights_write(uuid,bigint,jsonb,boolean),gewerkora_privacy.case_inventory_read(uuid) from public,anon,authenticated,service_role;
grant execute on function gewerkora_privacy.rights_read(),gewerkora_privacy.rights_write(uuid,bigint,jsonb,boolean),gewerkora_privacy.case_inventory_read(uuid) to authenticated;
create function public.gw_privacy_rights_read() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_privacy.rights_read() $gw$;
create function public.gw_privacy_rights_write(p_id uuid,p_expected bigint,p_data jsonb,p_confirm boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_privacy.rights_write(p_id,p_expected,p_data,p_confirm) $gw$;
create function public.gw_privacy_case_inventory(p_job uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_privacy.case_inventory_read(p_job) $gw$;
revoke all on function public.gw_privacy_rights_read(),public.gw_privacy_rights_write(uuid,bigint,jsonb,boolean),public.gw_privacy_case_inventory(uuid) from public,anon,authenticated,service_role;
grant execute on function public.gw_privacy_rights_read(),public.gw_privacy_rights_write(uuid,bigint,jsonb,boolean),public.gw_privacy_case_inventory(uuid) to authenticated;
