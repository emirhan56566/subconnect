create table gewerkora_erp.work27(id uuid primary key default gen_random_uuid(),actor uuid not null,kind text not null,job uuid references gewerkora_v2.jobs(id) on delete cascade,data jsonb not null,rev int not null default 1,changed timestamptz not null default now());
alter table gewerkora_erp.work27 enable row level security;
revoke all on gewerkora_erp.work27 from public,anon,authenticated;
create index work27_job on gewerkora_erp.work27(job,kind);
create unique index work27_layout on gewerkora_erp.work27(actor) where kind='layout';
create unique index work27_profile on gewerkora_erp.work27(job) where kind='profile';
create function gewerkora_erp.hub27(a uuid,op text,d jsonb) returns jsonb language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare own boolean:=exists(select from gewerkora_v2.owner_identity where user_id=a);
 j uuid:=nullif(d->>'job','')::uuid; ident uuid:=nullif(d->>'id','')::uuid; v jsonb:=d->'data'; k text:=d->>'kind'; rec work27; t uuid; target uuid; dt date:=(now() at time zone 'Europe/Berlin')::date;
begin
 if a is null or not exists(select from gewerkora_v2.settings where singleton and staging_enabled) or coalesce(length(d::text),99999)>22000 then raise exception 'Kein Zugriff';end if;
 if not own and not exists(select from gewerkora_v2.staff_members m left join team26 x on x.uid=m.user_id where m.user_id=a and m.active and coalesce(x.cfg->>'enabled','true')='true') then raise exception 'Kein Teamzugriff';end if;
 if op='knowledge' then return (select coalesce(jsonb_agg(r order by r.changed desc),'[]') from work27 r where kind='article' or (kind in ('question','vote','lesson') and (own or actor=a)));end if;
 if op='overview' and own then
 return jsonb_build_object(
 'layout',(select to_jsonb(l) from work27 l where actor=a and kind='layout'),
 'cases',(select coalesce(jsonb_agg(r),'[]') from (
 select b.id,b.title,b.region,b.kind,b.sector,b.created_at,w.stage,w.followup_on,w.next_action,
 (select code from case_numbers where job_id=b.id and kind='order') ord,
 (select code from case_numbers where job_id=b.id and kind='inquiry') ref,
 (select count(*) from gewerkora_v2.case_tasks where job_id=b.id and done_at is null) tasks,
 (select min(due_on) from gewerkora_v2.case_tasks where job_id=b.id and done_at is null) deadline,
 (select min(valid_until) from received_offers where job_id=b.id) offer_end,
 (select min(due) from assign26 where job=b.id) assigned_due,
 (select m.display_name from assign26 g join gewerkora_v2.staff_members m on m.user_id=g.person and m.active where job=b.id and phase=0) assignee,
 (select count(*) from gewerkora_v2.case_candidates where job_id=b.id) firms,
 greatest(w.updated_at,b.created_at,(select max(updated_at) from call_sessions where job_id=b.id),(select max(changed) from work27 where job=b.id),(select max(created_at) from process_events where job_id=b.id)) activity,
 p.data->>'client' client,p.data->>'parent' parent,
 (select count(*) from support_tickets s where s.job_id=b.id and coalesce((select state from support_events where ticket_id=s.id order by id desc limit 1),'open')<>'resolved') tickets
 from gewerkora_v2.jobs b left join gewerkora_v2.case_work w on w.job_id=b.id left join work27 p on p.job=b.id and p.kind='profile' where b.kind in ('request','direct','sos') and not exists(select from case_list_disposition where job_id=b.id and state<>'active') order by b.created_at desc)r),
 'bills',(select coalesce(jsonb_agg(z),'[]') from (select i.job_id job,b.document_number num,b.gross_cents gross,b.issue_date issued,i.due_on due,coalesce((select sum(cents) from payment_entries where document_id=b.id),0) paid from case_invoices i join gewerkora_billing.test_documents b on b.id=i.document_id where b.cancellation_id is null and not exists(select from gewerkora_billing.test_documents c where c.original_id=b.id and c.kind='cancellation'))z),
 'reminders',(select coalesce(jsonb_agg(z),'[]') from (select id,job,kind,data->>'title' title,data->>'due' due from work27 where kind in ('draft','record','amendment','contact') and data->>'due'<>'' and coalesce(data->>'state','') not in ('Erledigt','Verworfen'))z),
 'checks',(select coalesce(jsonb_agg(z),'[]') from (select m.name,e.payload->>'name' title,e.payload->>'expires_on' due from (select distinct on(entry_id) * from partner_master_entries where kind='certificate' order by entry_id,id desc)e join partner_master m on e.master_id=m.id where nullif(e.payload->>'expires_on','')::date<=dt+30 and coalesce(e.payload->>'active','true')<>'false')z),
 'team',(select coalesce(jsonb_agg(z),'[]') from (select m.user_id uid,m.display_name name,x.cfg->>'role' position,m.active,x.released,x.version,(select count(*) from work27 where kind='lesson' and actor=m.user_id and changed>now()-interval '365 days') lessons,(select count(*) from assign26 where person=m.user_id) assigned,(select count(*) from gewerkora_v2.staff_assignments where assignee=m.user_id and state<>'accepted') open_tasks from gewerkora_v2.staff_members m left join team26 x on x.uid=m.user_id)z),
 'queue',(select count(*) from queue26 where state='offen'),
 'backups',(select max(completed_on) from capacity_backup_evidence),
 'files',(select count(*) from files26 where state='offen'),
 'invites',(select count(*) from staff_invites where state in ('failed','prepared','sending') or state='sent' and expires_at<=now()),
 'questions',(select count(*) from work27 where kind='question' and not exists(select from work27 h where h.kind='article' and lower(h.data->>'title')=lower(work27.data->>'title'))));
 end if;
 if op='cancel_access' and own then
 update work27 set kind='ended',changed=now() where id=ident and kind='exception' and job=j;
 if not found then raise exception 'Recht nicht mehr aktuell';end if;
 insert into log26(actor,op,job,detail) values(a,op,j,'Sonderrecht beendet');
 return '{"ok":true}';
 end if;
 if op='handover' and own then
 target:=(d->>'target')::uuid;
 perform 1 from gewerkora_v2.staff_members where user_id in (target,ident) order by user_id for update;
 if ident is null or target=ident or not exists(select from team26 x join gewerkora_v2.staff_members m on m.user_id=x.uid where uid=target and m.active and released and passed and cfg->>'enabled'='true') then raise exception 'Freigegebenes Zielkonto auswählen';end if;
 if (select count(*) from assign26 where person=ident) is distinct from (d->>'count')::int then raise exception 'Zuweisungen geändert';end if;
 update assign26 set person=target where person=ident;
 update gewerkora_v2.staff_assignments set assignee=target,updated_at=now() where assignee=ident and state<>'accepted';
 update gewerkora_v2.staff_members set active=false where user_id=ident;
 if not found then raise exception 'Konto fehlt';end if;
 insert into log26(actor,op,subject_id,detail) values(a,op,ident,'Übergabe an '||target);
 return '{"ok":true}';
 end if;
 if op='detail' or k in ('exception','profile','record','amendment','contact','draft','risk','task') then
 if not own then raise exception 'Nur Inhaber';end if;
 perform 1 from gewerkora_v2.jobs where id=j and kind in ('request','direct','sos') for update;
 if not found or exists(select from case_list_disposition where job_id=j and state<>'active') then raise exception 'Akte nicht aktiv';end if;
 elsif j is not null then raise exception 'Falsche Zuordnung';end if;
 if op='detail' then
 return jsonb_build_object('records',(select coalesce(jsonb_agg(r order by r.changed desc),'[]') from work27 r where job=j),
 'contact',(select contact_name from gewerkora_v2.request_contacts where job_id=j),
 'duplicates',(select coalesce(jsonb_agg(distinct y.job_id),'[]') from gewerkora_v2.request_contacts x join gewerkora_v2.request_contacts y on x.job_id<>y.job_id and (nullif(lower(trim(x.contact_email)),'')=lower(trim(y.contact_email)) or nullif(regexp_replace(x.contact_phone,'[^0-9]','','g'),'')=regexp_replace(y.contact_phone,'[^0-9]','','g')) where x.job_id=j),
 'offers',(select coalesce(jsonb_agg(z),'[]') from (select o.reference,o.amount_cents,o.basis,o.valid_until,o.start_on,o.end_on,o.description,c.name,q.qualification,q.capacity from received_offers o join gewerkora_v2.case_candidates c on c.id=o.candidate_id left join gewerkora_v2.candidate_checks q on q.candidate_id=c.id where o.job_id=j)z),
 'budget',budget_snapshot(j)->'payload',
 'history',(select coalesce(jsonb_agg(z),'[]') from (select job_id job,updated_at at_time,'Gespräch' kind,summary title from call_sessions where job_id=j union all select job_id,recorded_at,kind,title from case_entries where job_id=j union all select job_id,created_at,'Anhang',filename from case_file_archive where job_id=j union all select job_id,created_at,'Dokument · '||state,title from order_doc_versions where job_id=j union all select job_id,created_at,'Entwurf',subject from case_mail_drafts where job_id=j union all select job_id,created_at,'Betrieb · '||channel,content from process_contact_records where job_id=j order by 2 desc limit 200)z),
 'progress',process_state(j)->'steps',
 'firms',(select coalesce(jsonb_agg(z),'[]') from (select m.id,m.name,m.website,
 (select count(*) from partner_master_links l where l.master_id=m.id) uses,
 exists(select from partner_master_links l where l.master_id=m.id and l.job_id=j) linked,
 exists(select from partner_master_links l join gewerkora_v2.jobs b on b.id=l.job_id join gewerkora_v2.jobs y on y.id=j where l.master_id=m.id and lower(b.region)=lower(y.region)) nearby,
 (select round(avg((e.payload->>'score')::numeric),1) from (select distinct on(entry_id) payload from partner_master_entries where kind='rating' and master_id=m.id order by entry_id,id desc)e) rating,
 exists(select from (select distinct on(entry_id) payload from partner_master_entries where kind='certificate' and master_id=m.id order by entry_id,id desc)e where nullif(e.payload->>'expires_on','')::date<dt) expired,
 (select data->>'state' from work27 where kind='risk' and data->>'firm'=m.id::text order by changed desc limit 1) risk
 from partner_master m order by linked desc,nearby desc,rating desc nulls last limit 100)z));
 end if;
 if op is distinct from 'save' or k is null or k not in ('exception','profile','record','amendment','contact','draft','risk','task','article','question','vote','lesson','layout') or (not own and k not in ('question','vote','lesson')) or coalesce(length(trim(v->>'title')),0) not between 1 and 200 or length(v::text)>13000 then raise exception 'Eingaben oder Berechtigung prüfen';end if;
 if k='article' and coalesce(length(trim(v->>'text')),0)<5 then raise exception 'Antwort fehlt';end if;
 if k='exception' then
 target:=(v->>'person')::uuid;
 if ident is not null or coalesce(v->>'level','') not in ('read','submit','none') or coalesce((v->>'step')::int,0) not between 1 and 35 or (v->>'step')::int between 27 and 31 or nullif(v->>'start','')::date is null or nullif(v->>'end','')::date is null or (v->>'end')::date < greatest(dt,(v->>'start')::date) or (v->>'end')::date-(v->>'start')::date>30 or not exists(select from team26 x join gewerkora_v2.staff_members m on x.uid=m.user_id where uid=target and m.active and x.released and x.passed) then raise exception 'Zielkonto, Schritt und Zeitraum bis 31 Tage prüfen';end if;
 v:=v||jsonb_build_object('profile',(select version from team26 where uid=target));
 update work27 set kind='ended',changed=now() where job=j and kind='exception' and data->>'person'=target::text and data->>'step'=v->>'step';
 end if;
 if k='profile' then
 target:=nullif(v->>'parent','')::uuid;
 perform pg_advisory_xact_lock(hashtext('gw.parents'));
 if target=j or target is not null and (not exists(select from gewerkora_v2.jobs where id=target and kind in ('request','direct','sos')) or exists(select from work27 where kind='profile' and ((job=target and data->>'parent'<>'') or data->>'parent'=j::text))) then raise exception 'Nur Hauptakte und direkte Teilaufträge zulässig';end if;
 end if;
 if k='risk' and not exists(select from partner_master where id=(v->>'firm')::uuid) then raise exception 'Betrieb fehlt';end if;
 if k='lesson' then
 if not coalesce(case v->>'title' when 'Anfrage prüfen' then v->>'answer'='b' when 'Daten schützen' then v->>'answer'='c' when 'Kundenentscheidung' then v->>'answer'='a' when 'Kosten vergleichen' then v->>'answer'='c' when 'Reklamation' then v->>'answer'='b' when 'Auftrag abschließen' then v->>'answer'='a' when 'Rückruf' then v->>'answer'='c' when 'Dateien prüfen' then v->>'answer'='b' else false end,false) then raise exception 'Noch nicht richtig. Lies den Praxishinweis und versuche es erneut.';end if;
 v:=jsonb_build_object('title',v->>'title','passed',true);
 end if;
 if k in ('vote','lesson','question') then
 perform pg_advisory_xact_lock(hashtext(a::text||k||lower(v->>'title')));
 select id into ident from work27 where actor=a and kind=k and lower(data->>'title')=lower(v->>'title') limit 1;
 end if;
 if k in ('task','amendment') and ident is null then
 if (process_state(j)->>'closed')::boolean or nullif(v->>'due','')::date is null then raise exception 'Akte abgeschlossen oder Termin fehlt';end if;
 if exists(select from gewerkora_v2.case_tasks where job_id=j and title=left(case when k='amendment' then 'Nachtrag · ' else '' end||(v->>'title'),120) and done_at is null) then raise exception 'Aufgabe bereits offen';end if;
 insert into gewerkora_v2.case_tasks(job_id,title,due_on,created_by) values(j,left(case when k='amendment' then 'Nachtrag · ' else '' end||(v->>'title'),120),(v->>'due')::date,a) returning id into t;
 v:=v||jsonb_build_object('task',t);
 end if;
 if ident is null then insert into work27(actor,kind,job,data) values(a,k,j,v) returning * into rec;
 else
 update work27 set data=case when kind in ('amendment','task') then v||jsonb_build_object('task',data->'task') else v end,rev=rev+1,changed=now() where id=ident and actor=a and job is not distinct from j and kind=k and (k in ('question','vote','lesson') or rev=(d->>'rev')::int) returning * into rec;
 if not found then raise exception 'Stand geändert. Bitte neu laden.';end if;
 end if;
 if k not in ('layout','vote','question','lesson') then insert into log26(actor,op,job,detail) values(a,'R27',j,k||' · '||rec.id||' · '||rec.rev);end if;
 return to_jsonb(rec);
