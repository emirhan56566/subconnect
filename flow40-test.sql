-- Staging only. Synthetic accounts, no external messages.
begin;
set local search_path=gewerkora_erp,pg_catalog;
create temp table result26(val jsonb);
do $$ declare a uuid; j uuid:=gen_random_uuid(); r jsonb; e uuid:=gen_random_uuid(); outsider uuid:=gen_random_uuid(); candidate uuid;  c jsonb; st jsonb;k text; doc jsonb; n int; action text; pass int; b jsonb;begin
select user_id into strict a from gewerkora_v2.owner_identity;
insert into auth.users(id,email) values(outsider,outsider::text||'@example.invalid');
insert into gewerkora_v2.staff_members(user_id,display_name,role,active) values(outsider,'R26 Test2','researcher',true);
r:=manual_case_create_record(j,'{"type":"inquiry","test":true,"title":"GW-R24-E2E-Fassadenanstrich","name":"Testperson Muster","email":"test@example.invalid","region":"Koblenz","sector":"construction","description":"120 m² Fassade streichen","budget_cents":600000}',a);
c:=jsonb_build_object('finance28',true,'role','Auftragsmanagement','team','West','department','Service','scope','Eigene','enabled',true,'rights',to_jsonb(array_fill('direct'::text,array[35])));
b:=invite_manage(a,'send',jsonb_build_object('name','Test Rolle','email',e::text||'@example.invalid','cfg',c||'{"type":"Angestellt"}'::jsonb));
perform public.gw_staff_dispatch('prepare',repeat('c',64),(b->>'id')::uuid);
perform public.gw_staff_dispatch('sent',repeat('c',64),(b->>'id')::uuid);
perform public.gw_staff_dispatch('resolve',repeat('c',64));
insert into auth.users(id,email,email_confirmed_at,created_at,raw_app_meta_data) values(e,e::text||'@example.invalid',now(),now(),jsonb_build_object('gw_invite',b->>'id'));
perform public.gw_staff_dispatch('finish',repeat('c',64),null,e);
perform run26(a,'configure',jsonb_build_object('uid',e,'cfg',c,'version',1));
perform run26(a,'assign',jsonb_build_object('uid',e,'job',j,'phase',0));
perform run26(e,'personal','{"body":{"name":"Test","intro":true}}');
perform run26(e,'quiz','{"role":"Auftragsmanagement","answers":"bac"}');
perform run26(e,'bank','{"body":{"name":"Test","iban":"DE00000000000000000000"}}');
perform run26(a,'verify',jsonb_build_object('uid',e,'accept','yes','body',(select pending from team26 where uid=e)));
perform run26(a,'release',jsonb_build_object('uid',e,'version',2));
r:=run40(a,'create',jsonb_build_object('job',j,'kind','change40','data',jsonb_build_object('title','Mehrarbeit','note','Test Muster','person',e,'cents',300,'due',current_date+4)));
perform run40(e,'review',r||'{"ver":1,"state":"Freigegeben","proof":"Test geprüft"}');
r:=run40(a,'create',jsonb_build_object('job',j,'kind','part40','data',jsonb_build_object('title','Vorarbeit','note','Test Muster','cents',100,'due',current_date+2)));
perform run40(a,'finish',r||'{"ver":1,"state":"Erledigt","proof":"Test geprüft"}');
begin perform run26(outsider,'case',jsonb_build_object('job',j));raise exception 'leak';exception when others then if sqlerrm<>'Keine Zuweisung' then raise;end if;end;
r:=run26(e,'case',jsonb_build_object('job',j));
if jsonb_array_length(r->'steps')<>35 then raise exception 'missing steps';end if;

