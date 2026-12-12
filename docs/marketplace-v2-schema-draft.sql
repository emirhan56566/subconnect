-- GEWERKORA V2 / SERVER-ONLY SCHEMA DRAFT
-- NOT A MIGRATION. Do not execute against production until backup, review,
-- staging integration tests, legal launch approval and role mapping are done.
-- The old sc_* schema is not changed. No public API is granted here.
begin;
create schema gewerkora_v2;
revoke all on schema gewerkora_v2 from public, anon, authenticated;

create table gewerkora_v2.owner_identity (
  singleton boolean primary key default true check(singleton),
  user_id uuid unique not null references auth.users(id)
);
-- Populate exactly one reviewed owner UUID via trusted administration.
-- No owner is bootstrapped by registration.

create table gewerkora_v2.companies (
  id uuid primary key default gen_random_uuid(),
  user_id uuid unique not null references auth.users(id),
  name text not null check(length(btrim(name)) between 1 and 150),
  sector text not null check(length(btrim(sector)) between 1 and 100),
  region text not null check(length(btrim(region)) between 1 and 150),
  review_status text not null default 'pending' check(review_status in ('pending','approved','rejected','suspended')),
  reviewed_by uuid references auth.users(id),
  reviewed_at timestamptz,
  created_at timestamptz not null default now()
);
create table gewerkora_v2.company_contacts (
  company_id uuid primary key references gewerkora_v2.companies(id),
  email text not null check(length(email) between 3 and 254),
  phone text check(length(phone)<=80),
  identity_reference text
);
create table gewerkora_v2.sources (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  source_type text not null check(source_type in ('information','partner')),
  enabled boolean not null default false,
  agreement_ref text,
  allow_display boolean not null default false,
  allow_offer_forwarding boolean not null default false,
  allow_commission boolean not null default false,
  check(source_type<>'information' or (not allow_offer_forwarding and not allow_commission)),
  check(not allow_commission or (source_type='partner' and agreement_ref is not null))
);
create table gewerkora_v2.jobs (
  id uuid primary key default gen_random_uuid(),
  kind text not null check(kind in ('request','sos','direct','information','partner')),
  company_id uuid references gewerkora_v2.companies(id),
  source_id uuid references gewerkora_v2.sources(id),
  external_id text,
  source_url text check(source_url is null or source_url like 'https://%'),
  title text not null check(length(btrim(title)) between 1 and 120),
  sector text not null check(length(btrim(sector)) between 1 and 100),
  region text not null check(length(btrim(region)) between 1 and 150),
  public_description text not null check(length(btrim(public_description)) between 1 and 2000),
  budget_cents bigint check(budget_cents between 1 and 10000000000),
  currency text not null default 'EUR' check(currency='EUR'),
  fee_bps integer not null check(fee_bps between 0 and 10000),
  status text not null default 'pending' check(status in ('pending','open','selection','approved','contracted','paid','released','rejected','expired','disputed')),
  published_by uuid references auth.users(id),
  published_at timestamptz,
  deadline timestamptz,
  created_at timestamptz not null default now(),
  unique(source_id,external_id),
  check((kind='information' and fee_bps=0) or (kind<>'information' and fee_bps>0)),
  check((kind in ('information','partner') and source_id is not null and external_id is not null) or (kind in ('request','sos','direct') and source_id is null and external_id is null)),
  check(kind<>'direct' or company_id is not null),
  check(kind<>'direct' or budget_cents is not null)
);
create table gewerkora_v2.request_contacts (
  job_id uuid primary key references gewerkora_v2.jobs(id),
  contact_name text not null check(length(btrim(contact_name)) between 1 and 150),
  contact_email text check(length(contact_email) between 3 and 254),
  contact_phone text check(length(contact_phone) between 5 and 40),
  identity_reference text,
  check(contact_email is not null or contact_phone is not null)
);
create table gewerkora_v2.offers (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references gewerkora_v2.jobs(id),
  company_id uuid not null references gewerkora_v2.companies(id),
  amount_cents bigint not null check(amount_cents between 1 and 10000000000),
  description text not null check(length(btrim(description)) between 1 and 2000),
  fee_bps integer not null check(fee_bps between 1 and 10000),
  fee_cents bigint generated always as (round(amount_cents::numeric*fee_bps/10000)::bigint) stored,
  terms_version text not null check(length(btrim(terms_version)) between 1 and 100),
  terms_accepted_at timestamptz not null default now(),
  unique(job_id,company_id),
  unique(job_id,id)
);
create table gewerkora_v2.awards (
  job_id uuid primary key references gewerkora_v2.jobs(id),
  offer_id uuid unique not null,
  foreign key(job_id,offer_id) references gewerkora_v2.offers(job_id,id),
  selection_actor uuid not null references auth.users(id),
  selection_evidence text not null check(length(btrim(selection_evidence))>0),
  approved_by uuid references auth.users(id),
  approved_at timestamptz,
  buyer_confirmed_at timestamptz,
  buyer_evidence text,
  supplier_confirmed_at timestamptz,
  supplier_evidence text,
  released_by uuid references auth.users(id),
  released_at timestamptz
);
create table gewerkora_v2.commissions (
  id uuid primary key default gen_random_uuid(),
  job_id uuid unique not null references gewerkora_v2.awards(job_id),
  debtor_company_id uuid not null references gewerkora_v2.companies(id),
  amount_cents bigint not null check(amount_cents>=0),
  currency text not null default 'EUR' check(currency='EUR'),
  status text not null default 'unpaid' check(status in ('unpaid','paid','reversed','disputed')),
  payment_provider_ref text unique,
  verified_event_ref text unique,
  paid_at timestamptz,
  created_at timestamptz not null default now(),
  check(status<>'paid' or (payment_provider_ref is not null and verified_event_ref is not null and paid_at is not null))
);
create table gewerkora_v2.audit_log (
  id bigint generated always as identity primary key,
  actor uuid references auth.users(id),
  action text not null,
  entity_id uuid not null,
  created_at timestamptz not null default now()
);
create index jobs_status_idx on gewerkora_v2.jobs(status,created_at desc);
create index offers_company_idx on gewerkora_v2.offers(company_id);
create index companies_status_idx on gewerkora_v2.companies(review_status);
create index audit_entity_idx on gewerkora_v2.audit_log(entity_id,created_at);

