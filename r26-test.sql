-- Staging only. Synthetic accounts, no external messages.
begin;
set local search_path=gewerkora_erp,pg_catalog;
create temp table result26(val jsonb);
do $$ declare a uuid; j uuid:=gen_random_uuid(); r jsonb; e uuid:=gen_random_uuid(); outsider uuid:=gen_random_uuid(); candidate uuid;  c jsonb; st jsonb;k text; b jsonb;begin
select user_id into strict a from gewerkora_v2.owner_identity;
insert into auth.users(id,email) values(e,e::text||'@example.invalid'),(outsider,outsider::text||'@example.invalid');
insert into gewerkora_v2.staff_members(user_id,display_name,role,active) values(e,'R26 Test','coordinator',true),(outsider,'R26 Test2','researcher',true);
r:=manual_case_create_record(j,'{"type":"inquiry","test":true,"title":"GW-R24-E2E-Fassadenanstrich","name":"Testperson Muster","email":"test@example.invalid","region":"Koblenz","sector":"construction","description":"120 m² Fassade streichen","budget_cents":600000}',a);
c:=jsonb_build_object('role','Abwicklung','team','West','department','Service','scope','Eigene','enabled',true,'rights',to_jsonb(array_fill('direct'::text,array[35])));
perform run26(a,'configure',jsonb_build_object('uid',e,'cfg',c,'version',0));
perform run26(a,'assign',jsonb_build_object('uid',e,'job',j,'phase',0));
perform run26(e,'personal','{"body":{"name":"Test","intro":true}}');
perform run26(e,'quiz','{"role":"Abwicklung","answers":"bac"}');
perform run26(e,'bank','{"body":{"name":"Test","iban":"DE00000000000000000000"}}');
perform run26(a,'verify',jsonb_build_object('uid',e,'accept','yes','body',(select pending from team26 where uid=e)));
perform run26(a,'release',jsonb_build_object('uid',e,'version',1));
begin perform run26(outsider,'case',jsonb_build_object('job',j));raise exception 'leak';exception when others then if sqlerrm<>'Keine Zuweisung' then raise;end if;end;
r:=run26(e,'case',jsonb_build_object('job',j));
if jsonb_array_length(r->'steps')<>35 then raise exception 'missing steps';end if;
insert into result26 values(jsonb_build_object('budget',r->'budget','overview',jsonb_array_length(run26(e,'overview','{}')->'jobs'),'steps',jsonb_array_length(r->'steps')));
r:=lv_save_record(j,0,'{"description":"Fassade streichen","location":"Koblenz","materials":"Fassadenfarbe","conditions":"trocken","responsibilities":"Betrieb","options":"","exclusions":"Dach","start":"","end":"","questions":"","internal_notes":"","positions":[{"trade":"Maler","title":"Fassade","description":"Anstrich","quantity":"120","unit":"m²"}]}',a);
r:=budget_record(j,0,jsonb_build_object('mode','fixed','min_cents',600000,'basis','gross','start',current_date+10,'end',current_date+14,'timing','fixed','confirmed',true,'confirmed_on',current_date,'reason','Testabstimmung am Telefon'),true,a);
foreach k in array array['customer_review','scope_review','lv_review','lv_customer','lv_approved','qualification_review','response','compare','decision','contract_review','schedule','monitor','support','success','commission'] loop
select x into st from jsonb_array_elements(process_state(j)->'steps') x where x->>'key'=k;
if (st->>'eligible')::boolean and not(st->>'done')::boolean and not(st->>'pilot_block')::boolean then select jsonb_object_agg(f->>0,case f->>2 when 'date' then to_jsonb(current_date) when 'check' then 'true'::jsonb when 'candidate' then to_jsonb(candidate) when 'offer' then (select to_jsonb(id) from received_offers where job_id=j limit 1) when 'choice' then case when f->>0='resolution' then '"Nicht erforderlich"'::jsonb else f->3->0 end when 'positions' then '[{"index":0,"checked":true,"note":"Testposition"}]'::jsonb when 'percent' then '100'::jsonb else '"Fiktiver Nachweis R25 Testlauf"'::jsonb end) into r from jsonb_array_elements(process_work_fields()->k) f;
b:=jsonb_build_object('job',j,'body',jsonb_build_object('key',k,'hash',st->>'hash','mode','review','data',r||'{"confirmed":true}'::jsonb));
perform run26(e,'write',b);end if;end loop;
insert into result26 values(process_state(j)->'step_done');
update team26 set cfg=jsonb_set(cfg,'{rights,3}','"submit"') where uid=e;
select value into st from jsonb_array_elements(process_state(j)->'steps') where value->>'key'='customer_review';
b:=jsonb_build_object('job',j,'body',jsonb_build_object('mode','note','key','customer_review','hash',st->>'hash','data','{"confirmed":true,"note":"Testprüfung"}'::jsonb));
perform run26(e,'write',b);
b:=jsonb_build_object('id',(select id from queue26 where person=e),'accept','yes');
begin perform run26(e,'decide',b);raise exception 'self approved';exception when others then if sqlerrm<>'Keine Selbstfreigabe' then raise;end if;end;
perform run26(a,'decide',b);
update gewerkora_v2.staff_members set active=false where user_id=e;
begin perform run26(e,'overview','{}');raise exception 'not revoked';exception when others then if sqlerrm<>'Kein Teamzugriff' then raise;end if;end;
insert into result26 values('{"approval":true,"revoked":true}'::jsonb);
end $$;select * from result26;

rollback;
