-- R29.1+ append-only changes. Owner reads require the existing MFA lease.
create table gewerkora_erp.cockpit_events(
 seq bigint generated always as identity primary key,
 item uuid not null, ver integer not null check(ver>0), kind text not null,
 job uuid references gewerkora_v2.jobs(id) on delete cascade,
 actor uuid not null, created timestamptz not null default clock_timestamp(),
 data jsonb not null, task uuid, unique(item,ver));
create index cockpit_case_idx on gewerkora_erp.cockpit_events(job,kind,seq desc);
create index cockpit_kind_idx on gewerkora_erp.cockpit_events(kind,seq desc);
alter table gewerkora_erp.cockpit_events enable row level security;
revoke all on gewerkora_erp.cockpit_events from public,anon,authenticated;
create view gewerkora_erp.cockpit_latest with (security_invoker=true) as
 select distinct on (item) * from gewerkora_erp.cockpit_events order by item,ver desc;
revoke all on gewerkora_erp.cockpit_latest from public,anon,authenticated;
create function gewerkora_erp.cockpit_summary() returns jsonb language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select jsonb_build_object(
 'hub',hub27(auth.uid(),'overview','{}'),
 'cash',(select coalesce(jsonb_agg(jsonb_build_object('date',effective_on,'cents',cents)),'[]') from payment_entries),
 'records',(select coalesce(jsonb_agg(to_jsonb(x) order by x.seq desc),'[]') from cockpit_latest x),
 'contacts',(select coalesce(jsonb_agg(jsonb_build_object('job',c.job_id,'name',c.contact_name,'email',c.contact_email,'phone',c.contact_phone)),'[]') from gewerkora_v2.request_contacts c where not is_pilot_case(c.job_id)),
 'partners',(select coalesce(jsonb_agg(z),'[]') from (select m.id,m.name,m.website,
 (select count(distinct job_id) from partner_master_links where master_id=m.id) uses,
 (select count(*) from (select distinct on(entry_id) payload from partner_master_entries where master_id=m.id and kind='certificate' order by entry_id,id desc)x where x.payload->>'active'<>'false' and nullif(x.payload->>'expires_on','')::date<current_date) expired
 from partner_master m order by m.name)z),
 'offers',(select coalesce(jsonb_agg(z),'[]') from (select o.job_id job,c.name,o.amount_cents amount,o.basis,o.valid_until,o.reference,o.received_on,o.description,o.start_on,o.end_on from received_offers o join gewerkora_v2.case_candidates c on c.id=o.candidate_id order by o.created_at desc)z),
 'tasks',(select coalesce(jsonb_agg(z),'[]') from (select id,job_id job,due_on due,title from gewerkora_v2.case_tasks where done_at is null and job_id is not null order by due_on)z),
 'members',(select coalesce(jsonb_agg(z),'[]') from (select t.uid,t.cfg->>'boss' boss,t.cfg->>'department' department,t.cfg->>'team' team,t.cfg->>'role' position,m.display_name name,m.active,t.released,t.passed,t.version,
 (select count(*) from assign26 where person=t.uid) assigned,(select min(expires) from files26 where person=t.uid and state='geprüft') expires
 from team26 t join gewerkora_v2.staff_members m on t.uid=m.user_id)z),
 'assigned',(select coalesce(jsonb_agg(jsonb_build_object('job',job,'person',person,'phase',phase)),'[]') from assign26),
 'sources',(select coalesce(jsonb_agg(z),'[]') from (select coalesce(source_id::text,'–') source,count(*) total,count(*) filter(where status='open' and (deadline is null or deadline>=current_date)) available,max(source_updated_at) last_update,count(*) filter(where status='open' and deadline<current_date) expired from gewerkora_v2.jobs where kind='information' group by 1)z),
 'ads',(select coalesce(jsonb_agg(jsonb_build_object('job',job,'ad',ad)),'[]') from marketing_sources),
 'marketing',(select snapshot from marketing_versions order by rev desc limit 1),
 'post',(select coalesce(jsonb_agg(z),'[]') from (select p.id,p.job,p.kind,p.subject,p.created,(select state from trail29 where msg=p.id order by id desc limit 1) state from post29 p order by p.created desc)z),
 'docs',(select coalesce(jsonb_agg(z),'[]') from (select f.job_id job,f.id,f.filename,octet_length(f.bytes) size,f.created_at,f.category,f.sha256,coalesce((select kind from case_file_events where file_id=f.id order by id desc limit 1),'open') state from case_file_archive f)z),
 'system',jsonb_build_object('bytes',pg_database_size(current_database()),'time',now(),'people',(select count(*) from gewerkora_v2.staff_members where active),'accepted',(select count(*) from staff_invites where state='accepted'),'delivered',(select count(*) from delivery29 where state='delivered'),'imported',(select count(*) from post29 where ref like 'zoho-%'),'backups',(select coalesce(jsonb_agg(x),'[]') from (select kind,max(completed_on) last_check from capacity_backup_evidence group by 1)x))
 )
