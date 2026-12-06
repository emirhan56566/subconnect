create table if not exists public.sc_intake_challenges(id uuid primary key default gen_random_uuid(), created_at timestamptz not null default now(), used_at timestamptz);
alter table public.sc_intake_challenges enable row level security;
revoke all on public.sc_intake_challenges from public,anon,authenticated;
create or replace function public.sc_challenge_issue() returns uuid language plpgsql security definer set search_path='' as $$
declare v uuid;
begin
 perform pg_catalog.pg_advisory_xact_lock(862316);
 delete from public.sc_intake_challenges where created_at<now()-interval '10 minutes';
 if (select count(*) from public.sc_intake_challenges where created_at>now()-interval '1 minute')>=60 or (select count(*) from public.sc_intake_challenges)>=300 then raise exception 'Sicherheitslimit erreicht'; end if;
 insert into public.sc_intake_challenges default values returning id into v;
 return v;
end $$;
create or replace function public.sc_challenge_consume(p_id uuid,p_nonce integer) returns boolean language plpgsql security definer set search_path='' as $$
begin
 if p_nonce is null or p_nonce<0 or p_nonce>20000000 then return false; end if;
 if left(encode(extensions.digest(p_id::text||':'||p_nonce::text,'sha256'),'hex'),4)<>'0000' then return false; end if;
 update public.sc_intake_challenges set used_at=now() where id=p_id and used_at is null and created_at between now()-interval '5 minutes' and now()-interval '1 second';
 return found;
end $$;
revoke all on function public.sc_challenge_issue(),public.sc_challenge_consume(uuid,integer) from public,anon,authenticated;
grant execute on function public.sc_challenge_issue(),public.sc_challenge_consume(uuid,integer) to service_role;
