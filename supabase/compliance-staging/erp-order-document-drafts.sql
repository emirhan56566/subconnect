-- Drafts are versioned, never represent a released legal document or actual invoice.
create table gewerkora_erp.order_doc_versions(
 id bigint generated always as identity primary key,
 document_id uuid not null, job_id uuid not null references gewerkora_v2.jobs(id),
 kind text not null check(kind in ('order_confirmation','mediation_agreement','withdrawal_notice','withdrawal_form','privacy_notice','mediation_evidence','order_sheet','completion_report','offer','terms','commission_agreement','service_evidence','early_start','payment_reminder','dunning','payment_confirmation','company_comparison')),
 title text not null check(length(btrim(title)) between 1 and 160),
 body text not null check(length(btrim(body)) between 1 and 16000),
 state text not null check(state in ('draft','reviewed')),
 actor_id uuid not null references auth.users(id), created_at timestamptz not null default now()
);
create index gw_order_doc_latest on gewerkora_erp.order_doc_versions(job_id,document_id,id desc);
alter table gewerkora_erp.order_doc_versions enable row level security;
revoke all on gewerkora_erp.order_doc_versions from public,anon,authenticated,service_role;
create trigger gw_order_doc_immutable before update or delete on gewerkora_erp.order_doc_versions for each row execute function gewerkora_admin_security.reject_mutation();
create table gewerkora_erp.order_doc_previews(
 version_id bigint not null references gewerkora_erp.order_doc_versions(id),
 actor_id uuid not null references auth.users(id),session_id uuid not null,
 viewed_at timestamptz not null default now(),primary key(version_id,actor_id,session_id)
);
alter table gewerkora_erp.order_doc_previews enable row level security;
revoke all on gewerkora_erp.order_doc_previews from public,anon,authenticated,service_role;
create function gewerkora_erp.order_doc_template(p_job uuid,p_kind text) returns jsonb
language plpgsql stable set search_path=pg_catalog as $gw$
declare j gewerkora_v2.jobs%rowtype; r gewerkora_v2.request_contacts%rowtype; f gewerkora_erp.fee_plans%rowtype; n jsonb; label text; content text; prefix text; payment text;
begin
 select * into strict j from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct');
 n:=gewerkora_erp.case_number_info(p_job);
 if n->>'order_number' is null then raise exception 'Order required';end if;
 select * into r from gewerkora_v2.request_contacts where job_id=p_job;
 select * into f from gewerkora_erp.fee_plans where job_id=p_job order by id desc limit 1;
 prefix:='Gewerkora – ENTWURF / keine Freigabe' ||chr(10)||'Anfrage: '||coalesce(n->>'inquiry_number','–')||chr(10)||'Auftrag: '||n->>'order_number'||chr(10)||'Projekt: '||j.title||chr(10)||'Region: '||j.region||chr(10)||'Auftraggeber: '||coalesce(r.contact_name,'[ergänzen]')||chr(10)||'Anschrift: [prüfen und ergänzen]'||chr(10)||'Kontakt: '||coalesce(r.contact_email,'[ergänzen]')||chr(10)||chr(10);
 payment:=case when f.id is null then '[Vergütung und Schuldner noch festlegen]' else 'Geplante Vergütung brutto: '||to_char(f.gross_cents/100.0,'FM9999999990.00')||' EUR; Schuldnerrolle: '||case f.payer_side when 'buyer' then 'Auftraggeber' else 'Fachbetrieb' end||chr(10)||'Leistungsumfang: '||f.scope||chr(10)||'Erfolgsbedingung: '||f.success_condition||chr(10)||'Fälligkeitsbedingung: '||f.due_condition end;
 case p_kind
 when 'order_confirmation' then label:='Auftragsbestätigung';content:='Interne Übernahme dokumentiert. Die rechtlich vereinbarte Vermittlungsleistung, Leistungsbeginn, Parteien und Bedingungen sind vor externer Bestätigung zu prüfen.'||chr(10)||'Projektbeschreibung: '||j.public_description||chr(10)||payment;
 when 'mediation_agreement' then label:='Vermittlungsvereinbarung';content:='Parteien, Rolle von Gewerkora als Vermittler (nicht ausführender Handwerksbetrieb), Leistungsumfang, Vergütung, Laufzeit, Kündigung und Verbraucherinformationen prüfen und vereinbaren.'||chr(10)||payment;
 when 'withdrawal_notice' then label:='Widerrufsbelehrung – Arbeitsentwurf';content:='Anwendbarkeit des Verbraucherwiderrufsrechts, Vertragstyp, Beginn der Frist, Empfängeranschrift, Folgen und gegebenenfalls vorzeitigen Leistungsbeginn prüfen. Gesetzliches Muster zutreffend ausfüllen: https://www.gesetze-im-internet.de/bgbeg/art_253anlage_1.html'||chr(10)||'[Freigegebenen Belehrungstext einsetzen; vor Vertragserklärung bereitstellen.]';
 when 'withdrawal_form' then label:='Muster-Widerrufsformular – Arbeitsentwurf';content:='Gesetzliches Muster: https://www.gesetze-im-internet.de/bgbeg/art_253anlage_2.html'||chr(10)||'An: [vollständiger Name, Anschrift, E-Mail des Unternehmers]'||chr(10)||'Hiermit widerrufe(n) ich/wir (*) den von mir/uns (*) abgeschlossenen Vertrag über die Erbringung der folgenden Dienstleistung (*) [Bezeichnung].'||chr(10)||'Bestellt am (*) / erhalten am (*): [Datum]'||chr(10)||'Name und Anschrift des/der Verbraucher(s): [Angaben]'||chr(10)||'Unterschrift (nur bei Mitteilung auf Papier), Datum.'||chr(10)||'(*) Unzutreffendes streichen. Vor Verwendung anhand des aktuellen gesetzlichen Musters prüfen.';
 when 'privacy_notice' then label:='Datenschutzhinweise – Arbeitsentwurf';content:='[Aktuelle freigegebene Datenschutzerklärung in unveränderter Fassung einsetzen und Empfänger/Verarbeitung prüfen.]';
 when 'mediation_evidence' then label:='Vermittlungsnachweis';content:='Vermittelter Fachbetrieb: [bestätigen]'||chr(10)||'Tatsächlicher Vermittlungserfolg, Datum, Nachweis und Bezug zur Vergütungsvereinbarung: [ergänzen]'||chr(10)||payment;
 when 'order_sheet' then label:='Auftragsdatenblatt';content:='Gewerk: '||j.sector||chr(10)||'Projekt: '||j.public_description||chr(10)||'Budget: '||coalesce(to_char(j.budget_cents/100.0,'FM9999999990.00')||' EUR','offen')||chr(10)||payment;
 when 'completion_report' then label:='Auftragsabschlussbericht';content:='Ergebnis, Datum, offene Aufgaben, Unterlagen, Forderungen, Rückmeldung und Archivierungsentscheidung: [prüfen und ergänzen]';
 when 'offer' then label:='Angebot – Vermittlungsleistung';content:='Angebotsumfang, Empfänger, Gültigkeit, Steuerbehandlung und Annahmebedingungen: [prüfen]'||chr(10)||payment;
 when 'terms' then label:='AGB – Arbeitsentwurf';content:='[Rechtlich freigegebene AGB-Fassung einsetzen, Geltungsbereich und Einbeziehung prüfen.]';
 when 'commission_agreement' then label:='Provisionsvereinbarung';content:=payment||chr(10)||'Vertragspartner, Preisbasis, Steuer und tatsächliche Zustimmung: [ergänzen]';
 when 'service_evidence' then label:='Leistungsnachweis';content:='Tatsächlich erbrachte Vermittlungstätigkeiten, Zeitraum, Nachweise und Bestätigung: [ergänzen]';
 when 'early_start' then label:='Erklärung zum vorzeitigen Leistungsbeginn – Arbeitsentwurf';content:='[Verbrauchervertrag und Voraussetzungen für ausdrückliches Verlangen, Zustimmung und Kenntnis möglicher Rechtsfolgen prüfen. Keine vorangekreuzte oder automatisch erteilte Erklärung.]';
 when 'payment_reminder' then label:='Zahlungserinnerung – Entwurf';content:='Aktiven, fälligen Beleg, Schuldner, tatsächlichen offenen Betrag und Zahlungsziel prüfen. [Rechnungsnummer / Betrag / Datum ergänzen]';
 when 'dunning' then label:='Mahnung – Entwurf';content:='Verzug, Fälligkeit, Schuldner, tatsächlichen offenen Betrag und rechtliche Voraussetzungen prüfen. [Beleg / Betrag / Frist ergänzen]';
 when 'payment_confirmation' then label:='Zahlungsbestätigung – Entwurf';content:='Tatsächlichen Zahlungseingang, Betrag, Datum und Belegzuordnung prüfen. [ergänzen]';
 when 'company_comparison' then label:='Fachbetriebsvergleich';content:='Ausgewählte Fachbetriebe, Angebote, Leistungsumfang, Preis, Verfügbarkeit und Bewertung: [ergänzen]';
 else raise exception 'Unknown document type';
 end case;
 return jsonb_build_object('title',label,'body',prefix||content);
