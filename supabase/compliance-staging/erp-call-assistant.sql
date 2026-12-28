begin;
create table gewerkora_erp.call_template_versions (
 id bigint generated always as identity primary key,
 config jsonb not null,
 created_at timestamptz not null default now(),
 actor_id uuid
);
alter table gewerkora_erp.call_template_versions enable row level security;
revoke all on gewerkora_erp.call_template_versions from public,anon,authenticated,service_role;
insert into gewerkora_erp.call_template_versions(config) values ($config${"opening":"Guten Tag, hier spricht [Mitarbeitername] von Gewerkora. Ich melde mich wegen Ihrer Anfrage [Projekt]. Damit wir geeignete Fachbetriebe finden, würde ich gerne einige Angaben mit Ihnen abstimmen. Haben Sie gerade ein paar Minuten Zeit?","closing":"Vielen Dank für Ihre Angaben. Ich fasse die wichtigsten Punkte noch einmal zusammen. Habe ich alles richtig verstanden? Wir prüfen Ihre Anforderungen und melden uns mit den nächsten Schritten. Haben Sie noch Fragen? Vielen Dank und auf Wiederhören.","prompts":{"contact.name":"Mit wem spreche ich / wer ist der Auftraggeber?","contact.company":"Handelt es sich um ein Unternehmen? Wie lautet der Firmenname?","contact.address":"Wie lautet Ihre Anschrift für die interne Kundenakte?","contact.phone":"Unter welcher Telefonnummer können wir Sie erreichen?","contact.email":"Unter welcher E-Mail-Adresse können wir Sie erreichen?","lv.description":"Welche Arbeiten sollen konkret durchgeführt werden und welches Ergebnis wünschen Sie?","lv.location":"An welchem Ort sollen die Arbeiten ausgeführt werden?","lv.materials":"Welche Materialien, Ausführungen und Qualitätsanforderungen wünschen Sie?","lv.conditions":"Wie ist der Zugang? Gibt es Einschränkungen, Arbeitszeiten oder Besonderheiten vor Ort?","lv.responsibilities":"Wer stellt Material, Arbeitsmittel und Vorleistungen bereit?","lv.options":"Welche Zusatzleistungen wären gewünscht?","lv.exclusions":"Welche Leistungen sollen ausdrücklich nicht enthalten sein?","lv.questions":"Welche Angaben oder Unterlagen fehlen noch?","budget.mode":"Haben Sie ein festes Budget, einen Kostenrahmen oder ist das Budget noch offen?","budget.basis":"Ist der genannte Betrag netto oder brutto?","budget.start":"Wann sollen die Arbeiten frühestens beginnen?","budget.end":"Bis wann sollen die Arbeiten abgeschlossen sein?","budget.offer_due":"Bis wann benötigen Sie die Angebote?","budget.latest_start":"Wann müssen die Arbeiten spätestens beginnen?","budget.timing":"Wie verbindlich sind die Termine?"},"extras":{"Allgemein":["Sind Sie selbst Auftraggeber oder handeln Sie im Auftrag einer anderen Person?","Wer trifft die endgültige Auftragsentscheidung?","Wer ist Ansprechpartner vor Ort?","Welche Vorarbeiten wurden bereits durchgeführt?","Liegen Fotos, Pläne oder technische Unterlagen vor?","Was ist besonders wichtig: Preis, Qualität oder Geschwindigkeit?","Sind weitere Fachbetriebe beteiligt?"],"Bodenbelag":["Welcher Bodenbelag ist momentan vorhanden?","Muss der vorhandene Belag entfernt und entsorgt werden?","Falls Rückbau erforderlich: Welche Menge und Entsorgungsanforderungen sind bekannt?","Welchen neuen Belag wünschen Sie?","Muss der Untergrund vorbereitet werden?","Sollen Sockelleisten enthalten sein?","Sind die Räume leer oder möbliert?"],"Tiefbau":["Welche Strecke, Fläche oder Tiefe betrifft das Vorhaben?","Welche Oberflächen müssen geöffnet und wiederhergestellt werden?","Liegen Leitungs- und Lagepläne vor?","Welche Zugänge oder Zufahrtsbeschränkungen bestehen?","Sind Zuständigkeiten für Genehmigungen und Absicherung geklärt?"],"Elektroinstallation":["Welche Bereiche oder Anschlüsse sollen bearbeitet werden?","Handelt es sich um Neuinstallation, Erweiterung oder Sanierung?","Liegen Bestandspläne oder Fotos vor?","Sind besondere Ausstattungswünsche bekannt?"],"Sanitär_Heizung_Klima":["Welche Anlagen oder Räume sind betroffen?","Was ist die gewünschte Ausstattung?","Müssen Bestandsanlagen entfernt werden?","Liegen Informationen zum vorhandenen System vor?"],"Dach":["Um welche Dachart und ungefähre Fläche handelt es sich?","Welche Schäden oder geplanten Leistungen sind bekannt?","Sind Zugang und Gerüstbedarf geklärt?","Liegen Fotos oder Pläne vor?"],"Trockenbau":["Welche Wände, Decken oder Räume sind betroffen?","Welche Maße und gewünschten Eigenschaften sind bekannt?","Sind Aussparungen, Türen oder Installationen geplant?"],"Garten_Landschaftsbau":["Welche Flächen und Außenbereiche sollen bearbeitet werden?","Welche Materialien und Bepflanzung wünschen Sie?","Sind Erdarbeiten, Abtransport oder Entsorgung erforderlich?"],"Gebäudereinigung":["Welche Flächen und Räume sollen gereinigt werden?","Einmalige oder regelmäßige Reinigung?","Welche besonderen Reinigungsanforderungen und Zeiten bestehen?"],"Malerarbeiten":["Welche Räume, Flächen und Untergründe sind betroffen?","Welche Vorbereitungsarbeiten sind erforderlich?","Welche Farben und Oberflächen wünschen Sie?"],"Fenster_Türen":["Wie viele Fenster oder Türen sind betroffen?","Welche Maße und Ausführungen sind bekannt?","Sind Demontage, Entsorgung und Nebenarbeiten erforderlich?"],"Abriss":["Welche Bauteile sollen entfernt werden?","Welche Mengen und Materialien sind bekannt?","Sind Zugänglichkeit, Abtransport und Entsorgung geklärt?","Liegen Informationen zu möglichen Schadstoffen vor?"]}}$config$::jsonb);
create table gewerkora_erp.call_sessions (
 id uuid primary key default gen_random_uuid(),
 job_id uuid not null references gewerkora_v2.jobs(id) on delete cascade,
 template_id bigint not null references gewerkora_erp.call_template_versions(id),
 actor_id uuid not null,
 revision bigint not null default 1,
 started_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 ended_at timestamptz,
 payload jsonb not null default '{}'::jsonb,
 summary text not null default '',
 outcome text not null default '',
 check (jsonb_typeof(payload)='object'),
 check (length(payload::text)<=100000)
);
create unique index call_sessions_one_active on gewerkora_erp.call_sessions(job_id) where ended_at is null;
create index call_sessions_job_history on gewerkora_erp.call_sessions(job_id,started_at desc);
alter table gewerkora_erp.call_sessions enable row level security;
revoke all on gewerkora_erp.call_sessions from public,anon,authenticated,service_role;

