-- Rollback-only: uses existing staged public inventory; no lasting job, source or policy mutation.
begin;
do $$
declare src uuid; item uuid; base_count bigint; changed_count bigint; result jsonb; was text; reasons text; unknown uuid;
begin
 select id into src from gewerkora_v2.sources where name='TED';
 select job_id into item from gewerkora_v2.publication_decisions where source_id=src and decision='allowed' limit 1;
 if src is null or item is null then raise exception 'TED fixture required';end if;
 select count(*) into base_count from gewerkora_v2.publication_decisions where decision='allowed';
 result:=public.gw_v32_catalog(null,1,'{}');
 if result->>'access'<>'free' or (result->>'total')::bigint<>base_count or jsonb_array_length(result->'items')=0 then raise exception 'Catalog mismatch';end if;
 if exists(select 1 from jsonb_array_elements(result->'items') x where nullif(x->>'attribution','') is null or nullif(x->>'terms_url','') is null) then raise exception 'Missing credit';end if;
 update gewerkora_v2.source_policies set state='paused' where source_id=src;
 if exists(select 1 from gewerkora_v2.publication_decisions where source_id=src and decision='allowed') then raise exception 'Pause bypass';end if;
 if (public.gw_v32_catalog(null,1,'{}')->>'total')::bigint>=base_count then raise exception 'Catalog bypass';end if;
 update gewerkora_v2.source_policies set state='active',review_due_at=now()-interval '1 second' where source_id=src;
 if (select decision from gewerkora_v2.publication_decisions where job_id=item)<>'review_due' then raise exception 'Review expiry bypass';end if;
 update gewerkora_v2.source_policies set review_due_at=now()+interval '1 day' where source_id=src;
 insert into gewerkora_v2.source_job_holds(job_id,actor,reason) values(item,gen_random_uuid(),'Rollback test withdrawal');
 if (select decision from gewerkora_v2.publication_decisions where job_id=item)<>'withdrawn_or_hold' then raise exception 'Hold bypass';end if;
 delete from gewerkora_v2.source_job_holds where job_id=item;
 update gewerkora_v2.jobs set source_url='https://invalid.example/' where id=item;
 if (select decision from gewerkora_v2.publication_decisions where job_id=item)<>'invalid_original_link' then raise exception 'URL bypass';end if;
 if exists(select 1 from gewerkora_v2.publication_decisions where source='BOAMP' and decision='allowed' and (source_file_name is null or source_file_date is null)) then raise exception 'BOAMP provenance bypass';end if;
 if exists(select 1 from gewerkora_v2.publication_decisions where source in ('simap.ch','AT Kerndaten','CanadaBuys','DTVP') and decision='allowed') then raise exception 'Blocked source bypass';end if;
 if exists(select 1 from gewerkora_v2.source_policies where allow_email) then raise exception 'Email was enabled';end if;
 if has_table_privilege('anon','gewerkora_v2.source_policies','select') or has_table_privilege('authenticated','gewerkora_v2.source_policies','select') or has_table_privilege('authenticated','gewerkora_v2.publication_decisions','select') then raise exception 'Private rule disclosure';end if;
 if has_function_privilege('anon','public.gw_erp_source_center(text,jsonb)','execute') or has_function_privilege('authenticated','public.gw_v32_catalog(uuid,integer,jsonb)','execute') then raise exception 'Public RPC bypass';end if;
 insert into gewerkora_v2.sources(name,source_type,enabled,allow_display) values('ROLLBACK no policy','information',true,true) returning id into unknown;
 update gewerkora_v2.jobs set source_id=unknown where id=item;
 if (select decision from gewerkora_v2.publication_decisions where job_id=item)<>'no_policy' then raise exception 'Unknown source bypass';end if;
 begin
  perform public.gw_erp_source_center('read','{}');
  raise exception 'Unauthenticated owner read succeeded';
 exception when insufficient_privilege then null;end;
 raise notice 'Source gate tests passed';
end $$;
select 'source gate tests passed' as outcome;
rollback;
