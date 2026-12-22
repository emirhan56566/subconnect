-- R41: 80 isolated exception checks. All newly generated IDs, no external actions.
begin;
set local search_path=pg_catalog,gewerkora_erp;
create temp table evidence(scenario text,passed int);
do $$ declare j uuid; j2 uuid; a uuid; u uuid; v uuid; p uuid; e uuid; inv uuid; q jsonb; info jsonb; b jsonb; r jsonb; typ text;num int; i int; s int; proof text;
begin
 select user_id into strict a from gewerkora_v2.owner_identity;
 info:='{"type":"inquiry","test":true,"title":"GW-R41-Sonderfall","name":"Testperson Muster","email":"test@example.invalid","region":"Neuwied","sector":"construction","description":"120 m² Fassade streichen","budget_cents":600000}';
 for s in 1..13 loop
 typ:=(array['SOS','Ablehnung','Absage','Unterlagen','Reklamation','Storno','Zahlungsverzug','Übergabe','Mehrere Gewerke','Nachtrag','Postfehler','Rechte','Unterbrechung'])[s];
 num:=case when s in(5,7,9) then 10 else 5 end;
 for i in 1..num loop
 j:=gen_random_uuid();j2:=gen_random_uuid();proof:='Testfall '||typ||' '||i;
 perform manual_case_create_record(j,info||jsonb_build_object('title',proof),a);
 b:=jsonb_build_object('job',j,'kind','incident','data',jsonb_build_object('title',proof,'note',proof,'state','Offen','topic',typ,'due',current_date));
 case s
 when 1 then
 update gewerkora_v2.jobs set kind='sos' where id=j;
 r:=cockpit_run(a,'save',b);
 if not exists(select from gewerkora_v2.case_tasks where job_id=j and due_on=current_date and done_at is null) then raise exception 'missing priority';end if;
 when 2 then
 update gewerkora_v2.jobs set status='rejected' where id=j;
 perform case_list_dispose_record(j,'archive',proof,a);
 begin perform cockpit_run(a,'save',b);raise exception 'archive';exception when others then if sqlerrm<>'Aktive Testakte erforderlich' then raise;end if;end;
 when 3 then
 insert into gewerkora_v2.case_candidates(job_id,name,status,created_by) values(j,'Testbetrieb A','found',a),(j,'Testbetrieb B','found',a);
 r:=cockpit_run(a,'save',b);
 if (select count(*) from gewerkora_v2.case_candidates where job_id=j)<>2 or r->>'task' is null then raise exception 'replacement';end if;
 when 4 then
 r:=cockpit_run(a,'save',b||'{"kind":"document"}');
 if process_state(j)->>'preclose_ready'='true' or r->>'task' is null then raise exception 'missing proof';end if;
 when 5 then
 u:=gen_random_uuid();
 insert into auth.users(id,email) values(u,u::text||'@example.invalid');
 insert into gewerkora_v2.cloud_testers(user_id) values(u);
 insert into gewerkora_v2.test_request_details(job_id,actor,trade,postal_code) values(j,u,'Maler','56566') on conflict(job_id) do update set actor=excluded.actor;
 r:=cockpit_run(u,'submit',b);
 perform cockpit_run(a,'save',r||jsonb_build_object('job',j,'kind','customer','data',jsonb_build_object('title',proof,'note',proof,'state','Erledigt','reply',proof)));
 if cockpit_run(u,'customer',b)#>>'{0,reply}' is distinct from proof then raise exception 'reply';end if;
 when 6 then
 perform case_list_dispose_record(j,'archive',proof,a);
 perform case_list_dispose_record(j,'restore',proof,a);
 if not exists(select from case_list_disposition where job_id=j and state='active') then raise exception 'recovery';end if;
 when 7 then
 insert into fee_plans(job_id,actor_id,payer_side,gross_cents,scope,success_condition,due_condition) values(j,a,'supplier',35000,'Vermittlung','Auftrag','Abnahme');
 inv:=(gewerkora_billing.make_test_document('erp-case-'||j::text,'invoice',35000)).id;
 insert into case_invoices(job_id,plan_id,document_id,actor_id,due_on) select j,id,inv,a,current_date-i from fee_plans where job_id=j;
 if not exists(select from jsonb_array_elements(hub27(a,'overview','{}')->'bills') z where z->>'job'=j::text and (z->>'due')::date<current_date and (z->>'paid')::bigint=0) then raise exception 'aging';end if;
 when 8 then
 u:=gen_random_uuid();v:=gen_random_uuid();
 foreach e in array array[u,v] loop
 insert into auth.users(id,email) values(e,e::text||'@example.invalid');
 insert into gewerkora_v2.staff_members(user_id,display_name,role,active) values(e,'R41 Test','coordinator',true);
 q:=jsonb_build_object('role','Auftragsmanagement','team','West','department','Service','scope','Eigene','enabled',true,'rights',to_jsonb(array_fill('direct'::text,array[35])));
 perform run26(a,'configure',jsonb_build_object('uid',e,'cfg',q,'version',0));
 perform run26(e,'personal','{"body":{"name":"Test","intro":true}}');
 perform run26(e,'quiz','{"role":"Auftragsmanagement","answers":"bac"}');
 perform run26(a,'release',jsonb_build_object('uid',e,'version',1));
 end loop;
 perform run26(a,'assign',jsonb_build_object('uid',u,'job',j,'phase',0));
 perform hub27(a,'handover',jsonb_build_object('id',u,'target',v,'count',1));
 if access26(u,j,1,1) is not null or access26(v,j,1,1) is distinct from 'direct' then raise exception 'handover';end if;
 when 9 then
 perform manual_case_create_record(j2,info||jsonb_build_object('title','Zweites Gewerk '||i),a);
 r:=cockpit_run(a,'save',jsonb_set(b||'{"kind":"dependency"}','{data,target}',to_jsonb(j2)));
 if r->>'task' is null then raise exception 'prerequisite';end if;
 begin perform cockpit_run(a,'save',jsonb_set(b||'{"kind":"dependency"}'||jsonb_build_object('job',j2),'{data,target}',to_jsonb(j)));raise exception 'cycle';exception when others then if sqlerrm<>'Kreis in Aktenverknüpfungen' then raise;end if;end;
 when 10 then
 perform hub27(a,'save',jsonb_build_object('kind','amendment','job',j,'data',jsonb_build_object('title',proof,'due',current_date+i)));
 if not exists(select from gewerkora_v2.case_tasks where job_id=j and title like 'Nachtrag%') then raise exception 'amendment';end if;
 when 11 then
 insert into post29(job,kind,address,subject,body,actor) values(j,'out','mail@example.invalid',proof,proof,a) returning id into p;
 insert into trail29(msg,state,note,actor) values(p,'Intern geprüft',proof,a);
 perform public.gw_dispatch29(p,'reserve',a);
 perform public.gw_dispatch29(p,'finish',a,null,'unknown');
 begin perform public.gw_dispatch29(p,'reserve',a);raise exception 'double';exception when others then if sqlerrm<>'Prüfung fehlt' then raise;end if;end;
 when 12 then
 begin perform cockpit_run(gen_random_uuid(),'save',b);raise exception 'leak';exception when others then if sqlerrm<>'Kein Portalzugriff' then raise;end if;end;
 when 13 then
 begin perform cockpit_run(a,'save',b);raise exception 'interrupted';exception when others then if sqlerrm<>'interrupted' then raise;end if;end;
 if exists(select from cockpit_events where job=j) or exists(select from gewerkora_v2.case_tasks where job_id=j) then raise exception 'partial';end if;
 r:=cockpit_run(a,'save',b);
 if (select count(*) from gewerkora_v2.case_tasks where job_id=j)<>1 then raise exception 'retry';end if;
 end case;
 end loop;
 insert into evidence values(typ,num);
 end loop;
exception when others then raise exception 'Test %: %',proof,sqlerrm;end $$;
select * from evidence;
rollback;
