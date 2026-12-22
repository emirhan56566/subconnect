create table gewerkora_erp.team26(
 uid uuid primary key references gewerkora_v2.staff_members(user_id) on delete cascade,
 cfg jsonb not null default '{}', personal jsonb not null default '{}', bank jsonb, pending jsonb,
 passed boolean default false, released boolean default false, version bigint default 1);
create table gewerkora_erp.files26(id uuid primary key default gen_random_uuid(),person uuid references gewerkora_erp.team26(uid) on delete cascade, kind text, expires date, mime text, payload bytea, state text default 'offen', note text, created timestamptz default now());
create table gewerkora_erp.assign26(job uuid references gewerkora_v2.jobs(id) on delete cascade,phase int check(phase between 0 and 10),person uuid references gewerkora_erp.team26(uid) on delete cascade,due date,primary key(job,phase));
create table gewerkora_erp.queue26(id uuid primary key default gen_random_uuid(),person uuid,job uuid,step text,body jsonb,created timestamptz default now(),state text default 'offen',reviewer uuid);
create table gewerkora_erp.log26(id bigint generated always as identity primary key,actor uuid,op text,subject_id uuid,job uuid,detail text,created timestamptz default now());
create table gewerkora_erp.presets26(name text primary key,rights jsonb);
do $$ declare t text;begin foreach t in array array['team26','files26','assign26','queue26','log26','presets26'] loop
 execute format('alter table gewerkora_erp.%I enable row level security',t);
 execute format('revoke all on gewerkora_erp.%I from public,anon,authenticated',t);
end loop;end $$;
create function gewerkora_erp.scope26(a uuid,b uuid) returns boolean language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select exists(select from team26 x join team26 y on y.uid=b join gewerkora_v2.staff_members m on m.user_id=y.uid and m.active where x.uid=a and x.cfg->>'enabled'='true' and y.cfg->>'enabled'='true' and
 (a=b or x.cfg->>'scope'='Alle' or (x.cfg->>'department'=y.cfg->>'department' and (x.cfg->>'scope'='Abteilung' or x.cfg->>'scope'='Team' and x.cfg->>'team'=y.cfg->>'team')) or (y.cfg->>'deputy'=a::text and (now() at time zone 'Europe/Berlin')::date between (y.cfg->>'start')::date and (y.cfg->>'end')::date))) $$;
create function gewerkora_erp.access26(a uuid,j uuid,n int,p int) returns text language sql stable set search_path=pg_catalog,gewerkora_erp as $$
 select t.cfg->'rights'->>(n-1) from team26 t join gewerkora_v2.staff_members m on m.user_id=t.uid and m.active
 where t.uid=a and t.released and t.passed and t.cfg->>'enabled'='true' and (coalesce(t.cfg->>'required','')='' or exists(select from files26 g where g.person=a and g.kind=t.cfg->>'required' and g.state='geprüft' and (g.expires is null or g.expires>=(now() at time zone 'Europe/Berlin')::date)))
 and scope26(a,(select person from assign26 where job=j and phase in(0,p) order by phase desc limit 1)) $$;
create function gewerkora_erp.run26(a uuid,op text,d jsonb) returns jsonb language plpgsql set search_path=pg_catalog,gewerkora_erp as $$
declare own boolean:=exists(select from gewerkora_v2.owner_identity where user_id=a);
 u uuid:=coalesce((d->>'uid')::uuid,a); j uuid:=(d->>'job')::uuid; fid uuid:=(d->>'id')::uuid; c jsonb; me jsonb; leader boolean; h jsonb; s jsonb; w jsonb; x jsonb; k text; r text; p int; z jsonb:='{}'; b jsonb:=d->'body'; q queue26; actor uuid:=a; mode text; rev bigint; today date:=(now() at time zone 'Europe/Berlin')::date;