create function gewerkora_erp.call_template_read() returns jsonb
language plpgsql security definer set search_path=pg_catalog as $$
declare t gewerkora_erp.call_template_versions%rowtype;
begin
 perform gewerkora_admin_security.require_lease();
 select * into strict t from gewerkora_erp.call_template_versions order by id desc limit 1;
 return jsonb_build_object('internal_only',true,'id',t.id::text,'config',t.config);
end $$;
create function gewerkora_erp.call_template_write(p_expected bigint,p_config jsonb) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $$
declare t gewerkora_erp.call_template_versions%rowtype; a record; q jsonb; rev bigint;
begin
 perform gewerkora_admin_security.require_lease();
 if jsonb_typeof(p_config) is distinct from 'object' or length(p_config::text)>45000 or jsonb_typeof(p_config->'prompts') is distinct from 'object' or jsonb_typeof(p_config->'extras') is distinct from 'object' or length(btrim(coalesce(p_config->>'opening',''))) not between 3 and 2000 or length(btrim(coalesce(p_config->>'closing',''))) not between 3 and 2000 then raise exception 'Invalid call template';end if;
 lock table gewerkora_erp.call_template_versions in share row exclusive mode;
 select * into strict t from gewerkora_erp.call_template_versions order by id desc limit 1;
 if t.id is distinct from p_expected then raise exception 'Call template changed' using errcode='40001';end if;
 if exists(select 1 from jsonb_object_keys(p_config->'prompts') k where not (t.config->'prompts' ? k)) or exists(select 1 from jsonb_object_keys(t.config->'prompts') k where not (p_config->'prompts' ? k)) then raise exception 'Mapped field labels must be retained';end if;
 for a in select * from jsonb_each(p_config->'prompts') loop
  if jsonb_typeof(a.value) is distinct from 'string' or length(btrim(a.value#>>'{}')) not between 3 and 280 then raise exception 'Invalid prompt';end if;
 end loop;
 if not (p_config->'extras' ? 'Allgemein') or (select count(*) from jsonb_object_keys(p_config->'extras'))>24 then raise exception 'Invalid question catalog';end if;
 for a in select * from jsonb_each(p_config->'extras') loop
  if length(a.key) not between 2 and 80 or jsonb_typeof(a.value) is distinct from 'array' or jsonb_array_length(a.value)>30 then raise exception 'Invalid question catalog';end if;
  for q in select value from jsonb_array_elements(a.value) loop
   if jsonb_typeof(q) is distinct from 'string' or length(btrim(q#>>'{}')) not between 3 and 280 then raise exception 'Invalid question';end if;
  end loop;
 end loop;
 insert into gewerkora_erp.call_template_versions(config,actor_id) values(p_config,auth.uid()) returning id into rev;
 return jsonb_build_object('recorded',true,'internal_only',true,'id',rev::text);
end $$;

create function gewerkora_erp.call_read(p_job uuid) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $$
declare j gewerkora_v2.jobs%rowtype; a gewerkora_admin_security.case_contact_history%rowtype; c gewerkora_v2.request_contacts%rowtype; l gewerkora_erp.lv_versions%rowtype; s gewerkora_erp.call_sessions%rowtype; t gewerkora_erp.call_template_versions%rowtype; hist jsonb; draft_reviews jsonb; sch gewerkora_erp.process_schedules%rowtype;
begin
 perform gewerkora_admin_security.require_lease();
 select * into strict j from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct');
 select * into a from gewerkora_admin_security.case_contact_history where job_id=p_job order by id desc limit 1;
 select * into c from gewerkora_v2.request_contacts where job_id=p_job;
 select * into l from gewerkora_erp.lv_versions where job_id=p_job order by id desc limit 1;
 select * into sch from gewerkora_erp.process_schedules where job_id=p_job;
 select * into s from gewerkora_erp.call_sessions where job_id=p_job and ended_at is null;
 if s.id is null then select * into strict t from gewerkora_erp.call_template_versions order by id desc limit 1;
 else select * into strict t from gewerkora_erp.call_template_versions where id=s.template_id;end if;
 select coalesce(jsonb_agg(to_jsonb(h) order by h.started_at desc),'[]') into hist from (select id,started_at,ended_at,outcome,summary,template_id::text from gewerkora_erp.call_sessions where job_id=p_job and ended_at is not null order by started_at desc limit 20) h;
 select coalesce(jsonb_object_agg(k,v),'{}') into draft_reviews from (select distinct on(e.key) substring(e.key from 8) k,e.value v from gewerkora_erp.call_sessions ss cross join lateral jsonb_each(ss.payload) e where ss.job_id=p_job and e.key like 'review:%' order by e.key,ss.updated_at desc) q;
 return jsonb_build_object('internal_only',true,'job_id',p_job,'title',j.title,'region',j.region,'sector',j.sector,'active',not exists(select 1 from gewerkora_erp.case_list_disposition where job_id=p_job and state<>'active'),'session',case when s.id is null then null else jsonb_build_object('id',s.id,'revision',s.revision::text,'started_at',s.started_at,'updated_at',s.updated_at,'payload',s.payload) end,
 'template',jsonb_build_object('id',t.id::text,'config',t.config),'history',hist,'review_drafts',draft_reviews,
 'contact',jsonb_build_object('revision',coalesce(a.id,0)::text,'value',jsonb_build_object('name',coalesce(a.name,c.contact_name,''),'company',coalesce(a.company,''),'address',coalesce(a.address,''),'phone',coalesce(a.phone,c.contact_phone,''),'email',coalesce(a.email,c.contact_email,''))),
 'lv',jsonb_build_object('revision',coalesce(l.id,0)::text,'value',l.payload,'source_description',j.public_description),
 'budget',gewerkora_erp.budget_snapshot(p_job),'schedule',jsonb_build_object('revision',coalesce(sch.revision,0)::text,'value',jsonb_build_object('start_on',sch.start_on,'end_on',sch.end_on,'agreed_amount_cents',sch.agreed_amount_cents::text),'allowed',exists(select 1 from gewerkora_erp.case_numbers where job_id=p_job and kind='order')),'request_budget',j.budget_cents::text);
end $$;

create function gewerkora_erp.call_write(p_job uuid,p_session uuid,p_expected bigint,p_action text,p_section text,p_data jsonb,p_base text) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $$
declare s gewerkora_erp.call_sessions%rowtype; t bigint; act uuid:=auth.uid(); r jsonb; base text; result text:='draft'; detail text:=''; v jsonb; k text; st jsonb; step jsonb; spec jsonb; v_outcome text; v_summary text; task_title text;
begin
 perform gewerkora_admin_security.require_lease();
 if act is null or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>30000 then raise exception 'Invalid call data';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found or exists(select 1 from gewerkora_erp.case_list_disposition where job_id=p_job and state<>'active') then raise exception 'Active case required';end if;
 select * into s from gewerkora_erp.call_sessions where job_id=p_job and ended_at is null for update;
 if p_action='start' then
  if s.id is null then select max(id) into t from gewerkora_erp.call_template_versions;
   insert into gewerkora_erp.call_sessions(job_id,template_id,actor_id) values(p_job,t,act) returning * into s;
  end if;
  return jsonb_build_object('recorded',true,'internal_only',true,'external_action',false,'id',s.id,'revision',s.revision::text);
 end if;
 if s.id is null or s.id is distinct from p_session or s.revision is distinct from p_expected then raise exception 'Call session changed; refresh' using errcode='40001';end if;
 if p_action='save' then
  if p_section not in ('contact','lv','budget','schedule','extra','meta') and p_section not in ('review:customer_review','review:scope_review','review:lv_customer','review:decision','review:schedule','review:monitor','review:support','review:success') then raise exception 'Invalid call section';end if;
  if p_section in ('contact','lv','budget','schedule') then
   if coalesce(p_base,'') !~ '^[0-9]{1,20}$' then raise exception 'Base revision required';end if;
   base:=p_base;
   -- Keep draft even if existing domain validation rejects an incomplete answer.
   begin
    if p_section='contact' then
     if exists(select 1 from jsonb_object_keys(p_data) as z(field_name) where z.field_name not in ('name','company','address','phone','email')) then raise exception 'Invalid contact fields';end if;
     if length(coalesce(p_data->>'name',''))>160 or length(coalesce(p_data->>'company',''))>160 or length(coalesce(p_data->>'address',''))>500 or length(coalesce(p_data->>'phone',''))>80 or length(coalesce(p_data->>'email',''))>254 then raise exception 'Invalid contact fields';end if;
     r:=gewerkora_admin_security.case_contact_add(p_job,p_data->>'name',p_data->>'company',p_data->>'address',p_data->>'phone',p_data->>'email','Telefonische Ergänzung aus Gesprächsassistent (interne Angaben; keine Identitätsänderung)',base::bigint);
    elsif p_section='lv' then
     r:=gewerkora_erp.lv_save_record(p_job,base::bigint,p_data,act);
    elsif p_section='budget' then
     r:=gewerkora_erp.budget_record(p_job,base::bigint,p_data||jsonb_build_object('confirmed',false),false,act);
    elsif p_section='schedule' then
     if p_data->>'confirmed_agreed' is distinct from 'true' or not exists(select 1 from gewerkora_erp.case_numbers where job_id=p_job and kind='order') then raise exception 'Actual order agreement required';end if;
     if nullif(p_data->>'start_on','')::date>nullif(p_data->>'end_on','')::date or (p_data->>'agreed_amount_cents')<>'' and (p_data->>'agreed_amount_cents')::bigint not between 1 and 10000000000 then raise exception 'Invalid agreed schedule';end if;
     r:=gewerkora_erp.process_schedule_write(p_job,nullif(p_data->>'start_on','')::date,nullif(p_data->>'end_on','')::date,nullif(p_data->>'agreed_amount_cents','')::bigint,base::bigint);
     select revision::text into base from gewerkora_erp.process_schedules where job_id=p_job;
     r:=r||jsonb_build_object('revision',base);
    end if;
    if r->>'recorded' is distinct from 'true' or r->>'external_action' is distinct from 'false' or r->>'revision' is null then raise exception 'Save unavailable';end if;
    base:=r->>'revision';result:='applied';
   exception when serialization_failure then result:='conflict';detail:='Zwischenzeitlich geänderte Daten. Bitte neue Daten laden und Änderungen vergleichen.';
   when others then result:='pending';detail:='Gesprächsentwurf gespeichert. Pflichtangaben, Mengen, E-Mail, Termine oder Beträge prüfen; noch nicht im Zielbereich übernommen.';
   end;
  elsif p_section like 'review:%' then
   k:=substring(p_section from 8);spec:=gewerkora_erp.process_work_fields()->k;
   if exists(select 1 from jsonb_object_keys(p_data) as z(field_name) where not exists(select 1 from jsonb_array_elements(spec) f where f->>0=z.field_name)) then raise exception 'Invalid review draft field';end if;
   result:='review';
  else result:='draft';end if;
  v:=jsonb_build_object('data',p_data,'base',base,'status',result,'detail',detail,'saved_at',now());
  update gewerkora_erp.call_sessions set revision=revision+1,updated_at=now(),payload=payload||jsonb_build_object(p_section,v) where id=s.id returning * into s;
 elsif p_action='confirm_budget' then
  if p_data->>'confirmed' is distinct from 'true' or coalesce(p_base,'') !~ '^[0-9]{1,20}$' then raise exception 'Actual customer confirmation required';end if;
  v:=gewerkora_erp.budget_snapshot(p_job);
  if v->>'revision' is distinct from p_base or v->'payload' is null or v->'payload'='null'::jsonb then raise exception 'Budget changed' using errcode='40001';end if;
  r:=gewerkora_erp.budget_record(p_job,p_base::bigint,v->'payload'||jsonb_build_object('confirmed',true),true,act);
  base:=r->>'revision';result:='confirmed';
  update gewerkora_erp.call_sessions set revision=revision+1,updated_at=now(),payload=payload||jsonb_build_object('budget',jsonb_build_object('data',v->'payload'||jsonb_build_object('confirmed',true),'base',base,'status',result,'detail','','saved_at',now())) where id=s.id returning * into s;
 elsif p_action='reset_section' then
  if p_section not in ('contact','lv','budget','schedule','extra','meta') and p_section not in ('review:customer_review','review:scope_review','review:lv_customer','review:decision','review:schedule','review:monitor','review:support','review:success') then raise exception 'Invalid call section';end if;
  update gewerkora_erp.call_sessions set revision=revision+1,updated_at=now(),payload=payload-p_section where id=s.id returning * into s;
  result:='reset';
 elsif p_action='confirm_review' then
  if p_section not in ('review:customer_review','review:scope_review','review:lv_customer','review:decision','review:schedule','review:monitor','review:support','review:success') or s.payload->p_section->>'status' is distinct from 'review' or p_data->>'confirmed' is distinct from 'true' then raise exception 'Explicit current review required';end if;
  k:=substring(p_section from 8);st:=gewerkora_erp.process_state(p_job);select x into strict step from jsonb_array_elements(st->'steps') x where x->>'key'=k;
  if step->>'hash' is distinct from p_base then raise exception 'Process evidence changed' using errcode='40001';end if;
  r:=gewerkora_erp.process_work_write_record(p_job,k,'review',p_base,s.payload->p_section->'data'||jsonb_build_object('confirmed',true),act);
  if r->>'recorded' is distinct from 'true' then raise exception 'Review unavailable';end if;
  result:='confirmed';
  update gewerkora_erp.call_sessions set revision=revision+1,updated_at=now(),payload=jsonb_set(payload,array[p_section,'status'],'"confirmed"'::jsonb) where id=s.id returning * into s;
 elsif p_action='finish' then
  v_outcome:=p_data->>'outcome';v_summary:=btrim(coalesce(p_data->>'summary',''));task_title:=btrim(coalesce(p_data->>'task_title',''));
  if v_outcome is null or v_outcome not in ('Gespräch geführt','Nicht erreicht','Rückruf vereinbart','Abgebrochen') or length(v_summary) not between 1 and 1500 or length(task_title)>200 then raise exception 'Invalid conversation summary';end if;
  if exists(select 1 from jsonb_each(s.payload) q where q.value->>'status' in ('pending','conflict')) and p_data->>'ack_pending' is distinct from 'true' then raise exception 'Unapplied drafts require explicit acknowledgement';end if;
  perform gewerkora_erp.case_quick_record(p_job,'note',jsonb_build_object('category','Telefonat Kunde','title','Gesprächsassistent · '||v_outcome,'body',v_summary),act);
  if task_title<>'' then perform gewerkora_erp.case_quick_record(p_job,'task',jsonb_build_object('title',task_title,'description','Folgeaufgabe aus Kundenanruf. Gesprächsprotokoll prüfen.','priority','normal','due_on',coalesce(p_data->>'due_on',''),'assignee',''),act);end if;
  update gewerkora_erp.call_sessions set revision=revision+1,updated_at=now(),ended_at=now(),outcome=v_outcome,summary=v_summary where id=s.id returning * into s;
  result:='finished';
 else raise exception 'Invalid call action';end if;
 return jsonb_build_object('recorded',true,'internal_only',true,'external_action',false,'id',s.id,'revision',s.revision::text,'status',result,'base',base,'detail',detail,'section',p_section);
end $$;
create function public.gw_erp_call_read(p_job uuid) returns jsonb language sql set search_path=pg_catalog as $$ select gewerkora_erp.call_read(p_job) $$;
create function public.gw_erp_call_write(p_job uuid,p_session uuid,p_expected bigint,p_action text,p_section text,p_data jsonb,p_base text) returns jsonb language sql set search_path=pg_catalog as $$ select gewerkora_erp.call_write(p_job,p_session,p_expected,p_action,p_section,p_data,p_base) $$;
create function public.gw_erp_call_template_read() returns jsonb language sql set search_path=pg_catalog as $$select gewerkora_erp.call_template_read()$$;
create function public.gw_erp_call_template_write(p_expected bigint,p_config jsonb) returns jsonb language sql set search_path=pg_catalog as $$select gewerkora_erp.call_template_write(p_expected,p_config)$$;
revoke all on function gewerkora_erp.call_read(uuid),gewerkora_erp.call_write(uuid,uuid,bigint,text,text,jsonb,text),gewerkora_erp.call_template_read(),gewerkora_erp.call_template_write(bigint,jsonb),public.gw_erp_call_read(uuid),public.gw_erp_call_write(uuid,uuid,bigint,text,text,jsonb,text),public.gw_erp_call_template_read(),public.gw_erp_call_template_write(bigint,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.call_read(uuid),gewerkora_erp.call_write(uuid,uuid,bigint,text,text,jsonb,text),gewerkora_erp.call_template_read(),gewerkora_erp.call_template_write(bigint,jsonb),public.gw_erp_call_read(uuid),public.gw_erp_call_write(uuid,uuid,bigint,text,text,jsonb,text),public.gw_erp_call_template_read(),public.gw_erp_call_template_write(bigint,jsonb) to authenticated;
create function gewerkora_erp.call_history(p_job uuid,p_session uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $history$
declare s gewerkora_erp.call_sessions%rowtype;
begin perform gewerkora_admin_security.require_lease();select * into strict s from gewerkora_erp.call_sessions where id=p_session and job_id=p_job and ended_at is not null;
return jsonb_build_object('internal_only',true,'id',s.id,'job_id',s.job_id,'started_at',s.started_at,'ended_at',s.ended_at,'summary',s.summary,'outcome',s.outcome,'payload',s.payload);end $history$;
create function public.gw_erp_call_history(p_job uuid,p_session uuid) returns jsonb language sql set search_path=pg_catalog as $history$ select gewerkora_erp.call_history(p_job,p_session) $history$;
revoke all on function gewerkora_erp.call_history(uuid,uuid),public.gw_erp_call_history(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.call_history(uuid,uuid),public.gw_erp_call_history(uuid,uuid) to authenticated;
commit;
 then raise exception 'Actual customer confirmation required';end if;
  v:=gewerkora_erp.budget_snapshot(p_job);
  if v->>'revision' is distinct from p_base or v->'payload' is null or v->'payload'='null'::jsonb then raise exception 'Budget changed' using errcode='40001';end if;
  r:=gewerkora_erp.budget_record(p_job,p_base::bigint,v->'payload'||jsonb_build_object('confirmed',true),true,act);
  base:=r->>'revision';result:='confirmed';
  update gewerkora_erp.call_sessions set revision=revision+1,updated_at=now(),payload=payload||jsonb_build_object('budget',jsonb_build_object('data',v->'payload'||jsonb_build_object('confirmed',true),'base',base,'status',result,'detail','','saved_at',now())) where id=s.id returning * into s;
 elsif p_action='reset_section' then
  if p_section not in ('contact','lv','budget','schedule','extra','meta') and p_section not in ('review:customer_review','review:scope_review','review:lv_customer','review:decision','review:schedule','review:monitor','review:support','review:success') then raise exception 'Invalid call section';end if;
  update gewerkora_erp.call_sessions set revision=revision+1,updated_at=now(),payload=payload-p_section where id=s.id returning * into s;
  result:='reset';
 elsif p_action='confirm_review' then
  if p_section not in ('review:customer_review','review:scope_review','review:lv_customer','review:decision','review:schedule','review:monitor','review:support','review:success') or s.payload->p_section->>'status' is distinct from 'review' or p_data->>'confirmed' is distinct from 'true' then raise exception 'Explicit current review required';end if;
  k:=substring(p_section from 8);st:=gewerkora_erp.process_state(p_job);select x into strict step from jsonb_array_elements(st->'steps') x where x->>'key'=k;
  if step->>'hash' is distinct from p_base then raise exception 'Process evidence changed' using errcode='40001';end if;
  r:=gewerkora_erp.process_work_write_record(p_job,k,'review',p_base,s.payload->p_section->'data'||jsonb_build_object('confirmed',true),act);
  if r->>'recorded' is distinct from 'true' then raise exception 'Review unavailable';end if;
  result:='confirmed';
  update gewerkora_erp.call_sessions set revision=revision+1,updated_at=now(),payload=jsonb_set(payload,array[p_section,'status'],'"confirmed"'::jsonb) where id=s.id returning * into s;
 elsif p_action='finish' then
  v_outcome:=p_data->>'outcome';v_summary:=btrim(coalesce(p_data->>'summary',''));task_title:=btrim(coalesce(p_data->>'task_title',''));
  if v_outcome is null or v_outcome not in ('Gespräch geführt','Nicht erreicht','Rückruf vereinbart','Abgebrochen') or length(v_summary) not between 1 and 1500 or length(task_title)>200 then raise exception 'Invalid conversation summary';end if;
  if exists(select 1 from jsonb_each(s.payload) q where q.value->>'status' in ('pending','conflict')) and p_data->>'ack_pending' is distinct from 'true' then raise exception 'Unapplied drafts require explicit acknowledgement';end if;
  perform gewerkora_erp.case_quick_record(p_job,'note',jsonb_build_object('category','Telefonat Kunde','title','Gesprächsassistent · '||v_outcome,'body',v_summary),act);
  if task_title<>'' then perform gewerkora_erp.case_quick_record(p_job,'task',jsonb_build_object('title',task_title,'description','Folgeaufgabe aus Kundenanruf. Gesprächsprotokoll prüfen.','priority','normal','due_on',coalesce(p_data->>'due_on',''),'assignee',''),act);end if;
  update gewerkora_erp.call_sessions set revision=revision+1,updated_at=now(),ended_at=now(),outcome=v_outcome,summary=v_summary where id=s.id returning * into s;
  result:='finished';
 else raise exception 'Invalid call action';end if;
 return jsonb_build_object('recorded',true,'internal_only',true,'external_action',false,'id',s.id,'revision',s.revision::text,'status',result,'base',base,'detail',detail,'section',p_section);
end $$;
create function public.gw_erp_call_read(p_job uuid) returns jsonb language sql set search_path=pg_catalog as $$ select gewerkora_erp.call_read(p_job) $$;
create function public.gw_erp_call_write(p_job uuid,p_session uuid,p_expected bigint,p_action text,p_section text,p_data jsonb,p_base text) returns jsonb language sql set search_path=pg_catalog as $$ select gewerkora_erp.call_write(p_job,p_session,p_expected,p_action,p_section,p_data,p_base) $$;
create function public.gw_erp_call_template_read() returns jsonb language sql set search_path=pg_catalog as $$select gewerkora_erp.call_template_read()$$;
create function public.gw_erp_call_template_write(p_expected bigint,p_config jsonb) returns jsonb language sql set search_path=pg_catalog as $$select gewerkora_erp.call_template_write(p_expected,p_config)$$;
revoke all on function gewerkora_erp.call_read(uuid),gewerkora_erp.call_write(uuid,uuid,bigint,text,text,jsonb,text),gewerkora_erp.call_template_read(),gewerkora_erp.call_template_write(bigint,jsonb),public.gw_erp_call_read(uuid),public.gw_erp_call_write(uuid,uuid,bigint,text,text,jsonb,text),public.gw_erp_call_template_read(),public.gw_erp_call_template_write(bigint,jsonb) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.call_read(uuid),gewerkora_erp.call_write(uuid,uuid,bigint,text,text,jsonb,text),gewerkora_erp.call_template_read(),gewerkora_erp.call_template_write(bigint,jsonb),public.gw_erp_call_read(uuid),public.gw_erp_call_write(uuid,uuid,bigint,text,text,jsonb,text),public.gw_erp_call_template_read(),public.gw_erp_call_template_write(bigint,jsonb) to authenticated;
create function gewerkora_erp.call_history(p_job uuid,p_session uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $history$
declare s gewerkora_erp.call_sessions%rowtype;
begin perform gewerkora_admin_security.require_lease();select * into strict s from gewerkora_erp.call_sessions where id=p_session and job_id=p_job and ended_at is not null;
return jsonb_build_object('internal_only',true,'id',s.id,'job_id',s.job_id,'started_at',s.started_at,'ended_at',s.ended_at,'summary',s.summary,'outcome',s.outcome,'payload',s.payload);end $history$;
create function public.gw_erp_call_history(p_job uuid,p_session uuid) returns jsonb language sql set search_path=pg_catalog as $history$ select gewerkora_erp.call_history(p_job,p_session) $history$;
revoke all on function gewerkora_erp.call_history(uuid,uuid),public.gw_erp_call_history(uuid,uuid) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.call_history(uuid,uuid),public.gw_erp_call_history(uuid,uuid) to authenticated;

-- Include call records in the existing case data inventory.
CREATE OR REPLACE FUNCTION gewerkora_privacy.case_inventory(p_job uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
select jsonb_build_object(
 'case_exists',exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')),
 'contact',(select count(*) from gewerkora_v2.request_contacts where job_id=p_job)+(select count(*) from gewerkora_admin_security.case_contact_history where job_id=p_job),
 'messages',(select count(*) from gewerkora_v2.customer_messages where job_id=p_job)+(select count(*) from gewerkora_v2.messages where job_id=p_job)+(select count(*) from gewerkora_v2.case_notes where job_id=p_job)+(select count(*) from gewerkora_erp.candidate_case_events where job_id=p_job)+(select count(*) from gewerkora_erp.call_sessions where job_id=p_job),
 'tasks',(select count(*) from gewerkora_v2.case_tasks where job_id=p_job),
 'documents',(select count(*) from gewerkora_erp.documents where job_id=p_job)+(select count(*) from gewerkora_erp.order_doc_versions where job_id=p_job)+(select count(*) from gewerkora_erp.case_file_archive where job_id=p_job)+(select count(*) from gewerkora_erp.case_file_events where job_id=p_job),
 'finance',(select count(*) from gewerkora_erp.fee_plans where job_id=p_job)+(select count(*) from gewerkora_erp.case_invoices where job_id=p_job)+(select count(*) from gewerkora_billing.fee_drafts where job_id=p_job)+(select count(*) from gewerkora_v2.commissions where job_id=p_job),
 'offers_awards',(select count(*) from gewerkora_v2.offers where job_id=p_job)+(select count(*) from gewerkora_v2.awards where job_id=p_job)+(select count(*) from gewerkora_erp.received_offers where job_id=p_job),
 'mail',(select count(*) from gewerkora_mail.outbox where job_id=p_job),
 'support',(select count(*) from gewerkora_erp.support_tickets where job_id=p_job),
 'codes',(select count(*) from gewerkora_v2.guest_test_codes where job_id=p_job)+(select count(*) from gewerkora_erp.pilot_intake_log where job_id=p_job)+(select count(*) from gewerkora_erp.public_test_intake_log where job_id=p_job),
 'audit',(select count(*) from gewerkora_v2.audit_log where entity_id=p_job)+(select count(*) from gewerkora_erp.workspace_events where entity_id=p_job)+(select count(*) from gewerkora_admin_security.approval_intents where target_id=p_job)+(select count(*) from gewerkora_admin_security.approval_events where target_id=p_job)+(select count(*) from gewerkora_erp.partner_master_links where job_id=p_job)+(select count(*) from gewerkora_erp.partner_master_entries where job_id=p_job),
 'external_review_required',true,'complete_inventory',false)
$function$;
commit;

