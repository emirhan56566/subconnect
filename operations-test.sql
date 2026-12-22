begin;
set local search_path=pg_catalog,gewerkora_erp;
do $$ declare a uuid;j uuid:=gen_random_uuid();r jsonb;x uuid:=gen_random_uuid();
begin
 select user_id into strict a from gewerkora_v2.owner_identity;
 if has_function_privilege('authenticated','gewerkora_erp.cockpit_indicators()','execute') then raise exception 'internal access';end if;
 perform set_config('request.jwt.claim.sub',x::text,true);
 begin perform public.gw_insights('search','{"query":"ab"}');raise exception 'foreign';exception when others then if sqlerrm<>'Inhaberzugriff erforderlich' then raise;end if;end;
 perform set_config('request.jwt.claim.sub',a::text,true);
 begin perform public.gw_insights('overview');raise exception 'lease';exception when others then if sqlerrm='lease' then raise;end if;end;
 perform manual_case_create_record(j,'{"type":"inquiry","test":true,"title":"GW-R30-Controlling","name":"Testperson Muster","email":"test@example.invalid","region":"Koblenz","sector":"construction","description":"120 m² Fassade streichen","budget_cents":600000}',a);
 insert into fee_plans(job_id,actor_id,payer_side,gross_cents,scope,success_condition,due_condition) values(j,a,'supplier',35000,'Vermittlung','Auftrag','Abnahme');
 r:=cockpit_indicators();
 if not exists(select from jsonb_array_elements(r->'fees') f where f->>'job'=j::text and f->>'cents'='35000') then raise exception 'fee';end if;
end $$;
select 'owner checks and fee reporting OK' result;
rollback;
