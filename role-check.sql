begin;
set local search_path=pg_catalog,gewerkora_erp;
do $$ declare j uuid:=gen_random_uuid();a uuid;u uuid;d jsonb;c jsonb;r jsonb; s jsonb; visible int; st jsonb; n int;
begin
 select user_id into strict a from gewerkora_v2.owner_identity;
 perform manual_case_create_record(j,'{"type":"inquiry","test":true,"title":"GW-R32-Rollentest","name":"Testperson Muster","email":"test@example.invalid","region":"Koblenz","sector":"construction","description":"120 m² Fassade streichen","budget_cents":600000}',a);
 for d in select value from jsonb_array_elements('__ROLES__'::jsonb) loop
 u:=gen_random_uuid();
 insert into auth.users(id,email) values(u,u::text||'@example.invalid');
 insert into gewerkora_v2.staff_members(user_id,display_name,role,active) values(u,'Test Rolle','coordinator',true);
 c:=d||'{"enabled":true,"team":"West","department":"Test","scope":"Eigene"}'::jsonb;
 perform run26(a,'configure',jsonb_build_object('uid',u,'cfg',c,'version',0));
 perform run26(a,'assign',jsonb_build_object('uid',u,'job',j,'phase',0));
 perform set_config('request.jwt.claim.sub',u::text,true);
 if access26(u,j,1,1) is not null then raise exception 'early';end if;
 perform public.gw_team_26('personal','{"body":{"name":"Test","intro":true}}');
 perform public.gw_team_26('quiz',jsonb_build_object('role',d->>'role','answers','bac'));
 perform run26(a,'release',jsonb_build_object('uid',u,'version',1));
 select count(*) into visible from jsonb_array_elements_text(d->'rights') x where x<>'none';
 if visible>0 then
 s:=public.gw_team_26('case',jsonb_build_object('job',j));
 if jsonb_array_length(s->'steps')<>visible then raise exception 'count %',d->>'role';end if;
 for st in select value from jsonb_array_elements(s->'steps') loop
 n:=(st->>'ord')::int;
 if st->>'right' is distinct from d->'rights'->>(n-1) or st->>'right'='none' then raise exception 'rights %',n;end if;
 end loop;
 else
 begin perform public.gw_team_26('case',jsonb_build_object('job',j));raise exception 'scope leak';exception when others then if sqlerrm<>'Kein freigegebener Schritt' then raise;end if;end;
 end if;
 begin perform public.gw_post29(j,'list');raise exception 'post';exception when others then if sqlerrm<>'Postzugriff fehlt' then raise;end if;end;
 update gewerkora_v2.staff_members set active=false where user_id=u;
 if access26(u,j,1,1) is not null then raise exception 'revocation';end if;
 end loop;
end $$;
select '17 role presets, release, case visibility, post isolation, deactivation OK' result;
rollback;
