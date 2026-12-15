DO $test$
DECLARE j uuid; j2 uuid; a uuid; c uuid; m uuid; c2 uuid; r jsonb; f uuid; b bytea:=convert_to(E'%PDF-1.4\n% synthetic fixture only\n%%EOF','UTF8'); h text;
BEGIN
 BEGIN
 SELECT x.job_id,x.created_by INTO STRICT j,a FROM gewerkora_v2.case_candidates x JOIN gewerkora_v2.jobs k ON k.id=x.job_id WHERE NOT gewerkora_erp.is_pilot_case(k.id) AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition d WHERE d.job_id=k.id AND d.state<>'active') LIMIT 1;
 SELECT k.id INTO STRICT j2 FROM gewerkora_v2.jobs k WHERE k.id<>j AND k.kind IN ('request','sos','direct') AND NOT gewerkora_erp.is_pilot_case(k.id) AND NOT EXISTS(SELECT 1 FROM gewerkora_erp.case_list_disposition d WHERE d.job_id=k.id AND d.state<>'active') LIMIT 1;
 INSERT INTO gewerkora_v2.case_candidates(job_id,name,website,created_by) VALUES(j,'SYNTHETIC R7 '||gen_random_uuid(),'https://fixture.invalid/'||gen_random_uuid(),a) RETURNING id INTO c;
 r:=gewerkora_erp.partner_master_write_record(j,null,'create',jsonb_build_object('confirmed',true,'candidate',c),a);m:=(r->>'master_id')::uuid;
 r:=gewerkora_erp.partner_master_write_record(j2,m,'reuse','{"confirmed":true}'::jsonb,a);c2:=(r->>'candidate_id')::uuid;
 IF NOT EXISTS(SELECT 1 FROM gewerkora_v2.case_candidates WHERE id=c2 AND job_id=j2 AND status='found') THEN RAISE EXCEPTION 'Reuse failed';END IF;
 PERFORM gewerkora_erp.partner_master_write_record(null,m,'contact','{"confirmed":true,"name":"Fiktiv","email":"fixture@example.invalid"}'::jsonb,a);
 PERFORM gewerkora_erp.partner_master_write_record(null,m,'certificate',jsonb_build_object('confirmed',true,'name','Fiktiver Nachweis','checked_on',current_date,'status','recorded','evidence','Testquelle'),a);
 PERFORM gewerkora_erp.partner_master_write_record(j,m,'rating','{"confirmed":true,"score":4,"note":"Fiktive Zusammenarbeit"}'::jsonb,a);
 r:=gewerkora_erp.partner_master_read_record(j,'',m);IF jsonb_array_length(r->'detail'->'entries')<>3 OR jsonb_array_length(r->'detail'->'cases')<>2 THEN RAISE EXCEPTION 'Master evidence missing';END IF;
 BEGIN PERFORM gewerkora_erp.partner_master_write_record(j2,m,'reuse','{"confirmed":true}'::jsonb,a);RAISE EXCEPTION 'Duplicate unexpectedly accepted' USING ERRCODE='P0002';EXCEPTION WHEN OTHERS THEN IF SQLSTATE='P0002' OR SQLERRM<>'Already linked' THEN RAISE;END IF;END;
 h:=encode(extensions.digest(b,'sha256'),'hex');
 r:=gewerkora_erp.case_file_write_record(j,'upload',jsonb_build_object('confirmed',true,'filename','fixture.pdf','mime','application/pdf','category','email_attachment','candidate',c,'note','Fiktive Datei','sha256',h,'data',encode(b,'base64')),a);f:=(r->>'file_id')::uuid;
 r:=gewerkora_erp.case_file_read_record(j,f);IF r->>'sha256'<>h OR decode(r->>'data','base64')<>b THEN RAISE EXCEPTION 'File integrity failed';END IF;
 BEGIN PERFORM gewerkora_erp.case_file_read_record(j2,f);RAISE EXCEPTION 'Cross case read unexpectedly accepted' USING ERRCODE='P0002';EXCEPTION WHEN OTHERS THEN IF SQLSTATE='P0002' OR SQLERRM<>'File unavailable' THEN RAISE;END IF;END;
 PERFORM gewerkora_erp.case_file_write_record(j,'reviewed',jsonb_build_object('confirmed',true,'file',f,'expected','0','note','Fiktive Prüfung'),a);
 r:=gewerkora_erp.case_file_read_record(j,null);IF NOT EXISTS(SELECT 1 FROM jsonb_array_elements(r->'rows') x WHERE x->>'id'=f::text AND x->>'state'='reviewed') THEN RAISE EXCEPTION 'File review failed';END IF;
 RAISE EXCEPTION 'All synthetic R7 checks passed; rollback fixture' USING ERRCODE='P0003';
 EXCEPTION WHEN SQLSTATE 'P0003' THEN NULL; END;
END $test$;
select (select count(*) from gewerkora_erp.partner_master) as persisted_masters,(select count(*) from gewerkora_erp.case_file_archive) as persisted_files,'synthetic rollback fixture passed' as outcome;