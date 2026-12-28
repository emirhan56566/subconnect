-- R30 additions. Return counts and metadata to leased owner sessions only.
create function gewerkora_erp.cockpit_indicators() returns jsonb language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select jsonb_build_object(
 'hours',(select coalesce(jsonb_agg(z),'[]') from (select actor_id uid,sum(minutes) minutes from staff_time where work_on between date_trunc('month',now() at time zone 'Europe/Berlin')::date and (now() at time zone 'Europe/Berlin')::date group by 1)z),
 'fees',(select coalesce(jsonb_agg(z),'[]') from (select distinct on(job_id) job_id job,gross_cents cents,payer_side payer from fee_plans order by job_id,id desc)z),
 'regions',(select coalesce(jsonb_agg(z),'[]') from (select country,count(*) total from gewerkora_v2.jobs j cross join lateral unnest(j.country_codes) country where kind='information' and status='open' and (deadline is null or deadline>=current_date) group by country order by 2 desc)z),
 'completed',(select count(distinct job_id) from order_closure_reviews),
 'checks',(select coalesce(jsonb_agg(z),'[]') from (select t.uid,t.cfg->'rights' rights,t.cfg->>'scope' scope,t.cfg->>'mail29' mail,t.cfg->>'finance28' finance,t.cfg->>'required' required,exists(select from files26 f where f.person=t.uid and f.kind=t.cfg->>'required' and f.state='geprüft' and (f.expires is null or f.expires>=current_date)) verified from team26 t)z),
 'versions',(select coalesce(jsonb_agg(z),'[]') from (select distinct on(document_id) job_id job,document_id doc,id,title,state,kind,created_at,count(*) over(partition by document_id) versions from order_doc_versions order by document_id,id desc)z),
 'backlog',(select count(*) from gewerkora_v2.case_tasks where done_at is null and due_on<current_date),
 'unlinked',(select count(*) from gewerkora_v2.jobs where kind='information' and status='open' and source_url is null),
 'storage',(select coalesce(jsonb_agg(z),'[]') from (select job_id job,sum(octet_length(bytes)) bytes from case_file_archive group by job_id order by 2 desc)z))
$$;
revoke all on function gewerkora_erp.cockpit_indicators() from public,anon,authenticated;
create function public.gw_insights(p_op text,p_data jsonb default '{}') returns jsonb language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare q text:=trim(p_data->>'query'); d uuid:=(p_data->>'doc')::uuid;
begin
 if not exists(select from gewerkora_v2.owner_identity where user_id=auth.uid()) or not exists(select from gewerkora_v2.settings where singleton and staging_enabled) then raise exception 'Inhaberzugriff erforderlich';end if;
 perform gewerkora_admin_security.require_lease();
 if p_op='overview' then return cockpit_indicators();
 elsif p_op='history' and d is not null then
 return (select coalesce(jsonb_agg(z),'[]') from (select id,job_id job,title,state,body,created_at from order_doc_versions where document_id=d order by id desc limit 25)z);
 elsif p_op='search' and length(q) between 2 and 120 then
 return (select coalesce(jsonb_agg(z),'[]') from (
 select job_id job,document_id doc,title,created_at,'Dokument' kind,substring(body from greatest(1,strpos(lower(body),lower(q))-60) for 220) excerpt from order_doc_versions where strpos(lower(title||' '||body),lower(q))>0
 union all select job,null::uuid,subject,created,'Post',substring(body from greatest(1,strpos(lower(body),lower(q))-60) for 220) from post29 where strpos(lower(subject||' '||body),lower(q))>0
 order by created_at desc limit 60)z);
 end if;
 raise exception 'Suchtext oder Aktion prüfen';
end $$;
revoke all on function public.gw_insights(text,jsonb) from public,anon;
grant execute on function public.gw_insights(text,jsonb) to authenticated;