end $$;
revoke all on function gewerkora_erp.hub27(uuid,text,jsonb) from public,anon,authenticated;
create function public.gw_work27(p_op text,p_data jsonb default '{}') returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
begin
 if exists(select from gewerkora_v2.owner_identity where user_id=auth.uid()) then
 perform gewerkora_admin_security.require_lease();
 if p_op in ('handover','cancel_access') or p_data->>'kind' in ('exception','article','risk') then perform gewerkora_admin_security.require_fresh();end if;
 end if;
 return gewerkora_erp.hub27(auth.uid(),p_op,p_data);
end $$;
revoke all on function public.gw_work27(text,jsonb) from public,anon;
grant execute on function public.gw_work27(text,jsonb) to authenticated;

create or replace function gewerkora_erp.access26(a uuid,j uuid,n int,p int) returns text language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select coalesce((select h.data->>'level' from work27 h where h.kind='exception' and h.job=j and h.data->>'person'=a::text and h.data->>'step'=n::text and h.data->>'profile'=t.version::text and (now() at time zone 'Europe/Berlin')::date between (h.data->>'start')::date and (h.data->>'end')::date order by h.changed desc limit 1),t.cfg->'rights'->>(n-1)) from team26 t join gewerkora_v2.staff_members m on m.user_id=t.uid and m.active
 where t.uid=a and t.released and t.passed and t.cfg->>'enabled'='true' and (coalesce(t.cfg->>'required','')='' or exists(select from files26 g where g.person=a and g.kind=t.cfg->>'required' and g.state='geprüft' and (g.expires is null or g.expires>=(now() at time zone 'Europe/Berlin')::date)))
 and scope26(a,(select person from assign26 where job=j and phase in(0,p) order by phase desc limit 1)) $$;