$$;
revoke all on function gewerkora_erp.cockpit_summary() from public,anon,authenticated;
create function gewerkora_erp.cockpit_run(a uuid,p_op text,p_data jsonb) returns jsonb
language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare
 own boolean:=exists(select from gewerkora_v2.owner_identity where user_id=a);
 v jsonb:=p_data->'data';j uuid:=nullif(p_data->>'job','')::uuid;k text:=p_data->>'kind';
 i uuid:=coalesce((p_data->>'item')::uuid,gen_random_uuid());r cockpit_events;
 n int:=coalesce((p_data->>'ver')::int,0);tid uuid;due date;sub text:=trim(v->>'title');result jsonb;
begin
 if a is null or not exists(select from gewerkora_v2.settings where singleton and staging_enabled) then raise exception 'Nur Testbetrieb';end if;
 if p_op is null then raise exception 'Aktion fehlt';end if;
 if not own then
 if p_op not in ('customer','submit') or j is null or not coalesce(public.gw_v2_cloud_allowed(a),false) or not exists(select from gewerkora_v2.test_request_details where job_id=j and actor=a) or is_pilot_case(j) then raise exception 'Kein Portalzugriff';end if;
 if p_op='customer' then return (select coalesce(jsonb_agg(jsonb_build_object('date',created,'kind',data->>'topic','title',data->>'title','note',data->>'note','reply',data->>'reply','state',data->>'state') order by seq desc),'[]') from cockpit_latest where kind='customer' and job=j);end if;
 if p_data ? 'item' or n<>0 or coalesce(v->>'topic','') not in ('Ergänzung','Termin','Reklamation','Bewertung','Nachricht') or coalesce(length(trim(v->>'note')),0) not between 3 and 2000 then raise exception 'Eingaben prüfen';end if;
 k:='customer';v:=jsonb_build_object('title',sub,'topic',v->>'topic','note',trim(v->>'note'),'state','Offen','due',current_date+1);
 else

 if p_op='load' then return cockpit_summary();end if;
 if p_op='history' then return (select coalesce(jsonb_agg(to_jsonb(x) order by ver desc),'[]') from cockpit_events x where item=i);end if;
 if p_op='case' then return jsonb_build_object('state',process_state(j),'work',process_work_read_record(j),'detail',hub27(a,'detail',jsonb_build_object('job',j)));end if;
 if p_op<>'save' or k is null or k not in ('goal','issue','release','contact','link','consent','incident','customer','capacity','partner','ledger','dependency','source','document','security','training','absence','bank','service') then raise exception 'Unbekannte Aktion';end if;
 end if;
 if jsonb_typeof(v) is distinct from 'object' or length(v::text)>10000 or coalesce(length(sub),0) not between 2 and 150 or coalesce(length(trim(v->>'note')),0) not between 3 and 3000 then raise exception 'Titel und Begründung prüfen';end if;
 if k in ('contact','link','consent','incident','customer','dependency','document') and j is null then raise exception 'Auftragsakte fehlt';end if;
 if j is not null then
 perform 1 from gewerkora_v2.jobs where id=j and kind in ('request','direct','sos') for update;
 if not found or is_pilot_case(j) or exists(select from case_list_disposition where job_id=j and state<>'active') then raise exception 'Aktive Testakte erforderlich';end if;
 end if;
 perform pg_advisory_xact_lock(hashtext(i::text));
 select * into r from cockpit_events where item=i order by ver desc limit 1;
 if k in ('goal','link','consent','capacity','bank','partner') then
 perform pg_advisory_xact_lock(hashtext('unique-cockpit'));
 if exists(select from cockpit_latest x where x.kind=k and x.item<>i and x.data->>'state'<>'Verworfen' and case k
 when 'goal' then x.data->>'key'=v->>'key' when 'link' then x.job=j when 'capacity' then x.data->>'person'=v->>'person' when 'partner' then x.data->>'partner'=v->>'partner' when 'bank' then x.data->>'reference'=v->>'reference' else x.job=j and x.data->>'channel'=v->>'channel' end) then raise exception 'Eintrag existiert bereits. Öffnen und bearbeiten.';end if;
 end if;
 if n<>coalesce(r.ver,0) or (n>0 and (r.kind<>k or r.job is distinct from j)) then raise exception 'Zwischenzeitlich geändert. Neu laden.';end if;
 if k='customer' and own then
 if n=0 or length(trim(coalesce(v->>'reply','')))<3 then raise exception 'Antwort für Portal fehlt';end if;
 v:=r.data||jsonb_build_object('reply',v->>'reply','state',v->>'state');sub:=r.data->>'title';
 end if;
 if k='goal' and (coalesce(v->>'state','') not in ('Geplant','In Arbeit','Umgesetzt','Prüfen','Extern','Blockiert','Abgenommen') or (v->>'state'='Abgenommen' and coalesce(length(trim(v->>'proof')),0)<10)) then raise exception 'Abnahme benötigt Testnachweis';end if;
 if k in ('ledger','bank','service') and (coalesce(v->>'cents','') !~ '^-?[0-9]{1,11}$' or (v->>'cents')::bigint=0 or (v->>'date')::date is null) then raise exception 'Betrag und Datum erforderlich';end if;
 if k in ('link','dependency') then
 if j=(v->>'target')::uuid or not exists(select from gewerkora_v2.jobs where id=(v->>'target')::uuid and kind in ('request','direct','sos') and not is_pilot_case(id)) then raise exception 'Andere Testakte auswählen';end if;
 perform pg_advisory_xact_lock(hashtext('case-links'));
 if v->>'state'<>'Verworfen' and exists(with recursive path(id) as (select (v->>'target')::uuid union select (x.data->>'target')::uuid from cockpit_latest x join path p on x.job=p.id where x.kind=k and x.item<>i and x.data->>'state'<>'Verworfen') select from path where id=j) then raise exception 'Kreis in Aktenverknüpfungen';end if;
 end if;
 if k in ('incident','dependency','customer','document') and v->>'state' not in ('Erledigt','Verworfen') and (process_state(j)->>'closed')::boolean and k<>'customer' then raise exception 'Auftrag abgeschlossen';end if;
 if k='customer' and v->>'topic'='Bewertung' then v:=v-'due';end if;
 if k='capacity' and (coalesce(v->>'slots','') !~ '^[0-9]{1,3}$' or not exists(select from team26 where uid=(v->>'person')::uuid)) then raise exception 'Person und Kapazität prüfen';end if;
 if k='partner' and not exists(select from partner_master where id=(v->>'partner')::uuid) then raise exception 'Fachbetrieb fehlt';end if;
 if k='absence' and ((v->>'date')::date is null or (v->>'due')::date is null or (v->>'date')::date>(v->>'due')::date) then raise exception 'Zeitraum prüfen';end if;
 if k='dependency' and v->>'state'='Erledigt' and (process_state((v->>'target')::uuid)->>'closed') is distinct from 'true' then raise exception 'Vorgänger nicht abgeschlossen';end if;
 if k in ('incident','customer','dependency','contact','document') then
 due:=nullif(v->>'due','')::date;tid:=r.task;
 if v->>'state' in ('Erledigt','Verworfen') then
 null;
 elsif due is not null or k in ('incident','dependency') then
 if tid is null or not exists(select from gewerkora_v2.case_tasks where id=tid and done_at is null) then
 insert into gewerkora_v2.case_tasks(job_id,created_by,title,due_on) values(j,a,'Prüfen · '||left(sub,95),coalesce(due,current_date+1)) returning id into tid;
 else update gewerkora_v2.case_tasks set due_on=coalesce(due,due_on),title='Prüfen · '||left(sub,95) where id=tid and job_id=j;end if;
 end if;
 end if;
 if not own and exists(select from cockpit_events where actor=a and created>now()-interval '1 hour' offset 9) then raise exception 'Bitte später erneut versuchen';end if;
 if not own and p_data ? 'upload' then
 if length(p_data::text)>1500000 then raise exception 'Datei zu groß';end if;
 result:=case_file_write_record(j,'upload',(p_data->'upload')||jsonb_build_object('confirmed',true,'category','other','candidate',null,'offer',null,'note','Testportal · '||sub),a);
 v:=v||jsonb_build_object('file',result->>'file_id');
 end if;
 insert into cockpit_events(item,ver,kind,job,actor,data,task) values(i,n+1,k,j,a,v,tid);
 if tid is not null and v->>'state' in ('Erledigt','Verworfen') then update gewerkora_v2.case_tasks set done_at=now() where id=tid and job_id=j and done_at is null;end if;
 return jsonb_build_object('item',i,'ver',n+1,'task',tid);
