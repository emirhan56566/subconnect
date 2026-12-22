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

perform hub27(a,'overview','{}');
perform set_config('request.jwt.claim.sub',e::text,true);
perform public.gw_team_26('overview');
perform public.gw_team_26('upload','{"mime":"application/pdf","data":"JVBERi0xLjQKJSVFT0Y=","kind":"Vertrag"}');
begin perform public.gw_team_26('upload','{"mime":"image/png","data":"JVBERi0xLjQKJSVFT0Y=","kind":"Test"}');raise exception 'type';exception when others then if sqlerrm<>'Dateiformat oder Größe prüfen' then raise;end if;end;
begin perform public.gw_team_26('upload','{"mime":"application/pdf","data":"JVBERi0xLjQKJSVFT0Y=","kind":"Vertrag"}');raise exception 'duplicate';exception when others then if sqlerrm<>'Nachweis liegt bereits zur Prüfung vor' then raise;end if;end;
begin perform public.gw_work27('overview');raise exception 'staff overview';exception when others then if sqlerrm<>'Eingaben oder Berechtigung prüfen' then raise;end if;end;
r:=hub27(a,'save',jsonb_build_object('kind','exception','job',j,'data',jsonb_build_object('person',e,'title','Testfall','step',4,'level','none','start',current_date,'end',current_date+1)));
if access26(e,j,4,2) is distinct from 'none' or access26(e,j,5,2) is distinct from 'direct' then raise exception 'permission failed';end if;
perform hub27(a,'cancel_access',jsonb_build_object('job',j,'id',r->>'id'));
if access26(e,j,4,2) is distinct from 'direct' then raise exception 'reversion';end if;
perform hub27(e,'save','{"kind":"lesson","data":{"title":"Kosten vergleichen","answer":"c"}}');
perform hub27(a,'detail',jsonb_build_object('job',j));
perform hub27(a,'save',jsonb_build_object('kind','amendment','job',j,'data',jsonb_build_object('title','Mehrbedarf','due',current_date)));
if not exists(select from gewerkora_v2.case_tasks where job_id=j and title like 'Nachtrag%') then raise exception 'missing task';end if;
perform hub27(a,'save',jsonb_build_object('kind','profile','job',j,'data','{"title":"Kundenprofil","client":"West"}'::jsonb));
perform hub27(e,'save','{"kind":"question","data":{"title":"Testfrage"}}');
perform hub27(a,'save','{"kind":"article","data":{"title":"Testfrage","text":"Antwort"}}');
begin perform hub27(e,'detail',jsonb_build_object('job',j));raise exception 'leak';exception when others then if sqlerrm<>'Nur Inhaber' then raise;end if;end;
begin perform hub27(e,'save','{"kind":"article","data":{"title":"abc","text":"Antwort"}}');raise exception 'leak';exception when others then if sqlerrm<>'Eingaben oder Berechtigung prüfen' then raise;end if;end;
perform hub27(a,'overview','{}');
perform run26(a,'configure',jsonb_build_object('uid',outsider,'cfg',c,'version',0));
perform run26(outsider,'personal','{"body":{"name":"Empfänger","intro":true}}');
perform run26(outsider,'quiz','{"role":"Abwicklung","answers":"bac"}');
perform run26(a,'release',jsonb_build_object('uid',outsider,'version',1));
perform hub27(a,'handover',jsonb_build_object('id',e,'target',outsider,'count',1));
if not exists(select from assign26 where job=j and person=outsider) or exists(select from gewerkora_v2.staff_members where user_id=e and active) then raise exception 'handover failed';end if;
end $$;select 'ok' result;rollback;


