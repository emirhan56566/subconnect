begin;
-- Only the trusted Edge Function can call the intake RPC.
revoke execute on function public.sc_submit(text,jsonb) from public,anon,authenticated;
grant execute on function public.sc_submit(text,jsonb) to service_role;
-- Protect against bursts even after successful CAPTCHA validation.
create or replace function public.sc_intake_limit() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.is_test then return new; end if;
 perform pg_catalog.pg_advisory_xact_lock(862315);
 if (select count(*) from public.sc_requests where not is_test and created_at > now()-interval '1 minute')>=15 then raise exception 'Anfragelimit erreicht'; end if;
 if (select count(*) from public.sc_requests where not is_test and created_at > now()-interval '1 day')>=150 then raise exception 'Tageslimit erreicht'; end if;
 if coalesce(new.payload->>'email','')<>'' and (select count(*) from public.sc_requests where not is_test and lower(payload->>'email')=lower(new.payload->>'email') and created_at>now()-interval '1 hour')>=5 then raise exception 'Kontaktlimit erreicht'; end if;
 return new;
end $$;
revoke all on function public.sc_intake_limit() from public,anon,authenticated;
drop trigger if exists sc_intake_limit on public.sc_requests;
create trigger sc_intake_limit before insert on public.sc_requests for each row execute function public.sc_intake_limit();
update public.sc_launch_control set intake_enabled=false where singleton;
commit;
