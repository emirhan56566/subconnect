-- R91: progress belongs to the existing, actor-scoped simulation only.
alter table gewerkora_erp.invoice_trials83
 add column checked91 text, add column staged91 text, add column completed91 text;

create function gewerkora_erp.progress91(p_job uuid,p_action text,p_id bigint,p_confirm boolean)
returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare
 r jsonb; s jsonb; t gewerkora_erp.invoice_trials83%rowtype;
 basis text; revision text; can_check boolean; checked boolean; ready boolean; staged boolean; finished boolean; support_open boolean;
begin
 -- Reuse the lease, staging/issuer checks, actor selection and transaction lock.
 r:=gewerkora_erp.trial83(p_job,'read',null,null,null,false);
 s:=gewerkora_erp.process_state(p_job);
 if (s->>'pilot')::boolean is not true or s->>'invoice' is not null or (s->>'closed')::boolean is not false
 then raise exception 'Test-only guard'; end if;
 select * into t from gewerkora_erp.invoice_trials83 where id=(r->>'id')::bigint and job=p_job and actor=auth.uid() and retired is null;
 select x->>'hash' into basis from jsonb_array_elements(s->'steps') x where x->>'key'='success';
 basis:=basis||':'||(s->>'fee_gross_cents');
 revision:=nullif(s->>'process_hash','');
 can_check:=coalesce(t.paid is not null and t.gross=(r->>'plan')::bigint and t.gross=(s->>'fee_gross_cents')::bigint
 and (s->>'accepted')::boolean and basis is not null and
 (select count(*)=26 from jsonb_array_elements(s->'steps') x where (x->>'phase_no')::int<9 and (x->>'done')::boolean),false);
 checked:=can_check and coalesce(t.checked91=basis,false);
 select exists(select from gewerkora_erp.support_tickets a where a.job_id=p_job and
 coalesce((select state from gewerkora_erp.support_events where ticket_id=a.id order by id desc limit 1),'open')<>'resolved') into support_open;
 ready:=checked and not support_open and revision is not null and
 (select count(*)=2 from jsonb_array_elements(s->'steps') x where x->>'key' in ('tasks','report') and (x->>'done')::boolean);
 staged:=ready and coalesce(t.staged91=revision,false);
 finished:=staged and coalesce(t.completed91=revision,false);
 if p_action is distinct from 'read' then
  if p_confirm is not true or p_id is null or p_id is distinct from t.id then raise exception 'Version changed'; end if;
  if p_action='commission' and can_check and not checked then
   update gewerkora_erp.invoice_trials83 set checked91=basis,staged91=null,completed91=null where id=t.id;
  elsif p_action='stage' and ready and not staged then
   update gewerkora_erp.invoice_trials83 set staged91=revision,completed91=null where id=t.id;
  elsif p_action='finish' and staged and not finished then
   update gewerkora_erp.invoice_trials83 set completed91=revision where id=t.id;
  else raise exception 'Version changed';end if;
  return jsonb_build_object('test_only',true,'external_action',false,'saved91',p_action);
 end if;
 return r||jsonb_build_object('checked91',checked,'canCheck91',can_check,'ready91',ready,'staged91',staged,'completed91',finished,'support91',support_open);
end $$;
revoke all on function gewerkora_erp.progress91(uuid,text,bigint,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.progress91(uuid,text,bigint,boolean) to authenticated;
create function public.gw_invoice_progress91(p_job uuid,p_action text,p_id bigint,p_confirm boolean)
returns jsonb language sql security invoker set search_path=pg_catalog as $$
 select gewerkora_erp.progress91(p_job,p_action,p_id,p_confirm)
$$;
revoke all on function public.gw_invoice_progress91(uuid,text,bigint,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_invoice_progress91(uuid,text,bigint,boolean) to authenticated;
notify pgrst,'reload schema';