end $$;

revoke all on function gewerkora_erp.cockpit_run(uuid,text,jsonb) from public,anon,authenticated;
create function public.gw_cockpit(p_op text,p_data jsonb default '{}') returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
begin
 if exists(select from gewerkora_v2.owner_identity where user_id=auth.uid()) then
 perform gewerkora_admin_security.require_lease();
 if p_data->>'kind' in ('consent','link','security','customer','bank','release','capacity') or p_data#>>'{data,state}'='Abgenommen' then perform gewerkora_admin_security.require_fresh();end if;
 end if;
 return gewerkora_erp.cockpit_run(auth.uid(),p_op,p_data);
end $$;
revoke all on function public.gw_cockpit(text,jsonb) from public,anon;
grant execute on function public.gw_cockpit(text,jsonb) to authenticated;

-- Enforce outstanding linked checks on every task completion path.
create function gewerkora_erp.guard_cockpit_task() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 if old.done_at is null and new.done_at is not null and exists(select from gewerkora_erp.cockpit_latest where task=new.id and kind in ('incident','customer','dependency','document') and data->>'state' not in ('Erledigt','Verworfen')) then
 raise exception 'Zuerst den verknüpften Vorgang in der Unternehmenssteuerung klären';end if;
 return new;
end $$;
revoke all on function gewerkora_erp.guard_cockpit_task() from public,anon,authenticated;
create trigger cockpit_task before update of done_at on gewerkora_v2.case_tasks for each row execute function gewerkora_erp.guard_cockpit_task();
-- Only incidents can be resolved from step 32, with a record of the result.
-- Keep customer responses, document reviews and predecessor checks with the owner.
create function gewerkora_erp.staff_incident(a uuid,j uuid,t uuid,note text) returns void language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare x cockpit_events;
begin
 select * into x from cockpit_latest where job=j and task=t and kind='incident' and data->>'state' not in ('Erledigt','Verworfen');
 if not found then return;end if;
 if access26(a,j,1,1) is distinct from 'direct' or access26(a,j,32,10) is distinct from 'direct' or length(trim(coalesce(note,'')))<4 then raise exception 'Freigabe oder Ergebnis fehlt';end if;
 insert into cockpit_events(item,ver,kind,job,actor,data,task) values(x.item,x.ver+1,x.kind,x.job,a,x.data||jsonb_build_object('state','Erledigt','result',note),t);
end $$;
revoke all on function gewerkora_erp.staff_incident(uuid,uuid,uuid,text) from public,anon,authenticated;
do $$
declare src text:=pg_get_functiondef('public.gw_staff28(uuid,integer,jsonb)'::regprocedure);
begin
 if strpos(src,'update gewerkora_v2.case_tasks set done_at=now()')=0 then raise exception 'R28 revision prüfen';end if;
 src:=replace(src,'update gewerkora_v2.case_tasks set done_at=now()','perform staff_incident(a,j,task,note);update gewerkora_v2.case_tasks set done_at=now()');
 src:=replace(src,$a$'title',title,'due',due_on$a$,$b$'title',title,'due',due_on,'linked',(select x.kind from cockpit_latest x where x.task=case_tasks.id and x.kind in ('dependency','incident','customer','document'))$b$);
 execute src;
end $$;
