DO $test$
DECLARE j uuid; a uuid; u uuid:=gen_random_uuid(); doc uuid:=gen_random_uuid(); ver bigint; share uuid; r jsonb;
BEGIN
 BEGIN
 SELECT x.id,c.created_by INTO STRICT j,a FROM gewerkora_v2.jobs x JOIN gewerkora_v2.case_candidates c ON c.job_id=x.id WHERE NOT gewerkora_erp.is_pilot_case(x.id) AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition d WHERE d.job_id=x.id AND d.state<>'active') LIMIT 1;
 INSERT INTO auth.users(id,email,email_confirmed_at,created_at,updated_at,role,aud) VALUES(u,'synthetic-r8-'||u||'@example.invalid',now(),now(),now(),'authenticated','authenticated');
 INSERT INTO gewerkora_v2.customer_profiles(user_id,display_name,phone) VALUES(u,'SYNTHETIC-R8','');
 INSERT INTO gewerkora_v2.cloud_testers(user_id) VALUES(u);
 INSERT INTO gewerkora_v2.test_request_details(job_id,actor,trade,postal_code,customer_type,requested_start,urgency,latest_start_local) VALUES(j,u,'Elektro','56068','Privatperson','Flexibel','','') ON CONFLICT(job_id) DO UPDATE SET actor=excluded.actor;
 IF (gewerkora_erp.customer_history_record(u)->>'total')::int<>1 THEN RAISE EXCEPTION 'Customer history wrong';END IF;
 INSERT INTO gewerkora_erp.order_doc_versions(document_id,job_id,kind,title,body,state,actor_id) VALUES(doc,j,'scope_description','SYNTHETIC-R8','Fiktive Leistungsbeschreibung','reviewed',a) RETURNING id INTO ver;
 r:=gewerkora_erp.portal_docs_owner_write_record(j,ver,null,'share',a);share:=(r->>'id')::uuid;
 IF jsonb_array_length(gewerkora_erp.portal_docs_customer_record(j,u)->'rows')<>1 OR jsonb_array_length(gewerkora_erp.portal_docs_customer_record(j,gen_random_uuid())->'rows')<>0 THEN RAISE EXCEPTION 'Customer isolation failed';END IF;
 r:=gewerkora_erp.portal_docs_customer_write_record(j,share,'question','Fiktive Rückfrage','0',u);
 IF r->>'recorded'<>'true' THEN RAISE EXCEPTION 'Response failed';END IF;
 IF jsonb_array_length(gewerkora_erp.portal_docs_owner_record(j)->'shares'->0->'responses')<>1 THEN RAISE EXCEPTION 'Owner response missing';END IF;
 INSERT INTO gewerkora_erp.order_doc_versions(document_id,job_id,kind,title,body,state,actor_id) VALUES(doc,j,'scope_description','SYNTHETIC-R8','Korrigierter fiktiver Text','draft',a);
 IF gewerkora_erp.portal_doc_share_current(share) OR jsonb_array_length(gewerkora_erp.portal_docs_customer_record(j,u)->'rows')<>0 THEN RAISE EXCEPTION 'Stale share visible';END IF;
 RAISE EXCEPTION 'rollback successful fixture' USING ERRCODE='P0003';
 EXCEPTION WHEN SQLSTATE 'P0003' THEN NULL; END;
END $test$;
select (select count(*) from gewerkora_erp.portal_document_shares) persisted_shares,(select count(*) from gewerkora_v2.customer_profiles) persisted_profiles,'rollback checks passed' result;