-- Default-deny even if schema exposure is accidentally enabled. No browser
-- role has table access. A future Edge Function must verify JWT, derive actor
-- from the server-verified identity, and use only intended server routines.
alter table gewerkora_v2.owner_identity enable row level security;
alter table gewerkora_v2.companies enable row level security;
alter table gewerkora_v2.company_contacts enable row level security;
alter table gewerkora_v2.sources enable row level security;
alter table gewerkora_v2.jobs enable row level security;
alter table gewerkora_v2.request_contacts enable row level security;
alter table gewerkora_v2.offers enable row level security;
alter table gewerkora_v2.awards enable row level security;
alter table gewerkora_v2.commissions enable row level security;
alter table gewerkora_v2.audit_log enable row level security;

create function gewerkora_v2.require_owner(p_actor uuid) returns void
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
begin
  if p_actor is null or not exists(select 1 from owner_identity where user_id=p_actor) then
    raise exception 'Owner approval required';
  end if;
end $$;

create function gewerkora_v2.register_company(p_actor uuid,p_name text,p_sector text,p_region text,p_email text) returns uuid
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare cid uuid;
begin
  if p_actor is null then raise exception 'Authentication required'; end if;
  insert into companies(user_id,name,sector,region) values(p_actor,p_name,p_sector,p_region) returning id into cid;
  insert into company_contacts(company_id,email) values(cid,p_email);
  insert into audit_log(actor,action,entity_id) values(p_actor,'company.submitted',cid);
  return cid;
end $$;

create function gewerkora_v2.approve_company(p_actor uuid,p_company uuid) returns void
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
begin
  perform require_owner(p_actor);
  update companies set review_status='approved',reviewed_by=p_actor,reviewed_at=now() where id=p_company and review_status='pending';
  if not found then raise exception 'Company not pending'; end if;
  insert into audit_log(actor,action,entity_id) values(p_actor,'company.approved',p_company);
end $$;

create function gewerkora_v2.submit_direct(p_actor uuid,p_title text,p_sector text,p_region text,p_description text,p_budget bigint) returns uuid
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare cid uuid; jid uuid;
begin
  select id into cid from companies where user_id=p_actor and review_status='approved';
  if cid is null then raise exception 'Approved company required'; end if;
  insert into jobs(kind,company_id,title,sector,region,public_description,budget_cents,fee_bps)
    values('direct',cid,p_title,p_sector,p_region,p_description,p_budget,500) returning id into jid;
  insert into audit_log(actor,action,entity_id) values(p_actor,'job.submitted',jid);
  return jid;
end $$;

