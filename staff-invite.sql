create table gewerkora_erp.staff_invites (
 id uuid primary key default gen_random_uuid(), created_by uuid not null, email text not null,
 display_name text not null, cfg jsonb not null, digest text unique,
 created_at timestamptz not null default now(), expires_at timestamptz not null default now()+interval '48 hours',
 state text not null default 'prepared' check(state in ('prepared','sending','sent','failed','revoked','accepted')),
 accepted_at timestamptz, account uuid
);
alter table gewerkora_erp.staff_invites enable row level security;
revoke all on gewerkora_erp.staff_invites from public,anon,authenticated,service_role;
create unique index staff_invites_pending on gewerkora_erp.staff_invites(email) where state in ('prepared','sending','sent');

create function gewerkora_erp.invite_manage(a uuid,op text,d jsonb) returns jsonb language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare v staff_invites; mail text:=lower(btrim(d->>'email')); person text:=btrim(d->>'name'); c jsonb:=d->'cfg'; out_id uuid;
begin
 if not exists(select from gewerkora_v2.owner_identity where user_id=a) or not exists(select from gewerkora_v2.settings where singleton and staging_enabled) then raise exception 'Kein Inhaberzugang';end if;
 if op='list' then
 return (select coalesce(jsonb_agg(t),'[]') from (select id,email,display_name,cfg->>'role' position_name,expires_at,created_at,
 case when state in ('sent','sending','prepared') and expires_at<=now() then 'expired' when state in ('sending','prepared') and created_at<now()-interval '2 minutes' then 'unknown' else state end status from staff_invites order by created_at desc limit 200)t);
 end if;
 perform pg_advisory_xact_lock(hashtext('gw.staff.invite'));
 if op in ('revoke','resend') then
 select * into strict v from staff_invites where id=(d->>'id')::uuid and state not in ('accepted','revoked') for update;
 update staff_invites set state='revoked',digest=null where id=v.id;
 if op='revoke' then return '{"revoked":true}';end if;
 mail:=v.email;person:=v.display_name;c:=v.cfg;
 elsif op is distinct from 'send' then raise exception 'Unbekannte Aktion';end if;
 if coalesce(length(mail),0) not between 5 and 254 or mail !~ '^[a-z0-9._%+-]+@[a-z0-9.-]+[.][a-z]{2,63}$' or coalesce(length(person),0) not between 2 and 120 or person ~ '[[:cntrl:]]' or coalesce(length(trim(c->>'team')),0) not between 1 and 100 or coalesce(length(trim(c->>'department')),0) not between 1 and 100 or coalesce(length(trim(c->>'role')),0) not between 2 and 80 or jsonb_array_length(c->'rights') is distinct from 35 or exists(select from jsonb_array_elements_text(c->'rights') x where x is null or x not in ('read','none','submit','direct','approve')) then raise exception 'Eingaben prüfen';end if;
 if exists(select from auth.users where lower(email)=mail) then raise exception 'Konto vorhanden';end if;
 if exists(select from staff_invites where email=mail and created_at>now()-interval '60 seconds') then raise exception 'Bitte 60 Sekunden warten';end if;
 if (select count(*) from staff_invites where created_at>now()-interval '1 hour')>=25 then raise exception 'Versandlimit erreicht';end if;
 update staff_invites set state='revoked',digest=null where state in ('prepared','sending','sent') and expires_at<=now();
 if exists(select from staff_invites where email=mail and state in ('prepared','sending','sent')) then raise exception 'Einladung offen';end if;
 if (select count(*) from gewerkora_v2.staff_members where active)+(select count(*) from staff_invites where state in ('prepared','sending','sent'))>=50 then raise exception 'Teamlimit erreicht';end if;
 insert into staff_invites(created_by,email,display_name,cfg) values(a,mail,person,jsonb_build_object('role',c->>'role','type',c->>'type','department',trim(c->>'department'),'team',trim(c->>'team'),'rights',c->'rights','scope','Eigene','leader',false,'enabled',true,'required',case when c->>'type' in ('Selbstständig','Partnerunternehmen') then 'Gewerbeanmeldung' else '' end)) returning id into out_id;
 return jsonb_build_object('id',out_id);
end $$;
revoke all on function gewerkora_erp.invite_manage(uuid,text,jsonb) from public,anon,authenticated;
create function public.gw_staff_invite(p_op text,p_data jsonb default '{}') returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
begin
 perform gewerkora_admin_security.require_lease();
 if p_op is distinct from 'list' then perform gewerkora_admin_security.require_fresh();end if;
 return gewerkora_erp.invite_manage(auth.uid(),p_op,p_data);
end $$;
revoke all on function public.gw_staff_invite(text,jsonb) from public,anon;
grant execute on function public.gw_staff_invite(text,jsonb) to authenticated;

create function public.gw_staff_dispatch(p_op text,p_digest text,p_id uuid default null,p_account uuid default null) returns jsonb language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare v staff_invites;
begin
 if p_digest is null or p_digest !~ '^[0-9a-f]{64}$' or not exists(select from gewerkora_v2.settings where singleton and staging_enabled) then raise exception 'Ungültige Einladung';end if;
 if p_op='prepare' then
 update staff_invites set state='sending',digest=p_digest where id=p_id and state='prepared' and created_at>now()-interval '2 minutes' returning * into strict v;
 return jsonb_build_object('email',v.email,'name',v.display_name);
 elsif p_op in ('sent','failed') then
 update staff_invites set state=p_op,digest=case when p_op='sent' then p_digest end where id=p_id and digest=p_digest and state='sending' returning * into strict v;
 return jsonb_build_object('status',v.state);
 end if;
 select * into strict v from staff_invites where digest=p_digest and state='sent' and expires_at>clock_timestamp() for update;
 if not exists(select from gewerkora_v2.owner_identity where user_id=v.created_by) then raise exception 'Einladung ungültig';end if;
 if p_op='resolve' then
 if exists(select from auth.users where lower(email)=v.email) then raise exception 'Konto vorhanden';end if;
 return jsonb_build_object('email',v.email,'id',v.id);
 elsif p_op='finish' and exists(select from auth.users where id=p_account and lower(email)=v.email and email_confirmed_at is not null and raw_app_meta_data->>'gw_invite'=v.id::text and created_at>=v.created_at) then
 perform pg_advisory_xact_lock(hashtext('gw.staff.activate'));
 if exists(select from gewerkora_v2.staff_members where user_id=p_account) then raise exception 'Bereits zugeordnet';end if;
 perform public.gw_v37_team(v.created_by,'grant',jsonb_build_object('email',v.email,'display_name',v.display_name,'role',case when v.cfg->>'role'='Recherche' then 'researcher' else 'coordinator' end));
 perform run26(v.created_by,'configure',jsonb_build_object('uid',p_account,'cfg',v.cfg,'version',0));
 update team26 set personal=jsonb_build_object('name',v.display_name) where uid=p_account;
 update staff_invites set state='accepted',digest=null,account=p_account,accepted_at=now() where id=v.id;
 return '{"accepted":true}';
 end if;
 raise exception 'Einladung ungültig';
end $$;
revoke all on function public.gw_staff_dispatch(text,text,uuid,uuid) from public,anon,authenticated;
grant execute on function public.gw_staff_dispatch(text,text,uuid,uuid) to service_role;
