do $test$
declare actor uuid; sid uuid:=gen_random_uuid(); job uuid; r jsonb; rev text; t bigint:=floor(extract(epoch from now())); today date:=(now() at time zone 'Europe/Berlin')::date; doc uuid; denied boolean;
begin
 begin
 select user_id into strict actor from gewerkora_v2.owner_identity where singleton;
 select id into strict job from gewerkora_v2.jobs where kind in ('request','sos','direct') order by created_at limit 1;
 insert into auth.sessions(id,user_id,created_at,updated_at,not_after,aal) values(sid,actor,now(),now(),now()+interval '10 minutes','aal2');
 perform set_config('request.jwt.claims',jsonb_build_object('sub',actor,'role','authenticated','session_id',sid,'aal','aal2','amr',jsonb_build_array(jsonb_build_object('method','totp','timestamp',t-30)))::text,true);
 set local role authenticated;
 r:=public.gw_erp_case_data(job);if r->>'reference' !~ '^GW-V-' then raise exception 'Missing reference';end if;
 denied:=false;begin perform public.gw_erp_write_case(job,'fee_plan','{}');exception when insufficient_privilege then denied:=true;end;if not denied then raise exception 'Unleased write';end if;
 perform public.gw_owner_actions_unlock();
 r:=public.gw_erp_write_case(job,'fee_plan',jsonb_build_object('expected','0','payer_side','supplier','gross_cents','11900','scope','TEST mediation','success_condition','TEST success','due_condition','TEST due'));
 r:=public.gw_erp_case_data(job);rev:=r#>>'{plan,revision}';
 perform public.gw_erp_write_case(job,'make_test_invoice',jsonb_build_object('expected',rev,'explicit_test',true,'due_on',today+14));
 r:=public.gw_erp_case_data(job);doc:=(r#>>'{invoice,document_id}')::uuid;
 if r->>'open_cents' is distinct from '11900' or r#>>'{invoice,net_cents}' is distinct from '10000' then raise exception 'Invoice totals invalid';end if;
 perform public.gw_erp_write_case(job,'payment',jsonb_build_object('expected','0','cents','5000','date',today,'request_key',gen_random_uuid(),'note','TEST partial payment'));
 r:=public.gw_erp_case_data(job);if r->>'open_cents' is distinct from '6900' then raise exception 'Balance incorrect';end if;
 perform public.gw_erp_write_case(job,'collection',jsonb_build_object('expected','0','state','reminder_1','date',today,'note','TEST internal only'));
 perform public.gw_erp_write_case(job,'entry',jsonb_build_object('kind','appointment','title','TEST appointment','note','TEST appointment note','date',today+3));
 r:=public.gw_erp_overview();if r#>>'{finance,open_cents}' is distinct from '6900' then raise exception 'Aggregate balance incorrect';end if;
 reset role;
 if not exists(select 1 from gewerkora_billing.test_artifacts where document_id=doc and format='pdf_preview' and substring(content from 1 for 5)=decode('255044462d','hex')) then raise exception 'PDF missing';end if;
 raise sqlstate 'P9901' using message='rollback successful assertions';
 exception when sqlstate 'P9901' then null;
 end;
end $test$;