-- Only trusted intake after server-side rate limiting, consent and proof.
create function gewerkora_v2.submit_guest(p_kind text,p_title text,p_sector text,p_region text,p_description text,p_budget bigint,p_name text,p_email text) returns uuid
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare jid uuid;
begin
  if p_kind not in ('request','sos') or p_kind is null then raise exception 'Invalid request kind'; end if;
  insert into jobs(kind,title,sector,region,public_description,budget_cents,fee_bps)
    values(p_kind,p_title,p_sector,p_region,p_description,p_budget,case when p_kind='sos' then 1000 else 500 end) returning id into jid;
  insert into request_contacts(job_id,contact_name,contact_email) values(jid,p_name,p_email);
  insert into audit_log(action,entity_id) values('job.guest_submitted',jid);
  return jid;
end $$;

create function gewerkora_v2.publish_job(p_actor uuid,p_job uuid,p_fee_bps integer) returns void
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare j jobs%rowtype;
begin
  perform require_owner(p_actor);
  select * into j from jobs where id=p_job for update;
  if not found or j.status<>'pending' or (j.deadline is not null and j.deadline<=now()) then raise exception 'Not publishable'; end if;
  if j.kind='partner' then raise exception 'Partner workflow not enabled'; end if;
  if j.kind='information' then
    if p_fee_bps is distinct from 0 or not exists(select 1 from sources where id=j.source_id and enabled and allow_display and source_type='information') then raise exception 'Source not authorized'; end if;
  elsif p_fee_bps is null or p_fee_bps not between 1 and 10000 then raise exception 'Invalid commission';
  end if;
  if j.company_id is not null and not exists(select 1 from companies where id=j.company_id and review_status='approved') then raise exception 'Company not approved'; end if;
  update jobs set status='open',fee_bps=p_fee_bps,published_by=p_actor,published_at=now() where id=p_job;
  insert into audit_log(actor,action,entity_id) values(p_actor,'job.approved',p_job);
end $$;

create function gewerkora_v2.public_jobs() returns table(id uuid,kind text,title text,sector text,region text,description text,budget_cents bigint,currency text,fee_bps integer,source_url text,deadline timestamptz)
language sql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
  select j.id,j.kind,j.title,j.sector,j.region,j.public_description,j.budget_cents,j.currency,j.fee_bps,j.source_url,j.deadline
  from jobs j where j.status='open' and (j.deadline is null or j.deadline>now())
    and (j.source_id is null or exists(select 1 from sources s where s.id=j.source_id and s.enabled and s.allow_display))
  order by j.published_at desc
$$;

create function gewerkora_v2.submit_offer(p_actor uuid,p_job uuid,p_amount bigint,p_description text,p_terms_version text,p_accept boolean) returns uuid
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare j jobs%rowtype; cid uuid; oid uuid;
begin
  if p_accept is distinct from true then raise exception 'Terms not accepted'; end if;
  -- The API must compare p_terms_version against the current approved immutable terms.
  select id into cid from companies where user_id=p_actor and review_status='approved';
  if cid is null then raise exception 'Approved company required'; end if;
  select * into j from jobs where id=p_job for update;
  if not found or j.status<>'open' or j.kind not in ('request','sos','direct') or j.company_id=cid or (j.deadline is not null and j.deadline<=now()) then raise exception 'Offer not allowed'; end if;
  insert into offers(job_id,company_id,amount_cents,description,fee_bps,terms_version)
    values(p_job,cid,p_amount,p_description,j.fee_bps,p_terms_version) returning id into oid;
  insert into audit_log(actor,action,entity_id) values(p_actor,'offer.submitted',oid);
  return oid;
end $$;

create function gewerkora_v2.select_offer(p_actor uuid,p_job uuid,p_offer uuid,p_evidence text) returns void
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare j jobs%rowtype;
begin
  select * into j from jobs where id=p_job for update;
  if not found or j.status<>'open' or (j.deadline is not null and j.deadline<=now()) then raise exception 'Job not open'; end if;
  if j.company_id is null then
    perform require_owner(p_actor); -- For guests: documented buyer selection, not owner's substitute consent.
  elsif not exists(select 1 from companies where id=j.company_id and user_id=p_actor and review_status='approved') then
    raise exception 'Buyer required';
  end if;
  if not exists(select 1 from offers o join companies c on c.id=o.company_id where o.id=p_offer and o.job_id=p_job and c.review_status='approved') then raise exception 'Invalid offer'; end if;
  insert into awards(job_id,offer_id,selection_actor,selection_evidence) values(p_job,p_offer,p_actor,p_evidence);
  update jobs set status='selection' where id=p_job;
  insert into audit_log(actor,action,entity_id) values(p_actor,'offer.selected',p_offer);
end $$;

