DO $test$
DECLARE j uuid; c uuid; a uuid; o uuid; v bigint; n int; pos jsonb; r jsonb; other uuid;
BEGIN
 BEGIN
 SELECT x.job_id,x.id,x.created_by,l.id,jsonb_array_length(l.payload->'positions') INTO STRICT j,c,a,v,n
 FROM gewerkora_v2.case_candidates x JOIN LATERAL(SELECT id,payload FROM gewerkora_erp.lv_versions WHERE job_id=x.job_id ORDER BY id DESC LIMIT 1)l ON true
 WHERE jsonb_array_length(l.payload->'positions')>0 AND NOT gewerkora_erp.is_pilot_case(x.job_id) AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition d WHERE d.job_id=x.job_id AND d.state<>'active') LIMIT 1;
 INSERT INTO gewerkora_erp.received_offers(id,job_id,candidate_id,reference,received_on,valid_until,amount_cents,basis,start_on,end_on,description,source_note,actor_id) VALUES(gen_random_uuid(),j,c,'SYNTHETIC-R8',current_date,current_date+30,100000,'gross',current_date+1,current_date+7,'Fiktiv','Rollback fixture',a) RETURNING id INTO o;
 SELECT jsonb_agg(jsonb_build_object('position',i,'status','included','price','10.00','note','Fiktiv')) INTO pos FROM generate_series(1,n)i;
 r:=gewerkora_erp.lv_received_offer_save_record(j,o,v,0,pos,a);
 IF r->>'recorded'<>'true' OR NOT EXISTS(SELECT 1 FROM gewerkora_erp.lv_received_offer_reviews WHERE offer_id=o AND positions=pos) THEN RAISE EXCEPTION 'Save failed';END IF;
 BEGIN PERFORM gewerkora_erp.lv_received_offer_save_record(j,o,v,0,pos,a);RAISE EXCEPTION 'Stale review accepted' USING ERRCODE='P0002';EXCEPTION WHEN OTHERS THEN IF SQLSTATE='P0002' OR SQLERRM<>'Offer comparison changed' THEN RAISE;END IF;END;
 IF (gewerkora_erp.customer_history_record(gen_random_uuid())->>'total')::int<>0 THEN RAISE EXCEPTION 'Unexpected customer history';END IF;
 RAISE EXCEPTION 'rollback successful fixture' USING ERRCODE='P0003';
 EXCEPTION WHEN SQLSTATE 'P0003' THEN NULL; END;
END $test$;
select (select count(*) from gewerkora_erp.lv_received_offer_reviews) persisted_reviews,'rollback checks passed' result;