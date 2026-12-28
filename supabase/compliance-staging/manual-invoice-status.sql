-- Test-only, manually documented receivables status. No payment or collection integration.
create table gewerkora_admin_security.invoice_status_history(
 id bigint generated always as identity primary key,
 document_id uuid not null references gewerkora_billing.test_documents(id),
 actor_id uuid not null references auth.users(id),
 previous_status text not null,
 status text not null check(status in ('draft','open','sent','delivered','part_paid','paid','reminder_1','reminder_2','collection','disputed','cancelled')),
 effective_date date not null,
 note text not null check(length(btrim(note)) between 3 and 1000),
 recorded_at timestamptz not null default now()
);
create index invoice_status_latest on gewerkora_admin_security.invoice_status_history(document_id,id desc);
alter table gewerkora_admin_security.invoice_status_history enable row level security;
revoke all on gewerkora_admin_security.invoice_status_history from public,anon,authenticated,service_role;
revoke all on sequence gewerkora_admin_security.invoice_status_history_id_seq from public,anon,authenticated,service_role;
create trigger immutable_invoice_status before update or delete on gewerkora_admin_security.invoice_status_history for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_admin_security.invoice_status_list() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 return coalesce((select jsonb_agg(to_jsonb(x) order by x.document_number desc) from (
 select d.id,d.document_number,coalesce(l.status,'draft') as status,coalesce(l.id,0)::text as revision,l.effective_date,l.note,l.recorded_at,
 (select coalesce(jsonb_agg(to_jsonb(h) order by h.id desc),'[]'::jsonb) from (select h.id::text as id,h.previous_status,h.status,h.effective_date,h.note,h.recorded_at from gewerkora_admin_security.invoice_status_history h where h.document_id=d.id order by h.id desc limit 10) h) history
 from gewerkora_billing.test_documents d left join lateral(select * from gewerkora_admin_security.invoice_status_history h where h.document_id=d.id order by h.id desc limit 1) l on true
 where d.document_number ~ '^GW-TEST-[0-9]{4}-[0-9]{6}$' order by d.document_number desc limit 20)x),'[]'::jsonb);
end $gw$;
create function gewerkora_admin_security.invoice_status_add(p_document uuid,p_status text,p_date date,p_note text,p_expected bigint) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); prev text; rev bigint; new_id bigint;
begin
 perform gewerkora_admin_security.require_lease();
 if not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only gate closed' using errcode='42501';end if;
 perform 1 from gewerkora_billing.test_documents where id=p_document and document_number ~ '^GW-TEST-[0-9]{4}-[0-9]{6}$' for update;
 if not found then raise exception 'Test document required' using errcode='42501';end if;
 if p_date is null or p_date>(now() at time zone 'Europe/Berlin')::date or p_note is null or length(btrim(p_note)) not between 3 and 1000 or p_status is null or p_status not in ('draft','open','sent','delivered','part_paid','paid','reminder_1','reminder_2','collection','disputed','cancelled') then raise exception 'Invalid manual status';end if;
 select id,status into rev,prev from gewerkora_admin_security.invoice_status_history where document_id=p_document order by id desc limit 1;
 if coalesce(rev,0) is distinct from p_expected then raise exception 'Status changed; refresh first' using errcode='40001';end if;
 insert into gewerkora_admin_security.invoice_status_history(document_id,actor_id,previous_status,status,effective_date,note) values(p_document,auth.uid(),coalesce(prev,'draft'),p_status,p_date,btrim(p_note)) returning id into new_id;
 return jsonb_build_object('recorded',true,'test_only',true,'status',p_status,'revision',new_id::text,'external_action',false);
end $gw$;
revoke all on function gewerkora_admin_security.invoice_status_list(),gewerkora_admin_security.invoice_status_add(uuid,text,date,text,bigint) from public,anon,authenticated,service_role;
grant execute on function gewerkora_admin_security.invoice_status_list(),gewerkora_admin_security.invoice_status_add(uuid,text,date,text,bigint) to authenticated;
create function public.gw_invoice_status_list() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.invoice_status_list() $gw$;
create function public.gw_invoice_status_add(p_document uuid,p_status text,p_date date,p_note text,p_expected bigint) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.invoice_status_add(p_document,p_status,p_date,p_note,p_expected) $gw$;
revoke all on function public.gw_invoice_status_list(),public.gw_invoice_status_add(uuid,text,date,text,bigint) from public,anon,authenticated,service_role;
grant execute on function public.gw_invoice_status_list(),public.gw_invoice_status_add(uuid,text,date,text,bigint) to authenticated;