create function gewerkora_v2.approve_award(p_actor uuid,p_job uuid) returns void
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare j jobs%rowtype;
begin
  perform require_owner(p_actor);
  select * into j from jobs where id=p_job for update;
  if not found or j.status<>'selection' then raise exception 'No selection'; end if;
  if not exists(select 1 from awards a join offers o on o.id=a.offer_id join companies c on c.id=o.company_id where a.job_id=p_job and c.review_status='approved') then raise exception 'Supplier not approved'; end if;
  if j.company_id is not null and not exists(select 1 from companies where id=j.company_id and review_status='approved') then raise exception 'Buyer not approved'; end if;
  update awards set approved_by=p_actor,approved_at=now() where job_id=p_job;
  update jobs set status='approved' where id=p_job;
  insert into audit_log(actor,action,entity_id) values(p_actor,'award.approved',p_job);
end $$;

create function gewerkora_v2.confirm_contract(p_actor uuid,p_job uuid,p_side text,p_evidence text) returns void
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare j jobs%rowtype; a awards%rowtype; o offers%rowtype;
begin
  if p_evidence is null or length(btrim(p_evidence))=0 then raise exception 'Contract evidence required'; end if;
  select * into j from jobs where id=p_job for update;
  if not found or j.status<>'approved' then raise exception 'Owner approval required first'; end if;
  select * into a from awards where job_id=p_job;
  select * into o from offers where id=a.offer_id;
  if p_side='buyer' then
    if j.company_id is null then perform require_owner(p_actor);
    elsif not exists(select 1 from companies where id=j.company_id and user_id=p_actor and review_status='approved') then raise exception 'Buyer required';
    end if;
    if a.buyer_confirmed_at is not null then raise exception 'Already confirmed'; end if;
    update awards set buyer_confirmed_at=now(),buyer_evidence=p_evidence where job_id=p_job;
  elsif p_side='supplier' then
    if not exists(select 1 from companies where id=o.company_id and user_id=p_actor and review_status='approved') then raise exception 'Supplier required'; end if;
    if a.supplier_confirmed_at is not null then raise exception 'Already confirmed'; end if;
    update awards set supplier_confirmed_at=now(),supplier_evidence=p_evidence where job_id=p_job;
  else raise exception 'Invalid party'; end if;
  insert into audit_log(actor,action,entity_id) values(p_actor,'contract.'||p_side,p_job);
  select * into a from awards where job_id=p_job;
  if a.buyer_confirmed_at is not null and a.supplier_confirmed_at is not null then
    insert into commissions(job_id,debtor_company_id,amount_cents) values(p_job,o.company_id,o.fee_cents);
    update jobs set status='contracted' where id=p_job;
    insert into audit_log(action,entity_id) values('commission.created',p_job);
  end if;
end $$;

-- No payment-write endpoint in this draft. Stripe integration must verify the
-- provider signature, amount/currency, invoice reference, unique event and
-- reversal state server-side before recording a real payment atomically.
-- No demo "mark paid" API is allowed in production.
create function gewerkora_v2.release_contacts(p_actor uuid,p_job uuid) returns void
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare j jobs%rowtype;
begin
  perform require_owner(p_actor);
  select * into j from jobs where id=p_job for update;
  if not found or j.status<>'paid' or not exists(select 1 from commissions where job_id=p_job and status='paid' and verified_event_ref is not null and paid_at is not null) then raise exception 'Verified payment required'; end if;
  update awards set released_by=p_actor,released_at=now() where job_id=p_job;
  update jobs set status='released' where id=p_job;
  insert into audit_log(actor,action,entity_id) values(p_actor,'contact.released',p_job);
end $$;

revoke all on all tables in schema gewerkora_v2 from public,anon,authenticated;
revoke all on all sequences in schema gewerkora_v2 from public,anon,authenticated;
revoke all on all functions in schema gewerkora_v2 from public,anon,authenticated;
alter default privileges in schema gewerkora_v2 revoke all on tables from public,anon,authenticated;
alter default privileges in schema gewerkora_v2 revoke all on sequences from public,anon,authenticated;
alter default privileges in schema gewerkora_v2 revoke execute on functions from public,anon,authenticated;
-- Server-only trusted role (not exposed to browser). Do not expose this schema
-- through the public Data API. Audit insert/read only via normal application role.
grant usage on schema gewerkora_v2 to service_role;
grant select on all tables in schema gewerkora_v2 to service_role;
grant insert,update on gewerkora_v2.companies,gewerkora_v2.company_contacts,gewerkora_v2.jobs,gewerkora_v2.request_contacts,gewerkora_v2.offers,gewerkora_v2.awards,gewerkora_v2.commissions to service_role;
grant insert on gewerkora_v2.audit_log to service_role;
grant usage on all sequences in schema gewerkora_v2 to service_role;
grant execute on all functions in schema gewerkora_v2 to service_role;
commit;