end $gw$;
revoke all on function gewerkora_erp.order_doc_template(uuid,text) from public,anon,authenticated,service_role;
create function gewerkora_erp.order_doc_record(p_job uuid,p_doc uuid,p_expected bigint,p_action text,p_data jsonb,p_actor uuid,p_session uuid) returns jsonb
language plpgsql set search_path=pg_catalog as $gw$
declare old gewerkora_erp.order_doc_versions%rowtype; v jsonb; k text; ident uuid; rev bigint; title_value text; body_value text; state_value text:='draft';
begin
 if p_actor is null or p_session is null or p_doc is null or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>40000 then raise exception 'Invalid document';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found or gewerkora_erp.case_number_info(p_job)->>'order_number' is null then raise exception 'Order required';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-order-doc:'||p_doc,0));
 select * into old from gewerkora_erp.order_doc_versions where document_id=p_doc order by id desc limit 1;
 if old.id is not null and old.job_id<>p_job then raise exception 'Document unavailable';end if;
 if coalesce(old.id,0) is distinct from p_expected then raise exception 'Document changed' using errcode='40001';end if;
 if p_action='generate' then
  if old.id is not null or (select count(distinct document_id) from gewerkora_erp.order_doc_versions where job_id=p_job)>=100 then raise exception 'Document exists or limit';end if;
  k:=p_data->>'kind';v:=gewerkora_erp.order_doc_template(p_job,k);title_value:=v->>'title';body_value:=v->>'body';
 elsif p_action='edit' then
  if old.id is null then raise exception 'Unknown document';end if;
  k:=old.kind;title_value:=btrim(p_data->>'title');body_value:=p_data->>'body';
 elsif p_action='review' then
  if old.id is null or old.state<>'draft' or not exists(select 1 from gewerkora_erp.order_doc_previews where version_id=old.id and actor_id=p_actor and session_id=p_session) then raise exception 'Open current preview first';end if;
  k:=old.kind;title_value:=old.title;body_value:=old.body;state_value:='reviewed';
 else raise exception 'Invalid action';end if;
 insert into gewerkora_erp.order_doc_versions(document_id,job_id,kind,title,body,state,actor_id) values(p_doc,p_job,k,title_value,body_value,state_value,p_actor) returning id into rev;
 return jsonb_build_object('recorded',true,'document_id',p_doc,'revision',rev::text,'state',state_value,'external_action',false);