perform set_config('request.jwt.claim.sub',e::text,true);
insert into gewerkora_v2.case_tasks(job_id,created_by,title,due_on) values(j,e,'Testaufgabe',current_date);
begin perform public.gw_staff28(j,30,'{"confirmed":true}');raise exception 'early';exception when others then if sqlerrm='early' then raise;end if;end;
for pass in 1..50 loop

 select value into st from jsonb_array_elements(process_state(j)->'steps') where value->>'done'='false' order by case value->>'key' when 'lv_created' then 0 when 'budget_review' then 1 when 'capacity' then 13 when 'qualification_review' then 13 when 'offers' then 16 when 'response' then 15 else (value->>'ord')::int end, (value->>'ord')::int desc limit 1;
 exit when not found;
 k:=st->>'key';n:=(st->>'ord')::int;action:=null; r:='{}';
 raise notice 'step % %',n,k;
 case
 when k='lv_created' then action:='lv'; r:='{"description":"Fassade streichen","location":"Koblenz","materials":"Fassadenfarbe","conditions":"trocken","responsibilities":"Betrieb","options":"","exclusions":"Dach","start":"","end":"","questions":"","internal_notes":"","positions":[{"trade":"Maler","title":"Fassade","description":"Anstrich","quantity":"120","unit":"m²"}]}'::jsonb||'{"revision":0}';
 when k='budget_review' then action:='budget';r:=jsonb_build_object('mode','fixed','min_cents',600000,'basis','gross','start',current_date+10,'end',current_date+14,'timing','fixed','confirmed',true,'confirmed_on',current_date,'reason','Testabstimmung am Telefon')||'{"revision":0}';
 when k='candidates' then action:='candidate';r:='{"name":"Firma Test"}';
 when k='capacity' then action:='capacity';r:=jsonb_build_object('candidate',candidate,'evidence','Testnachweis','capacity_note','Zeit vorhanden');
 when k='contacted' then action:='contact';r:=jsonb_build_object('candidate',candidate,'date',current_date,'result','Testkontakt','channel','Telefon');
 when k='offers' then action:='offer';r:=jsonb_build_object('id',gen_random_uuid(),'candidate',candidate,'date',current_date,'reference','Testangebot','description','Aussenanstrich','source_note','Testakte','amount_cents',550000,'basis','gross','valid_until',current_date+30);
 when k='order_number' then action:='convert';
 when k='fee' then action:='fee';r:='{"gross_cents":35000,"payer_side":"supplier","scope":"Vermittlung","success_condition":"Auftrag","due_condition":"Abnahme"}';
 when k='schedule' and not exists(select from process_schedules where job_id=j) then action:='plan';r:=jsonb_build_object('start',current_date+10,'end',current_date+14,'amount_cents',550000);
 when k='proof' and not exists(select from quality_records where job_id=j and kind='acceptance') then action:='acceptance';r:=jsonb_build_object('start',current_date-2,'end',current_date,'customer','Testbestätigung','protocol','Test Abnahme','photos','Akte Testbilder','defects','Keine','deviation','Kunde zog Termin vor');
 when k='report' and not exists(select from quality_records where job_id=j and kind='final') then action:='final';r:='{"feedback":"Gut","margin":"250 Euro","archive":"Archiv R25","followup":"Kein Folgeauftrag"}';
 when k in ('contract_review','proof','report') and coalesce(public.gw_team_26('case',jsonb_build_object('job',j))->k->>'state','draft')='draft' then
 doc:=public.gw_team_26('case',jsonb_build_object('job',j))->k;
 if doc->>'id' is null then action:='generate';else
 r:=jsonb_build_object('confirmed',true,'revision',doc->>'id','document',doc->>'document');
 perform public.gw_team_26('write',jsonb_build_object('job',j,'body',jsonb_build_object('key',k,'hash',st->>'hash','mode','preview','data',r)));
 action:='checkdoc';end if;
 when n between 27 and 30 then
 perform public.gw_staff28(j,n,jsonb_build_object('doc',process_state(j)#>>'{invoice,id}','amount',35000,'note','Testlauf R28','confirmed',true,'hash',st->>'hash'));continue;
 when n=32 then
 perform public.gw_staff28(j,32,jsonb_build_object('task',public.gw_staff28(j,32)#>>'{0,id}','note','Aufgabe geprüft','confirmed',true,'hash',st->>'hash'));continue;
 when n=34 then action:='finish';
 when n=35 then action:='close';
 when st->>'mode'='manual' then action:='review';
 select jsonb_object_agg(f->>0,case f->>2 when 'date' then to_jsonb(current_date) when 'check' then 'true'::jsonb when 'candidate' then to_jsonb(candidate) when 'offer' then (select to_jsonb(id) from received_offers where job_id=j limit 1) when 'choice' then case when f->>0='resolution' then '"Nicht erforderlich"'::jsonb else f->3->0 end when 'positions' then '[{"index":0,"checked":true,"note":"Testposition"}]'::jsonb when 'percent' then '100'::jsonb else '"Fiktiver Nachweis R25 Testlauf"'::jsonb end) into r from jsonb_array_elements(process_work_fields()->k) f;

 else raise exception 'Kein Weg für %',k;end case;
 perform public.gw_team_26('write',jsonb_build_object('job',j,'body',jsonb_build_object('key',k,'hash',st->>'hash','mode',action,'data',r||'{"confirmed":true}'::jsonb)));
 select id into candidate from gewerkora_v2.case_candidates where job_id=j limit 1;
end loop;
r:=process_state(j);
if r->>'closed' is distinct from 'true' or r->>'step_done'<>'35' then raise exception 'Abschluss fehlt %',k;end if;
insert into result26 values(jsonb_build_object('steps',r->'step_done','phases',r->'phase_done','closed',r->'closed'));
exception when others then raise exception 'Step % / % / %: %',n,k,action,sqlerrm;end $$;
select * from result26;rollback;
