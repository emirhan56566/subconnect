-- Staging-only, scoped partner verification. No change to existing company approvals.
create schema gewerkora_quality;
revoke all on schema gewerkora_quality from public,anon,authenticated,service_role;
create table gewerkora_quality.scopes (
 id uuid primary key default gen_random_uuid(),
 company_id uuid not null references gewerkora_v2.companies(id),
 trade text not null check(length(btrim(trade)) between 1 and 100),
 work_country text not null default 'DE' check(work_country='DE'),
 created_by uuid not null references auth.users(id),
 created_at timestamptz not null default now(),
 unique(company_id,trade,work_country)
);
create table gewerkora_quality.evidence (
 id bigint generated always as identity primary key,
 scope_id uuid not null references gewerkora_quality.scopes(id),
 category text not null check(category in ('identity','business_registration','commercial_register','trade_authorization','qualification','liability_insurance')),
 result text not null check(result in ('requested','verified','insufficient','not_applicable')),
 evidence_ref text not null check(length(btrim(evidence_ref)) between 3 and 300),
 reasoning text not null check(length(btrim(reasoning)) between 10 and 1000),
 valid_until date,
 review_by date,
 checked_by uuid not null references auth.users(id),
 checked_at timestamptz not null default now(),
 check(result<>'not_applicable' or category in ('commercial_register','trade_authorization','qualification')),
 check((result in ('verified','not_applicable') and review_by is not null) or (result in ('requested','insufficient') and review_by is null and valid_until is null)),
 check(result<>'verified' or category<>'liability_insurance' or valid_until is not null),
 check(valid_until is null or review_by is null or review_by<=valid_until)
);
create index evidence_latest_idx on gewerkora_quality.evidence(scope_id,category,id desc);
create table gewerkora_quality.decisions (
 id bigint generated always as identity primary key,
 scope_id uuid not null references gewerkora_quality.scopes(id),
 decision text not null check(decision in ('cleared','suspended')),
 evidence_cutoff bigint not null check(evidence_cutoff>=0),
 reason text not null check(length(btrim(reason)) between 10 and 1000),
 decided_by uuid not null references auth.users(id),
 decided_at timestamptz not null default now()
);
create index quality_decision_latest_idx on gewerkora_quality.decisions(scope_id,id desc);
alter table gewerkora_quality.scopes enable row level security;
alter table gewerkora_quality.evidence enable row level security;
alter table gewerkora_quality.decisions enable row level security;
revoke all on all tables in schema gewerkora_quality from public,anon,authenticated,service_role;
revoke all on all sequences in schema gewerkora_quality from public,anon,authenticated,service_role;
create function gewerkora_quality.immutable_history() returns trigger language plpgsql security invoker set search_path=pg_catalog as $$
begin raise exception 'Quality history is append-only';end $$;
create trigger immutable_scopes before update or delete on gewerkora_quality.scopes for each row execute function gewerkora_quality.immutable_history();
create trigger immutable_evidence before update or delete on gewerkora_quality.evidence for each row execute function gewerkora_quality.immutable_history();
create trigger immutable_decisions before update or delete on gewerkora_quality.decisions for each row execute function gewerkora_quality.immutable_history();
create function gewerkora_quality.require_staging_owner(p_actor uuid) returns void language plpgsql security invoker set search_path=pg_catalog as $$
begin
 perform gewerkora_v2.require_owner(p_actor);
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) or not exists(select 1 from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled) then raise exception 'Staging quality gate closed';end if;
end $$;
create function gewerkora_quality.open_scope(p_actor uuid,p_company uuid,p_trade text,p_country text) returns uuid language plpgsql security invoker set search_path=pg_catalog as $$
declare v_id uuid;
begin
 perform gewerkora_quality.require_staging_owner(p_actor);
 if p_country is distinct from 'DE' then raise exception 'Country-specific review not configured';end if;
 insert into gewerkora_quality.scopes(company_id,trade,work_country,created_by) values(p_company,btrim(p_trade),p_country,p_actor) on conflict(company_id,trade,work_country) do nothing returning id into v_id;
 if v_id is null then select id into strict v_id from gewerkora_quality.scopes where company_id=p_company and trade=btrim(p_trade) and work_country=p_country;end if;
 return v_id;
