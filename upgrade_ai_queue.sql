create table public.sc_ai_control(singleton boolean primary key default true check(singleton),enabled boolean not null default false,auto_queue boolean not null default false,daily_limit integer not null default 10 check(daily_limit between 1 and 10),monthly_limit integer not null default 100 check(monthly_limit between 1 and 100));
insert into public.sc_ai_control(singleton) values(true);
create table public.sc_ai_jobs(id uuid primary key default gen_random_uuid(),request_id uuid references public.sc_requests(id) on delete cascade,kind text not null check(kind in ('qualify','priority','daily_brief')),input jsonb not null,state text not null default 'queued' check(state in ('queued','running','review','failed','accepted','rejected')),result text,created_at timestamptz not null default now(),started_at timestamptz,finished_at timestamptz,reviewed_at timestamptz,reviewed_by uuid,input_tokens integer,output_tokens integer);
alter table public.sc_ai_control enable row level security;
alter table public.sc_ai_jobs enable row level security;
revoke all on public.sc_ai_control,public.sc_ai_jobs from public,anon,authenticated;
create unique index sc_ai_case_job_once on public.sc_ai_jobs(request_id,kind) where request_id is not null;
create or replace function public.sc_ai_enqueue_intake() returns trigger language plpgsql security definer set search_path='' as $$
begin
 if new.is_test or not exists(select 1 from public.sc_ai_control where enabled and auto_queue) then return new; end if;
 insert into public.sc_ai_jobs(request_id,kind,input) values(new.id,'qualify',jsonb_build_object('type',new.kind,'has_email',coalesce(new.payload->>'email','')<>'','has_phone',coalesce(new.payload->>'phone','')<>'','has_description',coalesce(new.payload->>'description','')<>'','has_budget',coalesce(new.payload->>'budget','')<>'','has_trade',coalesce(new.payload->>'trade','')<>'')) on conflict do nothing;
 return new;
end $$;
create trigger sc_ai_enqueue_intake after insert on public.sc_requests for each row execute function public.sc_ai_enqueue_intake();
create or replace function public.sc_ai_overview() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 return jsonb_build_object('control',(select to_jsonb(c) from public.sc_ai_control c),'jobs',(select coalesce(jsonb_agg(to_jsonb(j)-'input' order by created_at desc),'[]'::jsonb) from (select * from public.sc_ai_jobs order by created_at desc limit 100) j),'today',(select count(*) from public.sc_ai_jobs where started_at>=date_trunc('day',now())),'month',(select count(*) from public.sc_ai_jobs where started_at>=date_trunc('month',now())));
end $$;
create or replace function public.sc_ai_enqueue_brief() returns uuid language plpgsql security definer set search_path='' as $$
declare v uuid; m jsonb;
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 perform pg_catalog.pg_advisory_xact_lock(862321);
 if (select count(*) from public.sc_ai_jobs where created_at>now()-interval '1 day')>=50 then raise exception 'Warteschlangenlimit'; end if;
 m:=public.sc_executive_metrics();
 insert into public.sc_ai_jobs(kind,input) values('daily_brief',jsonb_build_object('new',m->'new','requests',m->'requests','overdue_tasks',m->'overdue_tasks','overdue_cases',m->'overdue_cases','pending_approvals',m->'pending_approvals')) returning id into v;
 return v;
end $$;
create or replace function public.sc_ai_review(p_id uuid,p_accept boolean) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 update public.sc_ai_jobs set state=case when p_accept then 'accepted' else 'rejected' end,reviewed_at=now(),reviewed_by=auth.uid() where id=p_id and state='review';
 if not found then raise exception 'Keine prüfbare Empfehlung'; end if;
end $$;
create or replace function public.sc_ai_claim() returns jsonb language plpgsql security definer set search_path='' as $$
declare c public.sc_ai_control; j public.sc_ai_jobs;
begin
 perform pg_catalog.pg_advisory_xact_lock(862322);
 select * into c from public.sc_ai_control where singleton;
 if not c.enabled then return null; end if;
 if (select count(*) from public.sc_ai_jobs where started_at>=date_trunc('day',now()))>=c.daily_limit or (select count(*) from public.sc_ai_jobs where started_at>=date_trunc('month',now()))>=c.monthly_limit then return null; end if;
 update public.sc_ai_jobs set state='failed',finished_at=now(),result='Zeitüberschreitung; keine automatische Wiederholung.' where state='running' and started_at<now()-interval '10 minutes';
 select * into j from public.sc_ai_jobs where state='queued' order by created_at for update skip locked limit 1;
 if not found then return null; end if;
 update public.sc_ai_jobs set state='running',started_at=now() where id=j.id;
 return jsonb_build_object('id',j.id,'kind',j.kind,'input',j.input);
end $$;
create or replace function public.sc_ai_finish(p_id uuid,p_ok boolean,p_result text,p_input integer,p_output integer) returns void language plpgsql security definer set search_path='' as $$
begin
 update public.sc_ai_jobs set state=case when p_ok then 'review' else 'failed' end,result=left(p_result,8000),input_tokens=p_input,output_tokens=p_output,finished_at=now() where id=p_id and state='running';
 if not found then raise exception 'Auftrag nicht aktiv'; end if;
end $$;
revoke all on function public.sc_ai_enqueue_intake(),public.sc_ai_overview(),public.sc_ai_enqueue_brief(),public.sc_ai_review(uuid,boolean),public.sc_ai_claim(),public.sc_ai_finish(uuid,boolean,text,integer,integer) from public,anon,authenticated;
grant execute on function public.sc_ai_overview(),public.sc_ai_enqueue_brief(),public.sc_ai_review(uuid,boolean) to authenticated;
grant execute on function public.sc_ai_claim(),public.sc_ai_finish(uuid,boolean,text,integer,integer) to service_role;

create or replace function public.sc_ai_set_control(p_enabled boolean,p_auto_queue boolean) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 if p_enabled is null or p_auto_queue is null then raise exception 'Ungültige Einstellung'; end if;
 update public.sc_ai_control set enabled=p_enabled,auto_queue=p_enabled and p_auto_queue where singleton;
end $$;
revoke all on function public.sc_ai_set_control(boolean,boolean) from public,anon,authenticated;
grant execute on function public.sc_ai_set_control(boolean,boolean) to authenticated;
