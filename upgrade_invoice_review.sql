alter table public.sc_invoice_queue add column if not exists reviewed_at timestamptz, add column if not exists reviewed_by uuid, add column if not exists review_note text not null default '';
create or replace function public.sc_invoice_review(p_id uuid,p_approve boolean,p_note text) returns void language plpgsql security definer set search_path='' as $$
declare q public.sc_invoice_queue; r public.sc_requests;
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 if p_approve is null or length(trim(coalesce(p_note,''))) not between 5 and 2000 then raise exception 'Begründung und Nachweis erforderlich'; end if;
 select * into q from public.sc_invoice_queue where id=p_id;
 if not found then raise exception 'Rechnungsprüfung fehlt'; end if;
 select * into r from public.sc_requests where id=q.request_id for update;
 select * into q from public.sc_invoice_queue where id=p_id for update;
 if q.state<>'review' or r.is_test then raise exception 'Nicht prüfbar'; end if;
 if p_approve and (r.customer_id is null or r.commission<>q.amount or r.status not in ('Vermittelt','Abgeschlossen') or exists(select 1 from (values('fee'),('contract'),('claim'),('invoice')) required(code) where not exists(select 1 from public.sc_progress p where p.request_id=r.id and p.code=required.code and p.done))) then raise exception 'Nachweise oder Voraussetzungen fehlen'; end if;
 update public.sc_invoice_queue set state=case when p_approve then 'approved' else 'cancelled' end,reviewed_at=now(),reviewed_by=auth.uid(),review_note=trim(p_note) where id=p_id;
 insert into public.sc_audit(request_id,actor,action) values(r.id,auth.uid(),case when p_approve then 'Interne Rechnungsfreigabe' else 'Rechnungsprüfung storniert' end);
end $$;
revoke all on function public.sc_invoice_review(uuid,boolean,text) from public,anon,authenticated;
grant execute on function public.sc_invoice_review(uuid,boolean,text) to authenticated;
