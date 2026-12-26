-- R391–392. Issued test invoices keep their data and template. Financial events remain separate.
alter table gewerkora_erp.bills100 add column layout400 smallint not null default 1 check(layout400=1);
create function gewerkora_erp.lock400() returns trigger
 language plpgsql set search_path=pg_catalog as $guard$
begin
 if tg_table_name='invoice_trials83' then
  -- The superseded simulation must never persist another PDF or change a prior original.
  if tg_op='INSERT' or tg_op='DELETE' or
    row(new.pdf,new.issued,new.due_on,new.gross,new.id,new.actor,new.job) is distinct from
    row(old.pdf,old.issued,old.due_on,old.gross,old.id,old.actor,old.job)
    then raise exception 'R400 legacy';end if;
  return new;
 end if;
 if tg_table_name='events100' or tg_op='DELETE' then raise exception 'R400 locked';end if;
 if old.state in ('approved','sent','cancelled') or
   (old.num is not null and old.legacy is null) then
  if row(new.doc,new.num,new.job,new.actor,new.id,new.gross,new.replaces,new.legacy,new.layout400)
    is distinct from row(old.doc,old.num,old.job,old.actor,old.id,old.gross,old.replaces,old.legacy,old.layout400)
    or new.state not in ('approved','sent','cancelled')
    or (old.state='cancelled' and new.state<>'cancelled')
    or (old.state='sent' and new.state='approved' and
        (old.delivery280 is distinct from 'sent' or new.delivery280 is distinct from 'failed'))
    then raise exception 'R400 locked';end if;
 elsif new.state in ('sent','cancelled') then raise exception 'R400 locked';
 end if;
 return new;
end $guard$;
revoke all on function gewerkora_erp.lock400() from public,anon,authenticated,service_role;
create trigger frozen400 before update or delete on gewerkora_erp.bills100 for each row execute function gewerkora_erp.lock400();
create trigger journal400 before update or delete on gewerkora_erp.events100 for each row execute function gewerkora_erp.lock400();
create trigger legacy400 before insert or update or delete on gewerkora_erp.invoice_trials83 for each row execute function gewerkora_erp.lock400();

-- Returning an undelivered simulation to the approved queue is not a second approval.
-- frozen400 still runs on that transition, including all document, number and amount checks.
create or replace trigger verify390 before update of num,doc,state on gewerkora_erp.bills100 for each row
when (not (old.state='sent' and old.delivery280 is not distinct from 'sent' and new.state='approved'
 and new.delivery280 is not distinct from 'failed' and new.doc is not distinct from old.doc and new.num is not distinct from old.num))
execute function gewerkora_erp.bill390();

