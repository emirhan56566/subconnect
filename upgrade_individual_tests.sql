create or replace function public.sc_test_custom(p_kind text,p_payload jsonb) returns jsonb language plpgsql security definer set search_path='' as $$
declare r public.sc_requests; clean jsonb;
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 if p_kind is null or p_kind not in ('project','sos','contact') or jsonb_typeof(p_payload) is distinct from 'object' or octet_length(p_payload::text)>24000 then raise exception 'Ungültige Testanfrage'; end if;
 if exists(select 1 from jsonb_each(p_payload) where jsonb_typeof(value)<>'string') then raise exception 'Ungültige Eingabe'; end if;
 if length(trim(coalesce(p_payload->>'name',''))) not between 2 and 200 or length(trim(coalesce(p_payload->>'description',''))) not between 3 and 12000 then raise exception 'Name und Beschreibung erforderlich'; end if;
 if p_kind<>'sos' and coalesce(p_payload->>'email','') !~ '^[^[:space:]@]+@[^[:space:]@]+[.][^[:space:]@]+$' then raise exception 'E-Mail erforderlich'; end if;
 if p_kind<>'contact' and (coalesce(p_payload->>'zip','') !~ '^[0-9]{5}$' or length(coalesce(p_payload->>'trade','')) not between 1 and 100) then raise exception 'Gewerk und PLZ erforderlich'; end if;
 if p_kind='sos' and length(trim(coalesce(p_payload->>'phone',''))) not between 5 and 40 then raise exception 'Rückrufnummer erforderlich'; end if;
 if coalesce(p_payload->>'privacy','')<>'yes' then raise exception 'Datenschutzhinweis erforderlich'; end if;
 perform pg_catalog.pg_advisory_xact_lock(862314);
 if (select count(*) from public.sc_requests where is_test and created_at>now()-interval '1 hour')>=20 then raise exception 'Testlimit erreicht'; end if;
 select coalesce(jsonb_object_agg(key,value),'{}'::jsonb) into clean from jsonb_each(p_payload) where key in ('name','email','phone','trade','zip','kind','title','start','budget','description','urgency','deadline','area','duration','capacity','privacy');
 insert into public.sc_requests(kind,is_test,payload) values(p_kind,true,clean) returning * into r;
 return jsonb_build_object('id',r.id,'token',r.tracking_token);
end $$;
revoke all on function public.sc_test_custom(text,jsonb) from public,anon,authenticated;
grant execute on function public.sc_test_custom(text,jsonb) to authenticated;
CREATE OR REPLACE FUNCTION public.sc_cases()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
 select coalesce(jsonb_agg(jsonb_build_object('id',id,'is_test',is_test,'kind',kind,'created_at',created_at,'status',status,'payload',payload,'internal_note',internal_note,'partner',partner,'follow_up',follow_up,'assigned_to',assigned_to,'commission',case when public.sc_is_admin() then commission else null end) order by created_at desc),'[]'::jsonb) from (select * from public.sc_requests where public.sc_case_access(id) order by created_at desc limit 500) q
$function$
;
revoke all on function public.sc_cases() from public,anon;
grant execute on function public.sc_cases() to authenticated;
