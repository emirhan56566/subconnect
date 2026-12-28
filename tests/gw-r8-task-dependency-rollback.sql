DO $test$
DECLARE j uuid; a uuid; t uuid; p uuid; r jsonb; rev text;
BEGIN
 BEGIN
 SELECT x.id,c.created_by INTO STRICT j,a FROM gewerkora_v2.jobs x JOIN gewerkora_v2.case_candidates c ON c.job_id=x.id WHERE NOT gewerkora_erp.is_pilot_case(x.id) AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition d WHERE d.job_id=x.id AND d.state<>'active') LIMIT 1;
 INSERT INTO gewerkora_v2.case_tasks(job_id,title,created_by) VALUES(j,'SYNTHETIC-R8 dependent',a) RETURNING id INTO t;
 INSERT INTO gewerkora_v2.case_tasks(job_id,title,created_by) VALUES(j,'SYNTHETIC-R8 prerequisite',a) RETURNING id INTO p;
 r:=gewerkora_erp.task_dependency_write_record(j,t,p,'0',true,'Synthetic test',a);rev:=r->>'revision';
 BEGIN PERFORM gewerkora_erp.task_dependency_write_record(j,p,t,'0',true,'Synthetic cycle',a);RAISE EXCEPTION 'Cycle accepted' USING ERRCODE='P0002';EXCEPTION WHEN OTHERS THEN IF SQLSTATE='P0002' OR SQLERRM<>'Circular dependency' THEN RAISE;END IF;END;
 BEGIN UPDATE gewerkora_v2.case_tasks SET done_at=now() WHERE id=t;RAISE EXCEPTION 'Completion accepted' USING ERRCODE='P0002';EXCEPTION WHEN OTHERS THEN IF SQLSTATE='P0002' OR SQLERRM<>'Open prerequisite tasks' THEN RAISE;END IF;END;
 UPDATE gewerkora_v2.case_tasks SET done_at=now() WHERE id=p;
 UPDATE gewerkora_v2.case_tasks SET done_at=now() WHERE id=t;
 BEGIN UPDATE gewerkora_v2.case_tasks SET done_at=null WHERE id=p;RAISE EXCEPTION 'Reopen accepted' USING ERRCODE='P0002';EXCEPTION WHEN OTHERS THEN IF SQLSTATE='P0002' OR SQLERRM<>'Reopen dependent task first' THEN RAISE;END IF;END;
 UPDATE gewerkora_v2.case_tasks SET done_at=null WHERE id=t;
 UPDATE gewerkora_v2.case_tasks SET done_at=null WHERE id=p;
 PERFORM gewerkora_erp.task_dependency_write_record(j,t,p,rev,false,'Synthetic removal',a);
 UPDATE gewerkora_v2.case_tasks SET done_at=now() WHERE id=t;
 RAISE EXCEPTION 'rollback successful fixture' USING ERRCODE='P0003';
 EXCEPTION WHEN SQLSTATE 'P0003' THEN NULL; END;
END $test$;
select count(*) persisted_dependencies,'rollback checks passed' result from gewerkora_erp.task_dependency_events;