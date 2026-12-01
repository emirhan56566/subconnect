begin;
create or replace function public.sc_submit(p_kind text,p_payload jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare r public.sc_requests; clean jsonb;
begin
 if p_payload->>'test_mode'='subconnect_demo_v1' then
  if p_kind not in ('project','sos','contact') then raise exception 'Ungültiger Typ'; end if;
  perform pg_catalog.pg_advisory_xact_lock(862314);
  if (select count(*) from public.sc_requests where is_test and created_at>now()-interval '1 hour')>=5 then raise exception 'Testlimit erreicht'; end if;
  insert into public.sc_requests(kind,is_test,payload) values(p_kind,true,jsonb_build_object('name','TEST - Musterbau GmbH','email','test@example.invalid','trade','Trockenbau','zip','56068','title','TEST - Website Verbindung','description','Fiktiver Verbindungstest über Website und CAPTCHA','budget','25000','privacy','yes')) returning * into r;
  return jsonb_build_object('id',r.id,'token',r.tracking_token);
 end if;
 if not exists(select 1 from public.sc_launch_control where singleton and intake_enabled) then raise exception 'Anfrageannahme noch nicht freigegeben'; end if;
 if p_kind not in ('project','sos','contact') or jsonb_typeof(p_payload) is distinct from 'object' or octet_length(p_payload::text)>24000 then raise exception 'Ungültige Anfrage'; end if;
 if length(trim(coalesce(p_payload->>'name',''))) not between 2 and 200 or length(trim(coalesce(p_payload->>'description',''))) not between 3 and 12000 then raise exception 'Name und Beschreibung erforderlich'; end if;
 if p_kind <> 'sos' and coalesce(p_payload->>'email','') !~ '^[^[:space:]@]+@[^[:space:]@]+\.[^[:space:]@]+$' then raise exception 'E-Mail erforderlich'; end if;
 if p_kind <> 'contact' and (coalesce(p_payload->>'zip','') !~ '^[0-9]{5}$' or length(coalesce(p_payload->>'trade','')) not between 1 and 100) then raise exception 'Gewerk und PLZ erforderlich'; end if;
 if p_kind='sos' and length(trim(coalesce(p_payload->>'phone',''))) not between 5 and 40 then raise exception 'Rückrufnummer erforderlich'; end if;
 if coalesce(p_payload->>'privacy','') <> 'yes' then raise exception 'Datenschutzhinweis erforderlich'; end if;
 select coalesce(jsonb_object_agg(key,value),'{}'::jsonb) into clean from jsonb_each(p_payload) where key in ('name','email','phone','trade','zip','kind','title','start','budget','description','urgency','deadline','area','duration','capacity','privacy');
 insert into public.sc_requests(kind,payload) values(p_kind,clean) returning * into r;
 insert into public.sc_outbox(request_id) values(r.id);
 return jsonb_build_object('id',r.id,'token',r.tracking_token);
end $$;
revoke execute on function public.sc_submit(text,jsonb) from public,anon,authenticated;
grant execute on function public.sc_submit(text,jsonb) to service_role;
update public.sc_launch_control set intake_enabled=false where singleton;
commit;