end $$;
create function gewerkora_quality.record_evidence(p_actor uuid,p_scope uuid,p_category text,p_result text,p_reference text,p_reason text,p_valid_until date,p_review_by date) returns bigint language plpgsql security invoker set search_path=pg_catalog as $$
declare v_id bigint; d date:=(now() at time zone 'Europe/Berlin')::date;
begin
 perform gewerkora_quality.require_staging_owner(p_actor);
 perform 1 from gewerkora_quality.scopes where id=p_scope for update;
 if not found then raise exception 'Unknown scope';end if;
 if p_result in ('verified','not_applicable') and (p_review_by is null or p_review_by<d or p_review_by>d+365 or (p_valid_until is not null and p_valid_until<d)) then raise exception 'Invalid review or validity date';end if;
 insert into gewerkora_quality.evidence(scope_id,category,result,evidence_ref,reasoning,valid_until,review_by,checked_by) values(p_scope,p_category,p_result,p_reference,p_reason,p_valid_until,p_review_by,p_actor) returning id into v_id;
 return v_id;
end $$;
create function gewerkora_quality.assess(p_actor uuid,p_scope uuid,p_as_of date default null) returns jsonb language plpgsql stable security invoker set search_path=pg_catalog as $$
declare d date:=coalesce(p_as_of,(now() at time zone 'Europe/Berlin')::date); missing text[]; cutoff bigint; expiry date; dec gewerkora_quality.decisions%rowtype; c_status text; v_status text;
begin
 perform gewerkora_quality.require_staging_owner(p_actor);
 select c.review_status into strict c_status from gewerkora_quality.scopes s join gewerkora_v2.companies c on c.id=s.company_id where s.id=p_scope;
 with latest as (select distinct on(category) * from gewerkora_quality.evidence where scope_id=p_scope order by category,id desc), required(category) as (values('identity'),('business_registration'),('commercial_register'),('trade_authorization'),('qualification'),('liability_insurance'))
 select coalesce(array_agg(r.category order by r.category) filter(where l.id is null or l.result not in ('verified','not_applicable') or l.review_by<d or (l.valid_until is not null and l.valid_until<d)),array[]::text[]),coalesce(max(l.id),0),min(l.review_by) into missing,cutoff,expiry from required r left join latest l using(category);
 select * into dec from gewerkora_quality.decisions where scope_id=p_scope order by id desc limit 1;
 v_status:=case when c_status in ('suspended','rejected') or dec.decision='suspended' then 'suspended' when cardinality(missing)>0 then 'incomplete_or_expired' when dec.decision='cleared' and dec.evidence_cutoff=cutoff and c_status='approved' then 'test_cleared' else 'owner_review_required' end;
 return jsonb_build_object('status',v_status,'missing_or_expired',missing,'evidence_cutoff',cutoff,'next_review_by',expiry,'as_of',d,'company_status',c_status,'production_eligible',false);
end $$;
create function gewerkora_quality.decide(p_actor uuid,p_scope uuid,p_decision text,p_reason text) returns bigint language plpgsql security invoker set search_path=pg_catalog as $$
declare a jsonb; v_id bigint;
begin
 perform gewerkora_quality.require_staging_owner(p_actor);
 perform 1 from gewerkora_quality.scopes where id=p_scope for update;
 if not found then raise exception 'Unknown scope';end if;
 a:=gewerkora_quality.assess(p_actor,p_scope);
 if p_decision='cleared' and (jsonb_array_length(a->'missing_or_expired')<>0 or a->>'company_status' is distinct from 'approved') then raise exception 'Required evidence or company approval missing';end if;
 insert into gewerkora_quality.decisions(scope_id,decision,evidence_cutoff,reason,decided_by) values(p_scope,p_decision,(a->>'evidence_cutoff')::bigint,p_reason,p_actor) returning id into v_id;
 return v_id;
end $$;
revoke all on all functions in schema gewerkora_quality from public,anon,authenticated,service_role;
-- Evidence references are internal descriptive references, not file uploads.
-- Actor ID is trusted only inside admin-only tests; future endpoint must derive it
-- from verified owner session and reauthentication, not from caller input.
-- No actual clearance is granted by this migration. No public trust badge.
-- Existing mediation flows are not yet gated by this module.
