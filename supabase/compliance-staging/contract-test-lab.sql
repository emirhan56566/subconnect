-- Synthetic contract laboratory. No connection to actual commission, invoice,
-- membership, mail or payment creation. No real identities or contracts.
create schema gewerkora_contract_test;
revoke all on schema gewerkora_contract_test from public,anon,authenticated,service_role;
create table gewerkora_contract_test.terms (
 id uuid primary key default gen_random_uuid(),
 audience text not null check(audience in ('buyer_consumer','buyer_business','supplier','membership_consumer','membership_business')),
 version text not null check(version ~ '^TEST-[A-Za-z0-9.-]{1,60}$'),
 body text not null check(length(body) between 20 and 40000 and left(body,5)='TEST:'),
 content_hash text not null check(content_hash=encode(sha256(convert_to(body,'UTF8')),'hex')),
 created_at timestamptz not null default now(),
 unique(audience,version)
);
create function gewerkora_contract_test.hash_terms() returns trigger language plpgsql security invoker set search_path=pg_catalog as $hash$
begin new.content_hash:=encode(sha256(convert_to(new.body,'UTF8')),'hex');return new;end $hash$;
create trigger compute_terms_hash before insert on gewerkora_contract_test.terms for each row execute function gewerkora_contract_test.hash_terms();
create table gewerkora_contract_test.proposals (
 id uuid primary key default gen_random_uuid(),
 case_key text not null unique check(case_key ~ '^TEST-[A-Z0-9-]{1,60}$'),
 buyer_key text not null check(buyer_key ~ '^TEST-BUYER-[A-Z0-9-]{1,40}$'),
 supplier_key text not null check(supplier_key ~ '^TEST-SUPPLIER-[A-Z0-9-]{1,40}$'),
 buyer_kind text not null check(buyer_kind in ('consumer','business')),
 payer_side text not null check(payer_side in ('buyer','supplier')),
 gross_cents bigint not null check(gross_cents between 1 and 10000000000),
 currency text not null default 'EUR' check(currency='EUR'),
 country text not null default 'DE' check(country='DE'),
 terms_id uuid not null references gewerkora_contract_test.terms(id),
 scope text not null check(length(scope) between 10 and 2000),
 success_condition text not null check(length(success_condition) between 10 and 2000),
 due_condition text not null check(length(due_condition) between 10 and 2000),
 created_at timestamptz not null default now()
);
create table gewerkora_contract_test.acceptances (
 proposal_id uuid primary key references gewerkora_contract_test.proposals(id),
 actor_key text not null,
 terms_hash text not null check(terms_hash ~ '^[0-9a-f]{64}$'),
 proposal_hash text not null check(proposal_hash ~ '^[0-9a-f]{64}$'),
 accepted_at timestamptz not null default now(),
 explicit_acceptance boolean not null check(explicit_acceptance)
);
create table gewerkora_contract_test.memberships (
 id uuid primary key default gen_random_uuid(),
 member_key text not null check(member_key ~ '^TEST-(BUYER|SUPPLIER)-[A-Z0-9-]{1,40}$'),
 terms_id uuid not null references gewerkora_contract_test.terms(id),
 label text not null check(left(label,5)='TEST:' and length(label)<=200),
 created_at timestamptz not null default now()
);
create table gewerkora_contract_test.rights_receipts (
 id uuid primary key default gen_random_uuid(),
 request_key text not null unique check(request_key ~ '^TEST-[A-Z0-9-]{1,60}$'),
 actor_key text not null,
 proposal_id uuid references gewerkora_contract_test.proposals(id),
 membership_id uuid references gewerkora_contract_test.memberships(id),
 kind text not null check(kind in ('withdrawal','termination')),
 received_at timestamptz not null default now(),
 requested_end date,
 check((kind='withdrawal' and proposal_id is not null and membership_id is null and requested_end is null) or (kind='termination' and membership_id is not null and proposal_id is null))
);
alter table gewerkora_contract_test.terms enable row level security;
alter table gewerkora_contract_test.proposals enable row level security;
alter table gewerkora_contract_test.acceptances enable row level security;
alter table gewerkora_contract_test.memberships enable row level security;
alter table gewerkora_contract_test.rights_receipts enable row level security;
revoke all on all tables in schema gewerkora_contract_test from public,anon,authenticated,service_role;
create function gewerkora_contract_test.immutable_row() returns trigger language plpgsql security invoker set search_path=pg_catalog as $$
begin raise exception 'Test contract evidence is immutable';end $$;
create trigger immutable_terms before update or delete on gewerkora_contract_test.terms for each row execute function gewerkora_contract_test.immutable_row();
create trigger immutable_proposals before update or delete on gewerkora_contract_test.proposals for each row execute function gewerkora_contract_test.immutable_row();
create trigger immutable_acceptances before update or delete on gewerkora_contract_test.acceptances for each row execute function gewerkora_contract_test.immutable_row();
create trigger immutable_memberships before update or delete on gewerkora_contract_test.memberships for each row execute function gewerkora_contract_test.immutable_row();
create trigger immutable_receipts before update or delete on gewerkora_contract_test.rights_receipts for each row execute function gewerkora_contract_test.immutable_row();
create function gewerkora_contract_test.proposal_digest(p gewerkora_contract_test.proposals,t_hash text) returns text language sql stable security invoker set search_path=pg_catalog as $$
select encode(sha256(convert_to(jsonb_build_array(p.id,p.case_key,p.buyer_key,p.supplier_key,p.buyer_kind,p.payer_side,p.gross_cents,p.currency,p.country,p.terms_id,t_hash,p.scope,p.success_condition,p.due_condition)::text,'UTF8')),'hex')
$$;
create function gewerkora_contract_test.accept_proposal(p_id uuid,p_actor text,p_terms_hash text,p_proposal_hash text,p_explicit boolean) returns gewerkora_contract_test.acceptances language plpgsql security invoker set search_path=pg_catalog as $$
declare p gewerkora_contract_test.proposals%rowtype;t gewerkora_contract_test.terms%rowtype;a gewerkora_contract_test.acceptances%rowtype;
begin
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) or not exists(select 1 from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled and mediation_fee_policy='one_party_only') then raise exception 'Test gate closed';end if;
 select * into strict p from gewerkora_contract_test.proposals where id=p_id for update;
 select * into strict t from gewerkora_contract_test.terms where id=p.terms_id;
 if p_explicit is distinct from true or p_actor is distinct from (case when p.payer_side='buyer' then p.buyer_key else p.supplier_key end) then raise exception 'Explicit sole payer acceptance required';end if;
 if t.audience is distinct from (case when p.payer_side='supplier' then 'supplier' when p.buyer_kind='consumer' then 'buyer_consumer' else 'buyer_business' end) then raise exception 'Wrong terms audience';end if;
 if p_terms_hash is distinct from t.content_hash or p_proposal_hash is distinct from gewerkora_contract_test.proposal_digest(p,t.content_hash) then raise exception 'Exact version mismatch';end if;
 if exists(select 1 from gewerkora_contract_test.rights_receipts where proposal_id=p.id and kind='withdrawal') then raise exception 'Withdrawal recorded';end if;
 select * into a from gewerkora_contract_test.acceptances where proposal_id=p.id;
 if found then return a;end if;
 insert into gewerkora_contract_test.acceptances(proposal_id,actor_key,terms_hash,proposal_hash,explicit_acceptance) values(p.id,p_actor,p_terms_hash,p_proposal_hash,true) returning * into a;
 return a;