begin
 if a is null or d is null or length(d::text)>1550000 then raise exception 'Ungültige Eingabe';end if;
 if not own then
 perform 1 from gewerkora_v2.staff_members where user_id=a and active for share;
 if not found then raise exception 'Kein Teamzugriff';end if;
 select cfg into me from team26 where uid=a for share;
 if me->>'enabled'='false' then raise exception 'Zugang gesperrt';end if;
 end if;
 leader:=own or coalesce(me->>'leader'='true' and exists(select from team26 where uid=a and released),false);
 if op='overview' then
 return jsonb_build_object('actor',a,'owner',own,'leader',leader,
 'people',(select coalesce(jsonb_agg(jsonb_build_object('uid',m.user_id,'name',m.display_name,'active',m.active,'passed',t.passed,'released',t.released,'version',t.version,'cfg',case when own or t.uid=a then t.cfg else jsonb_build_object('role',t.cfg->>'role','team',t.cfg->>'team','department',t.cfg->>'department','boss',t.cfg->>'boss') end) order by m.display_name),'[]') from gewerkora_v2.staff_members m left join team26 t on t.uid=m.user_id where own or m.user_id=a or leader and scope26(a,m.user_id)),
 'personal',(select jsonb_build_object('data',personal,'bank',bank,'pending',pending) from team26 where uid=a),
 'banks',(select coalesce(jsonb_agg(jsonb_build_object('uid',uid,'pending',pending)),'[]') from team26 where own and pending is not null),
 'files',(select coalesce(jsonb_agg(to_jsonb(f)-'payload' order by created desc),'[]') from files26 f where own or person=a),
 'presets',(select coalesce(jsonb_agg(t),'[]') from presets26 t where own),
 'jobs',(select coalesce(jsonb_agg(t),'[]') from (select id,title,region from gewerkora_v2.jobs v where kind in('request','direct','sos') and not exists(select from case_list_disposition where job_id=v.id and state<>'active') and (own or exists(select from assign26 g where g.job=v.id and scope26(a,g.person) and (leader or exists(select from team26 where uid=a and released)))) order by created_at desc)t),
 'assignments',(select coalesce(jsonb_agg(g),'[]') from assign26 g where own or (leader or person=a or exists(select from team26 where uid=a and released)) and scope26(a,person)),
 'queue',(select coalesce(jsonb_agg(t),'[]') from queue26 t where state='offen' and (own or person=a or leader and scope26(a,person) and access26(a,job,(body->>'ord')::int,(body->>'phase_no')::int) in ('approve','direct'))),
 'history',(select coalesce(jsonb_agg(t),'[]') from (select * from log26 where own or log26.actor=a order by id desc limit 50)t));
 elsif own and op='configure' then
 c:=d->'cfg';
 perform 1 from gewerkora_v2.staff_members where user_id=u for update;
 if not found or u=a or coalesce(length(trim(c->>'role')),0)<2 or coalesce(length(trim(c->>'department')),0)<1 or coalesce(length(trim(c->>'team')),0)<1 or coalesce(c->>'scope','') not in ('Eigene','Team','Abteilung','Alle') or jsonb_array_length(c->'rights') is distinct from 35 or exists(select from jsonb_array_elements_text(c->'rights') v where v is null or v not in ('none','read','submit','approve','direct')) or (c->>'boss')=u::text or c->>'deputy'=u::text or (c ? 'deputy' and ((c->>'start')::date is null or (c->>'end')::date is null or (c->>'start')::date>(c->>'end')::date)) then raise exception 'Rollenprofil prüfen';end if;
 if coalesce((select version from team26 where uid=u),0) is distinct from (d->>'version')::bigint then raise exception 'Profil wurde geändert. Neu laden.';end if;
 if exists(with recursive path(id) as (select nullif(c->>'boss','')::uuid union select nullif(t.cfg->>'boss','')::uuid from team26 t join path on t.uid=path.id) select from path where id=u) then raise exception 'Kreis in der Teamstruktur';end if;
 insert into team26(uid,cfg) values(u,c) on conflict(uid) do update set cfg=c,version=team26.version+1,released=false,passed=case when team26.cfg->>'role'=c->>'role' then team26.passed else false end;
 if c->>'enabled'='false' then update gewerkora_v2.staff_members set active=false where user_id=u;end if;
 if length(trim(d->>'preset'))>1 then insert into presets26 values(trim(d->>'preset'),c->'rights') on conflict(name) do update set rights=excluded.rights;end if;
 elsif own and op='release' then
 update team26 t set released=true,version=version+1 where uid=u and passed and cfg->>'enabled'='true' and version=(d->>'version')::bigint and length(trim(personal->>'name'))>1 and personal->>'intro'='true' and (coalesce(cfg->>'required','')='' or exists(select from files26 where person=u and kind=cfg->>'required' and state='geprüft' and (expires is null or expires>=today)));
 if not found then raise exception 'Profil, Einführung, Schulung oder Nachweis fehlt';end if;
 elsif not own and u=a and op in('personal','bank','quiz','upload') then
 if me is null then raise exception 'Bitte zuerst das Rollenprofil anlegen lassen';end if;
 if op='personal' and jsonb_typeof(b)='object' and length(b::text)<12000 then update team26 set personal=b,released=released and coalesce(length(trim(b->>'name'))>1 and b->>'intro'='true',false) where uid=a;
 elsif op='bank' and b->>'iban' ~ '^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$' and length(trim(b->>'name'))>1 then update team26 set pending=b where uid=a;
 elsif op='quiz' and d->>'answers'='bac' and d->>'role'=me->>'role' then update team26 set passed=true where uid=a;
 elsif op='upload' and d->>'mime' in ('application/pdf','image/jpeg','image/png') and length(d->>'data') between 10 and 1400000 and length(trim(d->>'kind')) between 2 and 80 then
 insert into files26(person,kind,expires,mime,payload) values(a,d->>'kind',nullif(d->>'expires','')::date,d->>'mime',decode(d->>'data','base64'));
 else raise exception 'Eingaben, Dateigröße oder Antworten prüfen';end if;
 elsif op='download' then
 insert into log26(actor,op,subject_id) select a,op,person from files26 where id=fid and (own or person=a);
 select jsonb_build_object('mime',mime,'data',encode(payload,'base64')) into strict z from files26 where id=fid and (own or person=a);return z;
 elsif own and op='document' then
 update files26 set state=case when d->>'accept'='yes' then 'geprüft' else 'zurück' end,note=left(d->>'note',300) where id=fid and person=u and state='offen';if not found then raise exception 'Bereits geprüft';end if;
 elsif own and op='verify' and u<>a then
 update team26 set bank=case when d->>'accept'='yes' then pending else bank end,pending=null where uid=u and pending=b and pending is not null;if not found then raise exception 'Daten geändert';end if;
 elsif leader and op='assign' then
 p:=(d->>'phase')::int;
 perform 1 from gewerkora_v2.jobs where id=j for update;
 if not own and (me->>'scope'='Eigene' or not scope26(a,u) or u=a or not scope26(a,(select person from assign26 where job=j and phase in(0,p) order by phase desc limit 1)) or exists(select from assign26 where job=j and phase=p and person=a)) then raise exception 'Außerhalb des Teams';end if;
 if d->>'remove'='yes' and own then delete from assign26 where job=j and phase=p;
 else insert into assign26 values(j,p,u,nullif(d->>'due','')::date) on conflict(job,phase) do update set person=u,due=excluded.due;end if;
 elsif op in ('case','write','decide') then
 if op='decide' then
 select * into strict q from queue26 where id=fid and state='offen' for update;
 if q.person=a then raise exception 'Keine Selbstfreigabe';end if;
 j:=q.job;b:=q.body;actor:=q.person;u:=actor;
 end if;
 perform 1 from gewerkora_v2.jobs where id=j and kind in('request','sos','direct') for update;
 if not found or exists(select from case_list_disposition where job_id=j and state<>'active') or not (own or exists(select from assign26 where job=j and scope26(a,person))) then raise exception 'Keine Zuweisung';end if;
 s:=process_state(j);
 if op='case' then
 if not own and not exists(select from jsonb_array_elements(s->'steps') st where access26(a,j,(st->>'ord')::int,(st->>'phase_no')::int)<>'none') then raise exception 'Kein freigegebener Schritt';end if;
 w:=process_work_read_record(j);
 z:=jsonb_build_object('steps','[]'::jsonb,'fields',process_work_fields(),'numbers',w->'numbers','pilot',s->'pilot','closed',s->'closed');
 for x in select value from jsonb_array_elements(s->'steps') loop
 k:=x->>'key';r:=case when own then 'read' else access26(a,j,(x->>'ord')::int,(x->>'phase_no')::int) end;
 if r is null or r='none' then continue;end if;
 z:=jsonb_set(z,'{steps}',(z->'steps')||jsonb_build_array((x-'actor')||jsonb_build_object('right',r,'review',w->'reviews'->k,'annotation',w->'notes'->k)));
 if k='request' then z:=z||jsonb_build_object('intake',w->'intake');end if;
 if k='contact' then z:=z||jsonb_build_object('contact',w->'contact');end if;
 if k='budget_review' then z:=z||jsonb_build_object('budget',s->'budget');end if;
 if k='lv_created' then z:=z||jsonb_build_object('lv',w->'lv');end if;
 if k='candidates' then z:=z||jsonb_build_object('candidates',w->'candidates');end if;
 if k='offers' then z:=z||jsonb_build_object('offers',w->'offers');end if;
 if k='contacted' then z:=z||jsonb_build_object('contacts',w->'contacts');end if;
 if k='schedule' then z:=z||jsonb_build_object('schedule',s->'schedule');end if;
 if k='invoice' then z:=z||jsonb_build_object('invoice',s->'invoice');end if;
 if k in ('proof','report','contract_review') then
 z:=z||jsonb_build_object(k,(select jsonb_build_object('id',id,'document',document_id,'title',title,'body',body,'state',state) from order_doc_versions where job_id=j and kind=case k when 'proof' then 'service_evidence' when 'report' then 'completion_report' else 'order_confirmation' end order by id desc limit 1));
 end if;
 end loop;
 return z;
 end if;
 k:=b->>'key';mode:=b->>'mode';h:=b->'data';
 select value into strict x from jsonb_array_elements(s->'steps') where value->>'key'=k;
 p:=(x->>'phase_no')::int;r:=access26(actor,j,(x->>'ord')::int,p);
 if op='decide' then
 if not own and not(leader and scope26(a,actor) and coalesce(access26(a,j,(x->>'ord')::int,p),'none') in ('approve','direct')) then raise exception 'Freigaberecht fehlt';end if;
 update queue26 set state=case when d->>'accept'='yes' then 'genehmigt' else 'zurück' end,reviewer=a where id=fid;
 if d->>'accept' is distinct from 'yes' then insert into log26(actor,op,subject_id,job,detail) values(a,op,u,j,'Zurück · '||k);return z;end if;
 end if;
 if (x->>'ord')::int between 27 and 30 then raise exception 'Inhaberaktion';end if;
 if coalesce(r,'none') not in ('direct','submit') or (op='decide' and r<>'submit') or x->>'hash' is distinct from b->>'hash' or (s->>'closed')::boolean or (x->>'pilot_block')::boolean or h->>'confirmed' is distinct from 'true' or length(b::text)>26000 then raise exception 'Schritt gesperrt, geändert oder ohne Schreibrecht';end if;
 if greatest((h->>'amount_cents')::bigint,(h->>'min_cents')::bigint,(h->>'gross_cents')::bigint,case when k='decision' then (select (v->>'amount_cents')::bigint from jsonb_array_elements(process_work_read_record(j)->'offers') v where v->>'id'=h->>'offer') end) > (select (cfg->>'limit')::bigint from team26 where uid=actor) then raise exception 'Betragsgrenze überschritten';end if;
 if op='write' and mode='preview' and k in ('contract_review','proof','report') then
 select id, jsonb_build_object('body',body,'title',title) into strict rev,z from order_doc_versions where job_id=j and document_id=(h->>'document')::uuid and kind=case k when 'proof' then 'service_evidence' when 'report' then 'completion_report' else 'order_confirmation' end order by id desc limit 1;
 if rev is distinct from (h->>'revision')::bigint then raise exception 'Dokument geändert';end if;
 insert into order_doc_previews(version_id,actor_id,session_id) values(rev,actor,actor) on conflict do nothing;
 return z;
 elsif op='write' and r='submit' then
 if exists(select from queue26 where job=j and person=a and step=k and state='offen') then raise exception 'Schritt liegt bereits zur Prüfung vor';end if;
 insert into queue26(person,job,step,body) values(a,j,k,b||jsonb_build_object('ord',x->'ord','phase_no',p));
 elsif mode='note' or mode='review' or (mode='contact' and k='contacted') or (mode='offer' and k='offers') or (mode='request_edit' and k='request') then
 perform process_work_write_record(j,k,mode,x->>'hash',h,actor);
 elsif mode='budget' and k='budget_review' then perform budget_record(j,coalesce((h->>'revision')::bigint,0),h||'{"mode":"fixed","timing":"fixed"}',true,actor);
 elsif mode='lv' and k='lv_created' then perform lv_save_record(j,coalesce((h->>'revision')::bigint,0),h,actor);
 elsif mode='candidate' and k='candidates' and length(trim(h->>'name')) between 2 and 120 then
 insert into gewerkora_v2.case_candidates(job_id,name,status,created_by) values(j,h->>'name','found',actor);
 elsif mode='capacity' and k='capacity' and length(trim(h->>'evidence'))>=5 and length(trim(h->>'capacity_note'))>=5 and exists(select from gewerkora_v2.case_candidates where id=(h->>'candidate')::uuid and job_id=j) then
 insert into gewerkora_v2.candidate_checks(candidate_id,qualification,evidence,capacity,capacity_note,checked_by) values((h->>'candidate')::uuid,'reviewed',h->>'evidence','available',h->>'capacity_note',actor) on conflict(candidate_id) do update set qualification='reviewed',evidence=excluded.evidence,capacity='available',capacity_note=excluded.capacity_note,checked_by=actor,checked_at=now();
 elsif mode='convert' and k='order_number' and not (s->>'pilot')::boolean and exists(select from jsonb_array_elements(s->'steps') v where v->>'key'='decision' and v->>'done'='true') then perform issue_case_number(j,'order','owner_conversion');
 elsif mode='plan' and k='schedule' and (h->>'amount_cents')::bigint>0 and (h->>'start')::date<=(h->>'end')::date then
 insert into process_schedules(job_id,start_on,end_on,agreed_amount_cents,actor_id) values(j,(h->>'start')::date,(h->>'end')::date,(h->>'amount_cents')::bigint,actor)
 on conflict(job_id) do update set start_on=excluded.start_on,end_on=excluded.end_on,agreed_amount_cents=excluded.agreed_amount_cents,actor_id=excluded.actor_id,revision=process_schedules.revision+1,updated_at=now();
 elsif mode='fee' and k='fee' and (h->>'gross_cents')::bigint>0 and h->>'payer_side' in ('buyer','supplier') then
 insert into fee_plans(job_id,actor_id,payer_side,gross_cents,scope,success_condition,due_condition) values(j,actor,h->>'payer_side',(h->>'gross_cents')::bigint,h->>'scope',h->>'success_condition',h->>'due_condition');
 elsif (k='proof' and mode='acceptance') or (k='report' and mode='final') then
 select coalesce(max(id),0) into rev from quality_records where job_id=j and kind=mode;
 perform quality_record(j,mode,h,rev,actor);
 elsif mode in ('generate','checkdoc') and k in ('contract_review','proof','report') then
 if mode='generate' then perform order_doc_record(j,gen_random_uuid(),0,'generate',jsonb_build_object('kind',case k when 'proof' then 'service_evidence' when 'report' then 'completion_report' else 'order_confirmation' end),actor,a);
 else
 select id into strict rev from order_doc_versions where job_id=j and document_id=(h->>'document')::uuid and kind=case k when 'proof' then 'service_evidence' when 'report' then 'completion_report' else 'order_confirmation' end order by id desc limit 1;
 if rev is distinct from (h->>'revision')::bigint then raise exception 'Dokument geändert';end if;
 perform order_doc_record(j,(h->>'document')::uuid,rev,'review','{}',actor,actor);
 end if;
 elsif mode='finish' and k='internal_stage' and not exists(select from jsonb_array_elements(s->'steps') v where (v->>'ord')::int<34 and v->>'done'<>'true') then
 update gewerkora_v2.case_work set stage='done' where job_id=j;if not found then raise exception 'Interne Bearbeitung fehlt';end if;
 elsif mode='close' and k='closed' and x->>'eligible'='true' and s->>'preclose_ready'='true' and order_close_ready(order_close_snapshot(j)) then
 insert into order_closure_reviews(job_id,actor_id,snapshot) values(j,actor,order_close_snapshot(j)||jsonb_build_object('process_hash',s->>'process_hash'));
 else raise exception 'Aktion nicht zulässig oder Voraussetzungen fehlen';end if;
 else raise exception 'Keine Berechtigung';end if;
 insert into log26(actor,op,subject_id,job,detail) values(a,op,u,j,concat_ws(' · ',k,mode,c->>'role',d->>'accept',d->>'phase'));
 return z;
