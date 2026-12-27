-- Small bounded staging-only inbox. An empty public wrapper delegates to a non-exposed schema.
create schema gw_intake530;
revoke all on schema gw_intake530 from public,anon,authenticated,service_role;
grant usage on schema gw_intake530 to anon,authenticated;
create table gw_intake530.files(
 job uuid references gewerkora_v2.jobs(id) on delete cascade,
 slot smallint check(slot between 1 and 3),
 kind text not null check(kind in ('jpeg','png','pdf')),
 content bytea not null check(octet_length(content) between 10 and 1048576),
 primary key(job,slot)
);
alter table gw_intake530.files enable row level security;
revoke all on gw_intake530.files from public,anon,authenticated,service_role;
create policy no_direct_access on gw_intake530.files for all using(false) with check(false);

create function gw_intake530.attach(p_job uuid,p_code text,p_files jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $$
declare a uuid:=auth.uid(); f jsonb; b bytea; n int:=0; used_bytes bigint; prior int;
begin
 if not exists(select from gewerkora_v2.settings where singleton and staging_enabled)
 or not exists(select from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled)
 or not exists(select from gewerkora_billing.issuer_profile where singleton and not issuance_enabled)
 or not exists(
  select from gewerkora_v2.test_request_details d join gewerkora_v2.jobs j on j.id=d.job_id
  where d.job_id=p_job and j.kind in ('request','sos') and j.status='pending' and j.published_at is null
  and j.created_at>now()-interval '30 minutes' and not gewerkora_erp.is_pilot_case(j.id)
  and ((a is not null and d.actor=a and public.gw_v2_cloud_allowed(a))
   or (a is null and d.actor is null and p_code ~ '^[0-9a-fA-F]{64}$' and exists(
    select from gewerkora_v2.guest_test_codes g where g.job_id=p_job and g.purpose='request'
    and g.used_at is not null and g.revoked_at is null and g.expires_at>now()
    and g.code_hash=sha256(convert_to(lower(p_code),'UTF8'))))))
 then raise exception 'R530 access' using errcode='42501';end if;
 if jsonb_typeof(p_files) is distinct from 'array' or jsonb_array_length(p_files) not between 1 and 3
 then raise exception 'R530 limit';end if;
 perform pg_advisory_xact_lock(530,530);
 select count(*) into prior from gw_intake530.files where job=p_job;
 if prior>0 and prior<>jsonb_array_length(p_files) then raise exception 'R530 sealed';end if;
 select coalesce(sum(octet_length(content)),0) into used_bytes from gw_intake530.files;
 for f in select value from jsonb_array_elements(p_files) loop
  n:=n+1;
  if length(f->>'data')>1398104 then raise exception 'R530 size';end if;
  b:=decode(f->>'data','base64');
  if b is null or octet_length(b) not between 10 and 1048576 or not (case coalesce(f->>'type','')
   when 'pdf' then substr(b,1,5)=decode('255044462d','hex')
   when 'jpeg' then substr(b,1,3)=decode('ffd8ff','hex')
   when 'png' then substr(b,1,8)=decode('89504e470d0a1a0a','hex')
   else false end) then raise exception 'R530 format';end if;
  if prior>0 then
   if not exists(select from gw_intake530.files where job=p_job and slot=n and content=b and kind=f->>'type')
   then raise exception 'R530 sealed';end if;
  else
   used_bytes:=used_bytes+octet_length(b);
   if used_bytes>67108864 or exists(select from gw_intake530.files where job=p_job and content=b)
   then raise exception 'R530 limit';end if;
   insert into gw_intake530.files(job,slot,kind,content) values(p_job,n,f->>'type',b);
  end if;
 end loop;
 return jsonb_build_object('count',n);
end $$;

create function gw_intake530.inbox(p_job uuid,p_slot int) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $$
declare a uuid:=auth.uid(); sid uuid; dup boolean; result jsonb;
begin
 if a is null or a is distinct from gewerkora_erp.owner350()
 or not exists(select from gewerkora_v2.settings where singleton and staging_enabled)
 or gewerkora_erp.is_pilot_case(p_job) then raise exception 'R530 access' using errcode='42501';end if;
 sid:=gewerkora_admin_security.owner_session();
 if gewerkora_admin_security.mfa_state(sid)->>'aal2' is distinct from 'true'
 or not exists(select from gewerkora_admin_security.action_leases where session_id=sid and actor_id=a
 and last_activity>now()-interval '15 minutes' and opened_at>now()-interval '8 hours')
 then raise exception 'R530 access' using errcode='42501';end if;
 if p_slot=0 then
  select exists(
   select from gewerkora_v2.test_request_details d
   join gewerkora_v2.request_contacts c on c.job_id=d.job_id
   join gewerkora_v2.test_request_details e on e.job_id<>d.job_id and e.trade=d.trade and e.postal_code=d.postal_code
    and e.created_at between d.created_at-interval '24 hours' and d.created_at
   join gewerkora_v2.request_contacts z on z.job_id=e.job_id
   where d.job_id=p_job and not gewerkora_erp.is_pilot_case(e.job_id)
    and nullif(lower(btrim(c.contact_email)),'')=lower(btrim(z.contact_email))) into dup;
  return jsonb_build_object('duplicate',dup,'files',coalesce((select jsonb_agg(
    jsonb_build_object('slot',slot,'type',kind,'size',octet_length(content)) order by slot)
    from gw_intake530.files where job=p_job),'[]'::jsonb));
 end if;
 select jsonb_build_object('data',encode(content,'base64')) into result from gw_intake530.files
 where job=p_job and slot=p_slot;
 if result is null then raise exception 'R530 missing';end if;
 return result;
end $$;

create function public.gw_attach530(p_job uuid,p_code text,p_files jsonb) returns jsonb
language sql security invoker set search_path='' as $$select gw_intake530.attach(p_job,p_code,p_files)$$;
create function public.gw_inbox530(p_job uuid,p_slot int) returns jsonb
language sql security invoker set search_path='' as $$select gw_intake530.inbox(p_job,p_slot)$$;
revoke all on function gw_intake530.attach(uuid,text,jsonb),gw_intake530.inbox(uuid,int),
 public.gw_attach530(uuid,text,jsonb),public.gw_inbox530(uuid,int) from public,anon,authenticated,service_role;
grant execute on function gw_intake530.attach(uuid,text,jsonb),public.gw_attach530(uuid,text,jsonb) to anon,authenticated;
grant execute on function gw_intake530.inbox(uuid,int),public.gw_inbox530(uuid,int) to authenticated;
notify pgrst,'reload schema';
