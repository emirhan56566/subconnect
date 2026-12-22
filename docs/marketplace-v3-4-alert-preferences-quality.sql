create table gewerkora_v2.alert_preferences(
 user_id uuid primary key references auth.users(id) on delete cascade,
 email_digest_requested boolean not null default false,
 updated_at timestamptz not null default now()
);
alter table gewerkora_v2.alert_preferences enable row level security;
revoke all on gewerkora_v2.alert_preferences from public,anon,authenticated;
grant select,insert,update on gewerkora_v2.alert_preferences to service_role;
create function public.gw_v34_alert_preferences(p_actor uuid,p_action text,p_data jsonb) returns jsonb
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
begin
 if not public.gw_v2_cloud_allowed(p_actor) then raise exception 'Tester not allowed';end if;
 if p_action='set_alert_preferences' then
 if jsonb_typeof(p_data->'email_digest_requested') is distinct from 'boolean' then raise exception 'Invalid preference';end if;
 if (p_data->>'email_digest_requested')::boolean and not basic_active(p_actor) then raise exception 'Basic required';end if;
 insert into alert_preferences(user_id,email_digest_requested) values(p_actor,(p_data->>'email_digest_requested')::boolean)
 on conflict(user_id) do update set email_digest_requested=excluded.email_digest_requested,updated_at=now();
 end if;
 if p_action not in ('alert_preferences','set_alert_preferences') then raise exception 'Unknown action';end if;
 return jsonb_build_object('email_digest_requested',coalesce((select email_digest_requested from alert_preferences where user_id=p_actor),false),'email_delivery_enabled',false,'basic',basic_active(p_actor));
end $$;
revoke all on function public.gw_v34_alert_preferences(uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.gw_v34_alert_preferences(uuid,text,jsonb) to service_role;
-- Do not create a mail queue before a sender is configured; do not send mail.
create function public.gw_v34_quality(p_actor uuid) returns jsonb
language plpgsql stable security invoker set search_path=pg_catalog,gewerkora_v2 as $$
begin
 perform require_owner(p_actor);
 return (select coalesce(jsonb_agg(to_jsonb(x) order by x.source),'[]') from (
 select s.name source,count(j.id) as active,count(j.id) filter(where cardinality(j.cpv_codes)=0) missing_cpv,
 count(j.id) filter(where cardinality(j.country_codes)=0) unknown_country,
 count(j.id) filter(where j.lat is null or j.lon is null) unknown_coordinates,
 count(j.id) filter(where nullif(j.source_url,'') is null) missing_link
 from sources s left join jobs j on j.source_id=s.id and j.kind='information' and j.status='open' and j.deadline>now()
 where s.enabled and s.allow_display and not s.allow_commission group by s.id,s.name)x);
end $$;
revoke all on function public.gw_v34_quality(uuid) from public,anon,authenticated;
grant execute on function public.gw_v34_quality(uuid) to service_role;
