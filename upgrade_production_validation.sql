CREATE OR REPLACE FUNCTION public.sc_submit(p_kind text, p_payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare r public.sc_requests; clean jsonb;
begin
 if p_payload->>'test_mode'='subconnect_demo_v1' then raise exception 'Alter Mustertest deaktiviert. Individuellen Test mit Geschäftsleiterkonto verwenden.'; end if;
 if not exists(select 1 from public.sc_launch_control where singleton and intake_enabled) then raise exception 'Anfrageannahme noch nicht freigegeben'; end if;
 if p_kind is null or p_kind not in ('project','sos','contact') or jsonb_typeof(p_payload) is distinct from 'object' or octet_length(p_payload::text)>24000 then raise exception 'Ungültige Anfrage'; end if;
 if exists(select 1 from jsonb_each(p_payload) where jsonb_typeof(value)<>'string') then raise exception 'Ungültige Eingabe'; end if;
 if length(trim(coalesce(p_payload->>'name',''))) not between 2 and 200 or length(trim(coalesce(p_payload->>'description',''))) not between 3 and 12000 then raise exception 'Name und Beschreibung erforderlich'; end if;
 if p_kind <> 'sos' and coalesce(p_payload->>'email','') !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' then raise exception 'E-Mail erforderlich'; end if;
 if p_kind <> 'contact' and (coalesce(p_payload->>'zip','') !~ '^[0-9]{5}$' or length(coalesce(p_payload->>'trade','')) not between 1 and 100) then raise exception 'Gewerk und PLZ erforderlich'; end if;
 if p_kind='sos' and length(trim(coalesce(p_payload->>'phone',''))) not between 5 and 40 then raise exception 'Rückrufnummer erforderlich'; end if;
 if coalesce(p_payload->>'privacy','') <> 'yes' then raise exception 'Datenschutzhinweis erforderlich'; end if;
 select coalesce(jsonb_object_agg(key,value),'{}'::jsonb) into clean from jsonb_each(p_payload) where key in ('name','email','phone','trade','zip','kind','title','start','budget','description','urgency','deadline','area','duration','capacity','privacy');
 insert into public.sc_requests(kind,payload) values(p_kind,clean) returning * into r;
 insert into public.sc_outbox(request_id) values(r.id);
 return jsonb_build_object('id',r.id,'token',r.tracking_token);
end $function$
;
revoke execute on function public.sc_submit(text,jsonb) from public,anon,authenticated;
grant execute on function public.sc_submit(text,jsonb) to service_role;