end $gw$;
revoke all on function gewerkora_erp.order_doc_record(uuid,uuid,bigint,text,jsonb,uuid,uuid) from public,anon,authenticated,service_role;
create function gewerkora_erp.order_doc_read(p_job uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 if gewerkora_erp.case_number_info(p_job)->>'order_number' is null then raise exception 'Order required';end if;
 return jsonb_build_object('draft_only',true,'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select distinct on(document_id) id::text revision, id,document_id,kind,title,state,created_at from gewerkora_erp.order_doc_versions where job_id=p_job order by document_id,id desc)x),'history_count',(select count(*) from gewerkora_erp.order_doc_versions where job_id=p_job));
end $gw$;
create function gewerkora_erp.order_doc_open(p_job uuid,p_doc uuid,p_expected bigint) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); v gewerkora_erp.order_doc_versions%rowtype;
begin
 select * into strict v from gewerkora_erp.order_doc_versions where job_id=p_job and document_id=p_doc order by id desc limit 1;
 if v.id is distinct from p_expected then raise exception 'Document changed' using errcode='40001';end if;
 insert into gewerkora_erp.order_doc_previews(version_id,actor_id,session_id) values(v.id,auth.uid(),sid) on conflict do nothing;
 return jsonb_build_object('draft_only',true,'document_id',v.document_id,'revision',v.id::text,'job_id',v.job_id,'kind',v.kind,'title',v.title,'body',v.body,'state',v.state,'numbers',gewerkora_erp.case_number_info(p_job));
end $gw$;
create function gewerkora_erp.order_doc_write(p_job uuid,p_doc uuid,p_expected bigint,p_action text,p_data jsonb,p_confirm boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 if p_confirm is distinct from true then raise exception 'Confirmation required';end if;
 return gewerkora_erp.order_doc_record(p_job,p_doc,p_expected,p_action,p_data,auth.uid(),sid);
end $gw$;
revoke all on function gewerkora_erp.order_doc_read(uuid),gewerkora_erp.order_doc_open(uuid,uuid,bigint),gewerkora_erp.order_doc_write(uuid,uuid,bigint,text,jsonb,boolean) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.order_doc_read(uuid),gewerkora_erp.order_doc_open(uuid,uuid,bigint),gewerkora_erp.order_doc_write(uuid,uuid,bigint,text,jsonb,boolean) to authenticated;
create function public.gw_erp_order_docs(p_job uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.order_doc_read(p_job) $gw$;
create function public.gw_erp_order_doc_open(p_job uuid,p_doc uuid,p_expected bigint) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.order_doc_open(p_job,p_doc,p_expected) $gw$;
create function public.gw_erp_order_doc_write(p_job uuid,p_doc uuid,p_expected bigint,p_action text,p_data jsonb,p_confirm boolean) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.order_doc_write(p_job,p_doc,p_expected,p_action,p_data,p_confirm) $gw$;
revoke all on function public.gw_erp_order_docs(uuid),public.gw_erp_order_doc_open(uuid,uuid,bigint),public.gw_erp_order_doc_write(uuid,uuid,bigint,text,jsonb,boolean) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_order_docs(uuid),public.gw_erp_order_doc_open(uuid,uuid,bigint),public.gw_erp_order_doc_write(uuid,uuid,bigint,text,jsonb,boolean) to authenticated;