end $$;
create function gewerkora_contract_test.record_right(p_key text,p_actor text,p_kind text,p_proposal uuid,p_membership uuid,p_end date default null) returns gewerkora_contract_test.rights_receipts language plpgsql security invoker set search_path=pg_catalog as $$
declare p gewerkora_contract_test.proposals%rowtype;m gewerkora_contract_test.memberships%rowtype;r gewerkora_contract_test.rights_receipts%rowtype;
begin
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) then raise exception 'Test gate closed';end if;
 if p_key is null or p_key !~ '^TEST-[A-Z0-9-]{1,60}$' then raise exception 'Invalid test request key';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-right:'||p_key,0));
 if p_kind='withdrawal' and p_proposal is not null and p_membership is null and p_end is null then
 select * into strict p from gewerkora_contract_test.proposals where id=p_proposal for update;
 if p.buyer_kind<>'consumer' or p.payer_side<>'buyer' or p_actor is distinct from p.buyer_key or not exists(select 1 from gewerkora_contract_test.acceptances where proposal_id=p.id) then raise exception 'Test consumer contract not found';end if;
 elsif p_kind='termination' and p_membership is not null and p_proposal is null then
 select * into strict m from gewerkora_contract_test.memberships where id=p_membership for update;
 if p_actor is distinct from m.member_key then raise exception 'Wrong test member';end if;
 else raise exception 'Invalid request';end if;
 select * into r from gewerkora_contract_test.rights_receipts where request_key=p_key;
 if found then
 if r.actor_key is distinct from p_actor or r.kind is distinct from p_kind or r.proposal_id is distinct from p_proposal or r.membership_id is distinct from p_membership or r.requested_end is distinct from p_end then raise exception 'Request key conflict';end if;return r;
 end if;
 insert into gewerkora_contract_test.rights_receipts(request_key,actor_key,kind,proposal_id,membership_id,requested_end) values(p_key,p_actor,p_kind,p_proposal,p_membership,p_end) returning * into r;
 return r;
end $$;
revoke all on all functions in schema gewerkora_contract_test from public,anon,authenticated,service_role;
-- Admin-only prototypes: actor keys are synthetic, NOT authenticated identities.
-- Rights receipt records only receipt, not legal assessment or subscription state.
-- No actual charging, invoice issuance, acceptance API, mail or live state mutation.