end $$;
revoke all on function gewerkora_erp.scope26(uuid,uuid),gewerkora_erp.access26(uuid,uuid,int,int),gewerkora_erp.run26(uuid,text,jsonb) from public,anon,authenticated;
create function gewerkora_erp.revoke26() returns trigger language plpgsql security definer set search_path=pg_catalog as $$
begin
 if old.active and not new.active then
 update gewerkora_erp.team26 set released=false,version=version+1 where uid=new.user_id;
 update gewerkora_erp.queue26 set state='gesperrt' where person=new.user_id and state='offen';
 end if;
 return new;
end $$;
revoke all on function gewerkora_erp.revoke26() from public,anon,authenticated;
create trigger revoke26 after update of active on gewerkora_v2.staff_members for each row execute function gewerkora_erp.revoke26();
create function public.gw_team_26(p_op text,p_data jsonb default '{}') returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
begin
 if exists(select from gewerkora_v2.owner_identity where user_id=auth.uid()) then
 perform gewerkora_admin_security.require_lease();
 if p_op in ('configure','release','verify','download','decide') then perform gewerkora_admin_security.require_fresh();end if;
 end if;
 return gewerkora_erp.run26(auth.uid(),p_op,p_data);
end $$;
revoke all on function public.gw_team_26(text,jsonb) from public,anon;
grant execute on function public.gw_team_26(text,jsonb) to authenticated;


