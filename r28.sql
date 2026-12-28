-- Only isolated staging simulations. Never create admin approvals or delivery receipts.
create table gewerkora_erp.sim28(
 doc uuid references gewerkora_erp.case_invoices(document_id), step int check(step between 27 and 30),
 actor uuid not null, note text not null, created timestamptz not null default now(), primary key(doc,step));
alter table gewerkora_erp.sim28 enable row level security;
revoke all on gewerkora_erp.sim28 from public,anon,authenticated;
do $$
declare src text:=pg_get_functiondef('gewerkora_erp.process_state(uuid)'::regprocedure);
anchor text:='SELECT coalesce(sum(cents),0)=(invoice_data->>''gross_cents'')::bigint';
begin
 if strpos(src,anchor)=0 or strpos(src,'sim28')>0 then raise exception 'Unexpected process revision';end if;
 execute replace(src,anchor,$change$
 IF active_invoice AND NOT pilot AND exists(select from gewerkora_v2.settings where singleton and staging_enabled)
 AND exists(select from gewerkora_erp.sim28 where doc=(invoice_data->>'id')::uuid and step=27) THEN
   approved:=exists(select from gewerkora_erp.sim28 where doc=(invoice_data->>'id')::uuid and step=28);
   sent:=exists(select from gewerkora_erp.sim28 where doc=(invoice_data->>'id')::uuid and step=29);
   invoice_data:=invoice_data||'{"simulation":true}'::jsonb;
 END IF;
 $change$||anchor);
end $$;
create function public.gw_staff28(p_job uuid,p_step int,p_data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=auth.uid(); j uuid:=p_job; n int:=p_step; s jsonb; x jsonb; t team26; inv uuid; f fee_plans; note text:=trim(p_data->>'note'); amount bigint; task uuid;res jsonb;
begin
 if a is null or not exists(select from gewerkora_v2.settings where singleton and staging_enabled) then raise exception 'Nur Testbetrieb'; end if;
 select * into strict t from team26 where uid=a for share;
 perform 1 from gewerkora_v2.jobs where id=j and kind in ('request','direct','sos') for update;
 if not found or is_pilot_case(j) or exists(select from case_list_disposition where job_id=j and state<>'active') then raise exception 'Nur aktive Testakten';end if;
 if n is null or n not in(27,28,29,30,32) or access26(a,j,n,case when n=32 then 10 else 9 end) is distinct from 'direct' then raise exception 'Bearbeitungsrecht fehlt';end if;
 if n<>32 and t.cfg->>'finance28' is distinct from 'true' then raise exception 'Testfinanzen nicht freigegeben';end if;
 s:=process_state(j);
 select value into strict x from jsonb_array_elements(s->'steps') where (value->>'ord')::int=n;
 if n=32 and p_data='{}' then
 return (select coalesce(jsonb_agg(jsonb_build_object('id',id,'title',title,'due',due_on) order by due_on),'[]') from gewerkora_v2.case_tasks where job_id=j and done_at is null);end if;
 if s->>'closed' is distinct from 'false' or x->>'done' is distinct from 'false' or x->>'hash' is distinct from p_data->>'hash' or coalesce(length(note),0) not between 4 and 220 or p_data->>'confirmed' is distinct from 'true' then raise exception 'Stand oder Nachweis prüfen';end if;
 if n=32 then
 task:=(p_data->>'task')::uuid;
 update gewerkora_v2.case_tasks set done_at=now() where id=task and job_id=j and done_at is null;
 if not found then raise exception 'Aufgabe nicht offen';end if;
 else
 if exists(select from jsonb_array_elements(s->'steps') st where (st->>'ord')::int<n and st->>'done'<>'true') then raise exception 'Vorherige Schritte abschließen';end if;
 select * into strict f from fee_plans where job_id=j order by id desc limit 1;
 amount:=f.gross_cents;
 if amount not between 1 and 100000000 or amount>(t.cfg->>'limit')::bigint or amount is distinct from (p_data->>'amount')::bigint then raise exception 'Betrag oder Limit prüfen';end if;
 if n=27 then
 if exists(select from case_invoices where job_id=j) then raise exception 'Rechnung bereits verknüpft';end if;
 inv:=(gewerkora_billing.make_test_document('erp-case-'||j::text,'invoice',amount)).id;
 insert into case_invoices(job_id,plan_id,document_id,actor_id,due_on) values(j,f.id,inv,a,current_date+14);
 else
 inv:=(s#>>'{invoice,id}')::uuid;
 if inv is distinct from (p_data->>'doc')::uuid or s#>>'{invoice,simulation}' is distinct from 'true' or s#>>'{invoice,cancelled}' is distinct from 'false' or (s#>>'{invoice,gross_cents}')::bigint<>amount or not exists(select from sim28 where doc=inv and step=n-1) then raise exception 'Simulation prüfen';end if;
 if n=30 then
 if exists(select from payment_entries where document_id=inv) then raise exception 'Bestehende Buchungen prüfen';end if;
 insert into payment_entries(document_id,actor_id,request_key,cents,effective_on,note) values(inv,a,gen_random_uuid(),amount,current_date,'Simulation · '||note);
 end if;
 end if;
 insert into sim28(doc,step,actor,note) values(inv,n,a,note);
 end if;
 insert into log26(actor,op,subject_id,job,detail) values(a,'test28',coalesce(task,inv),j,n||' · '||note);
 return jsonb_build_object('test',true,'step',n);
end $$;
revoke all on function public.gw_staff28(uuid,int,jsonb) from public,anon;
grant execute on function public.gw_staff28(uuid,int,jsonb) to authenticated;
do $$
declare src text:=pg_get_functiondef('gewerkora_erp.run26(uuid,text,jsonb)'::regprocedure);
begin
 if strpos(src,'lv_save_record(j,coalesce')=0 then raise exception 'Unexpected team revision';end if;
 src:=replace(src,$old$lv_save_record(j,coalesce((h->>'revision')::bigint,0),h,actor)$old$,$new$lv_save_record(j,coalesce((h->>'revision')::bigint,0),'{"options":"","exclusions":"","start":"","end":"","questions":"","internal_notes":""}'::jsonb||(h-'revision'-'confirmed'),actor)$new$);
 src:=replace(src,$old$jsonb_build_object('invoice',s->'invoice')$old$,$new$jsonb_build_object('invoice',s->'invoice','fee28',s->'fee_gross_cents')$new$);
 execute src;
end $$;
