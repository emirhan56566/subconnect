create table gewerkora_erp.portal_choices(
 id uuid primary key default gen_random_uuid(),job uuid not null,recipient uuid not null,author uuid not null,
 kind text not null check(kind in ('Angebot','Termin')),detail jsonb not null,until_day date not null,
 created timestamptz not null default clock_timestamp(),answer text,answered timestamptz
);
alter table gewerkora_erp.portal_choices enable row level security;
revoke all on gewerkora_erp.portal_choices from public,anon,authenticated;
create unique index portal_pending on gewerkora_erp.portal_choices(job,kind) where answer is null;
create function gewerkora_erp.choice_run(a uuid,op text,p jsonb) returns jsonb language plpgsql
set search_path=pg_catalog,gewerkora_erp as $$
declare own boolean:=exists(select from gewerkora_v2.owner_identity where user_id=a);
 j uuid:=(p->>'job')::uuid; u uuid; k text:=p->>'kind'; v text:=p->>'answer';
 d date:=(clock_timestamp() at time zone 'Europe/Berlin')::date;
 expire date; info jsonb; x portal_choices;
begin
 if a is null or not exists(select from gewerkora_v2.settings where singleton and staging_enabled) then raise exception 'Nur Testbetrieb';end if;
 if op is null or (own and op not in ('admin','publish','cancel')) or (not own and op not in ('list','reply')) then raise exception 'Aktion gesperrt';end if;
 if own and op='admin' then
 return jsonb_build_object('jobs',(select coalesce(jsonb_agg(t.job_id),'[]') from gewerkora_v2.test_request_details t join gewerkora_v2.cloud_testers b on b.user_id=t.actor where not is_pilot_case(t.job_id)),
 'offers',(select coalesce(jsonb_agg(jsonb_build_object('job',job_id,'id',id,'reference',reference,'amount',amount_cents,'basis',basis,'until',valid_until)),'[]') from received_offers where valid_until>=d and not is_pilot_case(job_id)),
 'rows',(select coalesce(jsonb_agg(to_jsonb(c)-'recipient'-'author' order by created desc),'[]') from portal_choices c));
 end if;
 select actor into u from gewerkora_v2.test_request_details where job_id=j;
 if u is null or is_pilot_case(j) or (not own and (u<>a or not coalesce(public.gw_v2_cloud_allowed(a),false))) then raise exception 'Kein Portalzugriff';end if;
 if not own and op='list' then
 return (select coalesce(jsonb_agg(to_jsonb(c)-'recipient'-'author' order by created desc),'[]') from portal_choices c where job=j and recipient=a);
 end if;
 perform 1 from gewerkora_v2.jobs where id=j and kind in ('request','direct','sos') for update;
 if not found or exists(select from case_list_disposition where job_id=j and state<>'active') or (process_state(j)->>'closed')::boolean then raise exception 'Aktive Testakte erforderlich';end if;
 if own and op='publish' then
 if not exists(select from gewerkora_v2.cloud_testers where user_id=u) then raise exception 'Testkonto fehlt';end if;
 if k='Termin' then
 expire:=(p->>'day')::date;
 if expire<=d or expire>d+365 or coalesce(p->>'time','') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$' then raise exception 'Künftigen Termin prüfen';end if;
 info:=jsonb_build_object('title',expire::text||' · '||(p->>'time')||' Uhr (Berlin)');expire:=expire-1;
 elsif k='Angebot' then
 select valid_until,jsonb_build_object('title',reference,'amount',amount_cents,'basis',basis,'offer',id) into expire,info from received_offers where job_id=j and id=(p->>'offer')::uuid;
 else raise exception 'Art fehlt';end if;
 if expire is null or expire<d or length(trim(coalesce(p->>'summary',''))) not between 5 and 500 then raise exception 'Frist und Beschreibung prüfen';end if;
 update portal_choices set answer='Abgelaufen',answered=now() where job=j and kind=k and answer is null and until_day<d;
 if exists(select from portal_choices where job=j and kind=k and answer is null) then raise exception 'Offenen Vorschlag zuerst zurückziehen';end if;
 insert into portal_choices(job,recipient,author,kind,detail,until_day) values(j,u,a,k,info||jsonb_build_object('summary',trim(p->>'summary')),expire) returning * into x;
 else
 select * into x from portal_choices where job=j and id=(p->>'id')::uuid and recipient=u and answer is null for update;
 if not found or x.until_day<d then raise exception 'Vorschlag nicht mehr offen';end if;
 if own and op='cancel' then v:='Zurückgezogen';
 elsif not own and op='reply' and v in ('Zustimmung','Absage','Änderungswunsch') then
 perform cockpit_run(a,'submit',jsonb_build_object('job',j,'data',jsonb_build_object('topic','Nachricht','title',x.kind||' · '||v,'note',left(x.detail->>'title',140)||' · '||v||' · '||x.id::text)));
 else raise exception 'Aktion gesperrt';end if;
 update portal_choices set answer=v,answered=clock_timestamp() where id=x.id;
 end if;
 return jsonb_build_object('id',x.id);
end $$;
revoke all on function gewerkora_erp.choice_run(uuid,text,jsonb) from public,anon,authenticated;
create function public.gw_choice30(p_op text,p_data jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
begin
 if exists(select from gewerkora_v2.owner_identity where user_id=auth.uid()) then
 perform gewerkora_admin_security.require_lease();
 if p_op is distinct from 'admin' then perform gewerkora_admin_security.require_fresh();end if;
 end if;
 return gewerkora_erp.choice_run(auth.uid(),p_op,p_data);
end $$;
revoke all on function public.gw_choice30(text,jsonb) from public,anon;
grant execute on function public.gw_choice30(text,jsonb) to authenticated;
