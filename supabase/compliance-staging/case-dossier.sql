-- Case-specific dossier. Read-only financial facts; internal contact annotations never change verified account or mail recipient.
create table gewerkora_admin_security.case_contact_history(
 id bigint generated always as identity primary key,
 job_id uuid not null references gewerkora_v2.jobs(id),
 actor_id uuid not null references auth.users(id),
 name text not null check(length(name)<=160), company text not null check(length(company)<=160),
 address text not null check(length(address)<=500), phone text not null check(length(phone)<=80), email text not null check(length(email)<=254),
 note text not null check(length(btrim(note)) between 3 and 1000), recorded_at timestamptz not null default now()
);
create index case_contact_history_latest on gewerkora_admin_security.case_contact_history(job_id,id desc);
alter table gewerkora_admin_security.case_contact_history enable row level security;
revoke all on gewerkora_admin_security.case_contact_history from public,anon,authenticated,service_role;
revoke all on sequence gewerkora_admin_security.case_contact_history_id_seq from public,anon,authenticated,service_role;
create trigger immutable_case_contact before update or delete on gewerkora_admin_security.case_contact_history for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_admin_security.case_dossier(p_job uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session(); j gewerkora_v2.jobs%rowtype;
begin
 select * into j from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct');
 if not found then raise exception 'Unknown mediation case' using errcode='42501';end if;
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 return jsonb_build_object('locked',false,'test_only',true,'job_id',j.id,'created_at',j.created_at,'job_status',j.status,
 'request',(select to_jsonb(x) from (select customer_type,postal_code,trade,requested_start,urgency,latest_start_local from gewerkora_v2.test_request_details where job_id=j.id)x),
 'customer_company',(select jsonb_build_object('name',c.name,'sector',c.sector,'region',c.region,'review_status',c.review_status) from gewerkora_v2.companies c where c.id=j.company_id),
 'contact_annotation',(select to_jsonb(x) from (select id::text as revision,name,company,address,phone,email,note,recorded_at from gewerkora_admin_security.case_contact_history where job_id=j.id order by id desc limit 1)x),
 'offers',(select coalesce(jsonb_agg(to_jsonb(x)),'[]'::jsonb) from (select o.id,c.name,c.region,c.sector,c.review_status,cc.email,cc.phone,o.amount_cents::text as amount_cents,o.description,o.fee_cents::text as fee_cents,o.terms_version,o.terms_accepted_at,(a.offer_id=o.id) as selected from gewerkora_v2.offers o join gewerkora_v2.companies c on c.id=o.company_id left join gewerkora_v2.company_contacts cc on cc.company_id=c.id left join gewerkora_v2.awards a on a.job_id=o.job_id where o.job_id=j.id order by o.id limit 100)x),
 'award',(select jsonb_build_object('approved_at',a.approved_at,'buyer_confirmed_at',a.buyer_confirmed_at,'supplier_confirmed_at',a.supplier_confirmed_at,'released_at',a.released_at,'supplier',c.name) from gewerkora_v2.awards a join gewerkora_v2.offers o on o.id=a.offer_id join gewerkora_v2.companies c on c.id=o.company_id where a.job_id=j.id),
 'commission',(select jsonb_build_object('amount_cents',c.amount_cents::text,'currency',c.currency,'status',c.status,'paid_at',c.paid_at,'provider_refs_present',c.payment_provider_ref is not null and c.verified_event_ref is not null,'debtor',co.name) from gewerkora_v2.commissions c left join gewerkora_v2.companies co on co.id=c.debtor_company_id where c.job_id=j.id),
 'fee_draft',(select jsonb_build_object('gross_cents',f.fee_amount_cents::text,'net_cents',f.net_amount_cents::text,'vat_cents',f.vat_amount_cents::text,'state',f.state,'currency',f.currency,'debtor',c.name) from gewerkora_billing.fee_drafts f left join gewerkora_v2.companies c on c.id=f.debtor_company_id where f.job_id=j.id),
 'invoice_linked',false,'real_issuance_enabled',false,'provider_verified_payment',false);
end $gw$;
create function gewerkora_admin_security.case_contact_add(p_job uuid,p_name text,p_company text,p_address text,p_phone text,p_email text,p_note text,p_expected bigint) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); v bigint; n bigint;
begin
 perform gewerkora_admin_security.require_lease();
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Unknown mediation case' using errcode='42501';end if;
 select max(id) into v from gewerkora_admin_security.case_contact_history where job_id=p_job;
 if coalesce(v,0) is distinct from p_expected then raise exception 'Contact annotation changed; refresh' using errcode='40001';end if;
 if p_email is not null and btrim(p_email)<>'' and btrim(p_email)!~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' then raise exception 'Invalid internal email';end if;
 insert into gewerkora_admin_security.case_contact_history(job_id,actor_id,name,company,address,phone,email,note) values(p_job,auth.uid(),btrim(coalesce(p_name,'')),btrim(coalesce(p_company,'')),btrim(coalesce(p_address,'')),btrim(coalesce(p_phone,'')),btrim(coalesce(p_email,'')),btrim(p_note)) returning id into n;
 return jsonb_build_object('recorded',true,'revision',n::text,'verified_identity_changed',false,'external_action',false);
end $gw$;
revoke all on function gewerkora_admin_security.case_dossier(uuid),gewerkora_admin_security.case_contact_add(uuid,text,text,text,text,text,text,bigint) from public,anon,authenticated,service_role;
grant execute on function gewerkora_admin_security.case_dossier(uuid),gewerkora_admin_security.case_contact_add(uuid,text,text,text,text,text,text,bigint) to authenticated;
create function public.gw_owner_case_dossier(p_job uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.case_dossier(p_job) $gw$;
create function public.gw_owner_case_contact_add(p_job uuid,p_name text,p_company text,p_address text,p_phone text,p_email text,p_note text,p_expected bigint) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.case_contact_add(p_job,p_name,p_company,p_address,p_phone,p_email,p_note,p_expected) $gw$;
revoke all on function public.gw_owner_case_dossier(uuid),public.gw_owner_case_contact_add(uuid,text,text,text,text,text,text,bigint) from public,anon,authenticated,service_role;
grant execute on function public.gw_owner_case_dossier(uuid),public.gw_owner_case_contact_add(uuid,text,text,text,text,text,text,bigint) to authenticated;
