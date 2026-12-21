-- Staging only. Synthetic accounts, no external messages.
begin;
set local search_path=gewerkora_erp,pg_catalog;
create temp table result26(val jsonb);
do $$ declare a uuid; j uuid:=gen_random_uuid(); r jsonb; e uuid:=gen_random_uuid(); outsider uuid:=gen_random_uuid(); candidate uuid;  c jsonb; st jsonb;k text; b jsonb;begin
select user_id into strict a from gewerkora_v2.owner_identity;
insert into auth.users(id,email) values(e,e::text||'@example.invalid'),(outsider,outsider::text||'@example.invalid');
insert into gewerkora_v2.staff_members(user_id,display_name,role,active) values(e,'R26 Test','coordinator',true),(outsider,'R26 Test2','researcher',true);
r:=manual_case_create_record(j,'{"type":"inquiry","test":true,"title":"GW-R24-E2E-Fassadenanstrich","name":"Testperson Muster","email":"test@example.invalid","region":"Koblenz","sector":"construction","description":"120 m² Fassade streichen","budget_cents":600000}',a);
c:=jsonb_build_object('mail29',true,'role','Abwicklung','team','West','department','Service','scope','Eigene','enabled',true,'rights',to_jsonb(array_fill('direct'::text,array[35])));
perform run26(a,'configure',jsonb_build_object('uid',e,'cfg',c,'version',0));
perform run26(a,'assign',jsonb_build_object('uid',e,'job',j,'phase',0));
perform run26(e,'personal','{"body":{"name":"Test","intro":true}}');
perform run26(e,'quiz','{"role":"Abwicklung","answers":"bac"}');
perform run26(e,'bank','{"body":{"name":"Test","iban":"DE00000000000000000000"}}');
perform run26(a,'verify',jsonb_build_object('uid',e,'accept','yes','body',(select pending from team26 where uid=e)));
perform run26(a,'release',jsonb_build_object('uid',e,'version',1));
perform set_config('request.jwt.claim.sub',e::text,true);
b:=jsonb_build_object('address','sample@example.invalid','ref',j,'subject','Angebot Koblenz','body','Testnachricht','confirmed',true,'due',current_date,
'upload',jsonb_build_object('mime','application/pdf','filename','Muster.pdf','data','JVBERi0xLjQKJSVFT0Y=','sha256',encode(sha256(decode('JVBERi0xLjQKJSVFT0Y=','base64')),'hex')));
r:=public.gw_post29(j,'in',b);
if r->>'task' is null or r->>'file' is null then raise exception 'missing task or file';end if;
perform public.gw_post29(j,'download',jsonb_build_object('file',r->>'file'));
begin perform public.gw_post29(j,'in',b-'upload');raise exception 'duplicate';exception when others then if sqlerrm<>'Nachricht oder Datei bereits erfasst' then raise;end if;end;
c:=public.gw_post29(j,'list');
if jsonb_array_length(c->'messages')<>1 or jsonb_array_length(c->'files')<>1 then raise exception 'count';end if;
st:=jsonb_build_object('id',r->>'id','rev',c#>>'{messages,0,history,0,id}','note','Getestet','confirmed',true,'state','Geprüft');
perform public.gw_post29(j,'state',st);
begin perform public.gw_post29(j,'state',st);raise exception 'stale';exception when others then if sqlerrm<>'Status, Prüfrecht oder Nachweis prüfen' then raise;end if;end;
begin perform public.gw_post29(j,'out',(b-'upload')||jsonb_build_object('file',r->>'file'));raise exception 'unchecked';exception when others then if sqlerrm<>'Anlage erst prüfen' then raise;end if;end;
perform run40(a,'create',jsonb_build_object('job',j,'kind','file40','data',jsonb_build_object('title','Dateitest','note','Testnotiz','file',r->>'file','due',current_date+2)));
perform case_file_write_record(j,'reviewed',jsonb_build_object('file',r->>'file','expected','0','note','Testprüfung','confirmed',true),a);
perform public.gw_post29(j,'out',(b-'upload'-'due')||jsonb_build_object('file',r->>'file','parent',r->>'id'));
candidate:=(select id from post29 where job=j and kind='out');
begin perform public.gw_dispatch29(candidate,'reserve',a);raise exception 'unreviewed';exception when others then if sqlerrm<>'Prüfung fehlt' then raise;end if;end;
insert into trail29(msg,state,note,actor) values(candidate,'Intern geprüft','test',a);
perform cockpit_run(a,'save',jsonb_build_object('job',j,'kind','consent','data','{"title":"Test","channel":"E-Mail","state":"Widerspruch","note":"Testfall"}'::jsonb));
begin perform public.gw_dispatch29(candidate,'reserve',a);raise exception 'bypass';exception when others then if sqlerrm<>'E-Mail für diese Testakte gesperrt' then raise;end if;end;
end $$;select 'Kontaktsperre OK';rollback;