create or replace function public.gw_team_26(p_op text,p_data jsonb default '{}') returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare who27 uuid:=auth.uid();o jsonb;own boolean:=exists(select from gewerkora_v2.owner_identity where user_id=who27);
begin
 if own then
 perform gewerkora_admin_security.require_lease();
 if p_op in ('configure','release','verify','download','decide') then perform gewerkora_admin_security.require_fresh();end if;
 end if;
 o:=gewerkora_erp.run26(who27,p_op,p_data);
 if p_op='overview' and not own then
 o:=jsonb_set(o,'{queue}',(select coalesce(jsonb_agg(q),'[]') from jsonb_array_elements(o->'queue') q where gewerkora_erp.access26(who27,(q->>'job')::uuid,(q#>>'{body,ord}')::int,(q#>>'{body,phase_no}')::int)<>'none'));
 if o->>'leader' is distinct from 'true' then
 o:=jsonb_set(o,'{jobs}',(select coalesce(jsonb_agg(b),'[]') from jsonb_array_elements(o->'jobs') b where exists(select from generate_series(1,35) n where gewerkora_erp.access26(who27,(b->>'id')::uuid,n,case when n<=3 then 1 when n<=10 then 2 when n<=13 then 3 when n<=16 then 4 when n<=18 then 5 when n<=21 then 6 when n<=24 then 7 when n<=26 then 8 when n<=31 then 9 else 10 end)<>'none')));
 end if;end if;
 return o;
end $$;


create function gewerkora_erp.guard_file27() returns trigger language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
begin
 if new.payload is null or octet_length(new.payload) not between 8 and 1048576 or not coalesce(case new.mime
 when 'application/pdf' then substring(new.payload from 1 for 5)=decode('255044462d','hex')
 when 'image/png' then substring(new.payload from 1 for 8)=decode('89504e470d0a1a0a','hex')
 when 'image/jpeg' then substring(new.payload from 1 for 3)=decode('ffd8ff','hex') else false end,false) then raise exception 'Dateiformat oder Größe prüfen';end if;
 perform pg_advisory_xact_lock(hashtext(new.person::text));
 if exists(select from files26 where person=new.person and state='offen' and kind=new.kind and payload=new.payload) then raise exception 'Nachweis liegt bereits zur Prüfung vor';end if;
 return new;
end $$;
revoke all on function gewerkora_erp.guard_file27() from public,anon,authenticated;
create trigger guard_file27 before insert on gewerkora_erp.files26 for each row execute function gewerkora_erp.guard_file27();
