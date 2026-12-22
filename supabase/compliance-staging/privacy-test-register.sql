-- Test-only, private admin register; never a public intake or automatic deletion/export API.
create schema gewerkora_privacy;
revoke all on schema gewerkora_privacy from public,anon,authenticated,service_role;
create table gewerkora_privacy.test_requests (
 id uuid primary key default gen_random_uuid(),
 request_kind text not null check(request_kind in ('access','rectification','erasure','restriction','portability','objection','consent_withdrawal')),
 case_reference text not null unique check(case_reference ~ '^TEST-[A-Z0-9-]{1,60}$'),
 received_at timestamptz not null default now(),
 internal_target_date date not null,
 identity_review text not null default 'pending' check(identity_review in ('pending','verified','not_required')),
 status text not null default 'received' check(status in ('received','review','resolved')),
 retention_review text not null default 'pending' check(retention_review in ('pending','reviewed')),
 outcome text check(outcome in ('fulfilled','partially_fulfilled','refused','withdrawn')),
 resolved_at timestamptz,
 check(internal_target_date=((received_at at time zone 'Europe/Berlin')::date + interval '1 month')::date),
 check((status='resolved' and outcome is not null and resolved_at is not null and identity_review<>'pending' and (request_kind<>'erasure' or retention_review='reviewed')) or (status<>'resolved' and outcome is null and resolved_at is null))
);
create table gewerkora_privacy.test_request_events (
 id bigint generated always as identity primary key,
 request_id uuid not null references gewerkora_privacy.test_requests(id),
 event_kind text not null check(event_kind in ('received','review','resolved')),
 recorded_at timestamptz not null default now(),
 identity_review text not null,
 retention_review text not null,
 outcome text
);
alter table gewerkora_privacy.test_requests enable row level security;
alter table gewerkora_privacy.test_request_events enable row level security;
revoke all on gewerkora_privacy.test_requests,gewerkora_privacy.test_request_events from public,anon,authenticated,service_role;
create function gewerkora_privacy.log_test_request() returns trigger language plpgsql security invoker set search_path=pg_catalog as $$
begin
 if tg_op='UPDATE' then
 if old.status='resolved' or new.id<>old.id or new.case_reference<>old.case_reference or new.request_kind<>old.request_kind or new.received_at<>old.received_at or new.internal_target_date<>old.internal_target_date then raise exception 'Immutable privacy request';end if;
 if not ((old.status='received' and new.status='review') or (old.status='review' and new.status in ('review','resolved'))) then raise exception 'Invalid transition';end if;
 elsif new.status<>'received' or new.identity_review<>'pending' or new.retention_review<>'pending' then raise exception 'New requests must start pending';end if;
 insert into gewerkora_privacy.test_request_events(request_id,event_kind,identity_review,retention_review,outcome) values(new.id,new.status,new.identity_review,new.retention_review,new.outcome);
 return new;
end $$;
revoke all on function gewerkora_privacy.log_test_request() from public,anon,authenticated,service_role;
create trigger test_request_audit after insert or update on gewerkora_privacy.test_requests for each row execute function gewerkora_privacy.log_test_request();
create function gewerkora_privacy.protect_test_history() returns trigger language plpgsql security invoker set search_path=pg_catalog as $$
begin raise exception 'Test history is append-only';end $$;
revoke all on function gewerkora_privacy.protect_test_history() from public,anon,authenticated,service_role;
create trigger protect_test_events before update or delete on gewerkora_privacy.test_request_events for each row execute function gewerkora_privacy.protect_test_history();
create trigger protect_test_requests before delete on gewerkora_privacy.test_requests for each row execute function gewerkora_privacy.protect_test_history();
-- No real PII, content of requests, or actual rights decisions in this test register.
-- Internal target date is conservative planning, not a complete legal deadline engine.
-- Do not infer identity or automatically delete user, ledger, or backup data.
