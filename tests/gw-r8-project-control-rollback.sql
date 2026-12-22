DO $test$
DECLARE j uuid;a uuid;r jsonb;e uuid;v text;data jsonb;
BEGIN
 BEGIN
 SELECT x.job_id,x.created_by INTO STRICT j,a FROM gewerkora_v2.case_candidates x JOIN gewerkora_v2.jobs k ON k.id=x.job_id WHERE NOT gewerkora_erp.is_pilot_case(k.id) AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition d WHERE d.job_id=k.id AND d.state<>'active') LIMIT 1;
 data:=jsonb_build_object('confirmed',true,'kind','milestone','state','open','title','SYNTHETIC milestone','due_on',current_date+7,'note','Fiktiver Test');
 r:=gewerkora_erp.project_control_write_record(j,null,'0',data,a);e:=(r->>'entry_id')::uuid;v:=r->>'revision';
 BEGIN PERFORM gewerkora_erp.project_control_write_record(j,e,v,data||'{"state":"resolved"}',a);RAISE EXCEPTION 'Missing proof accepted' USING ERRCODE='P0002';EXCEPTION WHEN OTHERS THEN IF SQLSTATE='P0002' OR SQLERRM<>'Resolution evidence required' THEN RAISE;END IF;END;
 r:=gewerkora_erp.project_control_write_record(j,e,v,data||'{"state":"resolved","evidence":"Fiktiver Nachweis"}',a);
 BEGIN PERFORM gewerkora_erp.project_control_write_record(j,e,v,data,a);RAISE EXCEPTION 'Old revision accepted' USING ERRCODE='P0002';EXCEPTION WHEN OTHERS THEN IF SQLSTATE='P0002' OR SQLERRM<>'Project entry changed' THEN RAISE;END IF;END;
 r:=gewerkora_erp.project_control_read_record(j);
 IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'rows') x WHERE x->>'entry_id'=e::text AND x->>'state'='resolved' AND x->>'versions'='2') THEN RAISE EXCEPTION 'Latest project state missing';END IF;
 RAISE EXCEPTION 'rollback successful fixture' USING ERRCODE='P0003';
 EXCEPTION WHEN SQLSTATE 'P0003' THEN NULL; END;
END $test$;
select count(*) persisted_project_entries,'rollback checks passed' result from gewerkora_erp.project_control_events;