-- Additive ERP identifiers. No changes to existing IDs or account identity.
create schema gewerkora_erp;
revoke all on schema gewerkora_erp from public,anon,authenticated,service_role;
grant usage on schema gewerkora_erp to authenticated;
create table gewerkora_erp.references (
 serial bigint generated always as identity primary key,
 kind text not null check(kind in ('customer','company','case')),
 entity_id uuid not null,
 created_at timestamptz not null default now(),
 unique(kind,entity_id)
);
alter table gewerkora_erp.references enable row level security;
revoke all on gewerkora_erp.references from public,anon,authenticated,service_role;
revoke all on sequence gewerkora_erp.references_serial_seq from public,anon,authenticated,service_role;
create trigger immutable_reference before update or delete on gewerkora_erp.references for each row execute function gewerkora_admin_security.reject_mutation();
-- Keep a number even if an existing source record is removed; directory never exposes orphan references.
create function gewerkora_erp.assign_reference() returns trigger language plpgsql security definer set search_path=pg_catalog as $gw$
begin
 if tg_table_schema<>'gewerkora_v2' then raise exception 'Unexpected reference source';end if;
 if tg_table_name='jobs' then
  if new.kind in ('request','sos','direct') then insert into gewerkora_erp.references(kind,entity_id) values('case',new.id) on conflict(kind,entity_id) do nothing;end if;
 elsif tg_table_name='customer_profiles' then insert into gewerkora_erp.references(kind,entity_id) values('customer',new.user_id) on conflict(kind,entity_id) do nothing;
 elsif tg_table_name='companies' then insert into gewerkora_erp.references(kind,entity_id) values('company',new.id) on conflict(kind,entity_id) do nothing;
 else raise exception 'Unexpected reference source';end if;
 return new;
end $gw$;
revoke all on function gewerkora_erp.assign_reference() from public,anon,authenticated,service_role;
create trigger gw_erp_case_ref after insert or update of kind on gewerkora_v2.jobs for each row execute function gewerkora_erp.assign_reference();
create trigger gw_erp_customer_ref after insert on gewerkora_v2.customer_profiles for each row execute function gewerkora_erp.assign_reference();
create trigger gw_erp_company_ref after insert on gewerkora_v2.companies for each row execute function gewerkora_erp.assign_reference();
insert into gewerkora_erp.references(kind,entity_id) select 'case',id from gewerkora_v2.jobs where kind in ('request','sos','direct') order by created_at,id on conflict(kind,entity_id) do nothing;
insert into gewerkora_erp.references(kind,entity_id) select 'customer',user_id from gewerkora_v2.customer_profiles order by user_id on conflict(kind,entity_id) do nothing;
insert into gewerkora_erp.references(kind,entity_id) select 'company',id from gewerkora_v2.companies order by created_at,id on conflict(kind,entity_id) do nothing;
create function gewerkora_erp.ref_code(p_kind text,p_serial bigint) returns text language sql immutable security invoker set search_path=pg_catalog as $gw$
select (case p_kind when 'case' then 'GW-V-' when 'customer' then 'GW-K-' when 'company' then 'GW-F-' end)||lpad(p_serial::text,greatest(6,length(p_serial::text)),'0')
$gw$;
create function gewerkora_erp.reference_map(p_kind text,p_ids uuid[]) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session();
begin
 if p_kind not in ('case','customer','company') or p_ids is null or cardinality(p_ids)>100 then raise exception 'Invalid reference selection';end if;
 return coalesce((select jsonb_object_agg(entity_id::text,gewerkora_erp.ref_code(kind,serial)) from gewerkora_erp.references where kind=p_kind and entity_id=any(p_ids) and ((kind='case' and exists(select 1 from gewerkora_v2.jobs where id=entity_id and kind in ('request','sos','direct'))) or (kind='customer' and exists(select 1 from gewerkora_v2.customer_profiles where user_id=entity_id)) or (kind='company' and exists(select 1 from gewerkora_v2.companies where id=entity_id)))),'{}'::jsonb);
end $gw$;
create function gewerkora_erp.directory(p_kind text,p_query text default '',p_page int default 1) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.owner_session(); q text:=lower(left(coalesce(p_query,''),100)); pg int:=greatest(1,least(10000,coalesce(p_page,1)));
begin
 if p_kind not in ('customer','company','case') then raise exception 'Invalid directory';end if;
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true' then return jsonb_build_object('locked',true);end if;
 return (with base as (
 select r.entity_id id,gewerkora_erp.ref_code(r.kind,r.serial) ref,c.display_name label,'Kundenkonto' detail,null::text state from gewerkora_erp.references r join gewerkora_v2.customer_profiles c on r.kind='customer' and c.user_id=r.entity_id where p_kind='customer'
 union all
 select r.entity_id,gewerkora_erp.ref_code(r.kind,r.serial),c.name,c.sector||' · '||c.region,c.review_status from gewerkora_erp.references r join gewerkora_v2.companies c on r.kind='company' and c.id=r.entity_id where p_kind='company'
 union all
 select r.entity_id,gewerkora_erp.ref_code(r.kind,r.serial),j.title,j.sector||' · '||j.region,j.status from gewerkora_erp.references r join gewerkora_v2.jobs j on r.kind='case' and j.id=r.entity_id where p_kind='case' and j.kind in ('request','sos','direct')
 ), matched as(select * from base where q='' or position(q in lower(ref||' '||coalesce(label,'')||' '||coalesce(detail,'')))>0), page_rows as(select * from matched order by ref,id limit 40 offset (pg-1)*40)
 select jsonb_build_object('locked',false,'total',(select count(*) from matched),'page',pg,'items',coalesce((select jsonb_agg(to_jsonb(x) order by x.ref,x.id) from page_rows x),'[]'::jsonb)));
end $gw$;
revoke all on function gewerkora_erp.ref_code(text,bigint),gewerkora_erp.reference_map(text,uuid[]),gewerkora_erp.directory(text,text,int) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.reference_map(text,uuid[]),gewerkora_erp.directory(text,text,int) to authenticated;
create function public.gw_erp_reference_map(p_kind text,p_ids uuid[]) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.reference_map(p_kind,p_ids) $gw$;
create function public.gw_erp_directory(p_kind text,p_query text default '',p_page int default 1) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.directory(p_kind,p_query,p_page) $gw$;
revoke all on function public.gw_erp_reference_map(text,uuid[]),public.gw_erp_directory(text,text,int) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_reference_map(text,uuid[]),public.gw_erp_directory(text,text,int) to authenticated;
