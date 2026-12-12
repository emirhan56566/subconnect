do $$
declare o uuid; b uuid:=gen_random_uuid(); s uuid:=gen_random_uuid(); x uuid:=gen_random_uuid(); bc uuid; sc uuid; xc uuid; j uuid; f uuid; v jsonb; blocked boolean;
begin
 select user_id into strict o from gewerkora_v2.owner_identity;
 begin
 insert into auth.users(id,email,email_confirmed_at,is_anonymous) values(b,'gw310-buyer@example.invalid',now(),false),(s,'gw310-supplier@example.invalid',now(),false),(x,'gw310-other@example.invalid',now(),false);
 set local role service_role;
 perform public.gw_v310_customer(o,'enable','{"email":"gw310-buyer@example.invalid"}');
 perform public.gw_v310_customer(o,'enable','{"email":"gw310-supplier@example.invalid"}');
 perform public.gw_v310_customer(o,'enable','{"email":"gw310-other@example.invalid"}');
 bc:=(public.gw_v2_dispatch(b,'register','{"name":"Fiktiver Auftraggeber","sector":"cleaning","region":"Koblenz","email":"gw310-buyer@example.invalid"}')->>'id')::uuid;
 sc:=(public.gw_v2_dispatch(s,'register','{"name":"Fiktiver Fachbetrieb","sector":"cleaning","region":"Koblenz","email":"gw310-supplier@example.invalid"}')->>'id')::uuid;
 xc:=(public.gw_v2_dispatch(x,'register','{"name":"Fiktiver anderer Betrieb","sector":"transport","region":"Berlin","email":"gw310-other@example.invalid"}')->>'id')::uuid;
 blocked:=false;begin perform public.gw_v2_dispatch(b,'approve_company',jsonb_build_object('id',bc));exception when others then blocked:=true;end;if not blocked then raise exception 'self approval accepted';end if;
 perform public.gw_v2_dispatch(o,'approve_company',jsonb_build_object('id',bc));
 perform public.gw_v2_dispatch(o,'approve_company',jsonb_build_object('id',sc));
 perform public.gw_v2_dispatch(o,'approve_company',jsonb_build_object('id',xc));
 j:=(public.gw_v2_dispatch(b,'submit','{"title":"Fiktiver Abnahmetest","sector":"cleaning","region":"Koblenz","description":"Synthetische Leistungsbeschreibung","budget_cents":500000}')->>'id')::uuid;
 if exists(select 1 from jsonb_array_elements(public.gw_v2_public_jobs()) z where z->>'id'=j::text) then raise exception 'pending leaked';end if;
 perform public.gw_v2_dispatch(o,'publish',jsonb_build_object('id',j,'fee_bps',500));
 if not exists(select 1 from jsonb_array_elements(public.gw_v2_public_jobs()) z where z->>'id'=j::text) then raise exception 'published missing';end if;
 if not exists(select 1 from jsonb_array_elements(public.gw_v2_dispatch(s,'notifications','{}')) z where z->>'job_id'=j::text) then raise exception 'notification missing';end if;
 f:=(public.gw_v2_dispatch(s,'offer',jsonb_build_object('id',j,'amount_cents',500000,'description','Fiktives Angebot','terms_version','STAGING-v1','accept',true))->>'id')::uuid;
 if jsonb_array_length(public.gw_v2_dispatch(x,'detail',jsonb_build_object('id',j))->'offers')<>0 then raise exception 'offer leaked';end if;
 perform public.gw_v2_dispatch(b,'select',jsonb_build_object('id',j,'offer_id',f,'evidence','Synthetische Auswahl'));
 perform public.gw_v2_dispatch(o,'approve_award',jsonb_build_object('id',j));
 perform public.gw_v2_dispatch(b,'confirm',jsonb_build_object('id',j,'side','buyer','evidence','Synthetischer Vertragstest'));
 perform public.gw_v2_dispatch(s,'confirm',jsonb_build_object('id',j,'side','supplier','evidence','Synthetischer Vertragstest'));
 v:=public.gw_v2_dispatch(s,'detail',jsonb_build_object('id',j));
 if (v->'commission'->>'amount_cents')::int is distinct from 25000 then raise exception 'fee incorrect';end if;
 blocked:=false;begin perform public.gw_v2_dispatch(o,'release',jsonb_build_object('id',j));exception when others then blocked:=true;end;if not blocked then raise exception 'unpaid release accepted';end if;
 if v->>'contact' is not null then raise exception 'contact leaked';end if;
 reset role;
 raise sqlstate 'PZ001' using message='rollback fixture';
 exception when sqlstate 'PZ001' then null;
 end;
end $$;
select 'Hosted service_role: registration, approval, publication, matching, offer, selection, award, confirmation, 5% fee, unpaid release denial passed; rolled back' as result;