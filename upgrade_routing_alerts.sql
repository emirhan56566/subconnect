create or replace function public.sc_route_intake() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.is_test or new.assigned_to is not null then return new; end if;
 perform pg_catalog.pg_advisory_xact_lock(862320);
 select s.user_id into new.assigned_to from public.sc_staff s
 where s.active and s.case_work and s.role in ('mediator','lead')
 order by (select count(*) from public.sc_requests r where r.assigned_to=s.user_id and not r.is_test and r.status not in ('Abgeschlossen','Abgelehnt','Vermittelt')),s.user_id limit 1;
 return new;
end $$;
revoke all on function public.sc_route_intake() from public,anon,authenticated;
create trigger sc_route_intake before insert on public.sc_requests for each row execute function public.sc_route_intake();
create or replace function public.sc_internal_alerts() returns jsonb language sql stable security definer set search_path='' as $$
 select coalesce(jsonb_agg(to_jsonb(a) order by a.priority,a.created_at desc),'[]'::jsonb) from (
 select r.id as request_id,r.created_at,case when r.kind='sos' then 1 when r.follow_up<(now() at time zone 'Europe/Berlin')::date then 2 else 3 end as priority,
 case when r.kind='sos' then 'Offene SOS-Anfrage' when r.follow_up<(now() at time zone 'Europe/Berlin')::date then 'Wiedervorlage überfällig' when r.assigned_to is null then 'Geschäftsleitung: Zuordnung prüfen' else 'Neue Anfrage' end as title
 from public.sc_requests r where auth.uid() is not null and public.sc_case_access(r.id) and not r.is_test and r.status not in ('Abgeschlossen','Abgelehnt','Vermittelt') and (r.kind='sos' or r.status='Neu' or r.follow_up<=(now() at time zone 'Europe/Berlin')::date or r.assigned_to is null)
 order by priority,r.created_at desc limit 200
 ) a
$$;
revoke all on function public.sc_internal_alerts() from public,anon,authenticated;
grant execute on function public.sc_internal_alerts() to authenticated;
