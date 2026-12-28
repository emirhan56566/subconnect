-- R393–396. The Akte keeps field values and version references, never the generated file.
-- Existing bodies and original attachments stay untouched. Each template revision is frozen.
alter table gewerkora_erp.order_doc_versions add column source400 jsonb;
create index source400_lv on gewerkora_erp.order_doc_versions ((source400->>'lv')) where source400 is not null;
create function gewerkora_erp.source400(jid uuid,k text) returns jsonb language plpgsql stable set search_path=pg_catalog as $capture$
declare
 m jsonb:=gewerkora_erp.context190(jid); u jsonb:=m->'company'; b jsonb:=m->'buyer';
 n jsonb:=gewerkora_erp.case_number_info(jid); js jsonb; sel jsonb; lv bigint; prv bigint;
 j gewerkora_v2.jobs%rowtype; nm text; em text; c text; e text;
begin
 select * into strict j from gewerkora_v2.jobs where id=jid and kind in ('request','sos','direct');
 js:=jsonb_build_object('v',1,'numbers',jsonb_build_object('inquiry_number',n->>'inquiry_number','order_number',n->>'order_number'),
 'company',jsonb_build_object('issuer',u->>'issuer','address',u->>'address','contact',u->>'contact','registerText',u->>'registerText'));
 if k like 'scope_%' or k in ('order_confirmation','offer','order_sheet','company_comparison','service_evidence','completion_report') then
   js:=js||jsonb_build_object('budget',(select id from gewerkora_erp.customer_budget_versions where job_id=jid order by id desc limit 1));
 end if;
 if k like 'scope_%' then
   select id into strict lv from gewerkora_erp.lv_versions where job_id=jid order by id desc limit 1;
   if k='scope_changes' then select id into strict prv from gewerkora_erp.lv_versions where job_id=jid and id<lv order by id desc limit 1;end if;
   return jsonb_strip_nulls(js||jsonb_build_object('lv',lv,'prev',prv,'approved',gewerkora_erp.process_state(jid)->'lv'->'approved'));
 end if;
 select contact_name,contact_email into nm,em from gewerkora_v2.request_contacts where job_id=jid;
 select a.name,h.email into c,e from gewerkora_v2.companies a left join gewerkora_v2.company_contacts h on h.company_id=a.id where a.id=j.company_id;
 js:=js||jsonb_build_object('title',j.title,'region',j.region,'buyer',jsonb_build_object(
 'name',coalesce(nullif(b->>'name',''),nm,c,'[ergänzen]'),'code',b->>'code','address',b->>'address',
 'email',coalesce(nullif(b->>'email',''),em,e,'[ergänzen]')));
 if k in ('order_confirmation','order_sheet') then js:=js||jsonb_build_object('description',j.public_description);end if;
 if k='order_sheet' then js:=js||jsonb_build_object('sector',j.sector,'cents',j.budget_cents);end if;
 if k in ('order_confirmation','mediation_agreement','mediation_evidence','order_sheet','offer','commission_agreement') then
   js:=js||jsonb_build_object('fee',(select id from gewerkora_erp.fee_plans where job_id=jid order by id desc limit 1));
 end if;
 if k in ('order_confirmation','mediation_agreement','order_sheet','company_comparison','completion_report') then
   sel:=gewerkora_erp.process_state(jid)->'internal_selection';
   if sel->>'name' is not null then js:=js||jsonb_build_object('selection',jsonb_build_object('name',sel->>'name','reference',sel->>'reference'));end if;
 end if;
 return jsonb_strip_nulls(js);
end $capture$;

-- Preserve LV and budget revisions used by generated records, including the preceding LV for comparisons.
create function gewerkora_erp.keep400() returns trigger language plpgsql set search_path=pg_catalog as $keep$
begin
 if exists(select from gewerkora_erp.order_doc_versions v where v.job_id=old.job_id and v.source400 is not null and
 case when tg_table_name='lv_versions' then old.id::text in (v.source400->>'lv',v.source400->>'prev')
 else old.id::text=v.source400->>'budget' end) then raise exception 'R400 source';end if;
 if tg_op='DELETE' then return old;end if;
 return new;
end $keep$;
create trigger keep_lv400 before delete or update on gewerkora_erp.lv_versions for each row execute function gewerkora_erp.keep400();
create trigger keep_budget400 before delete or update on gewerkora_erp.customer_budget_versions for each row execute function gewerkora_erp.keep400();


CREATE OR REPLACE FUNCTION gewerkora_erp.budget400(p_job uuid,s jsonb)
 RETURNS text
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
 SELECT coalesce((SELECT 'Kundenwunsch (Budget/Termin-Version '||id||'): Beginn '||coalesce(nullif(payload->>'start',''),'offen')||'; Fertigstellung '||coalesce(nullif(payload->>'end',''),'offen')||'; Angebotsfrist '||coalesce(nullif(payload->>'offer_due',''),'offen')||'; spätester Beginn '||coalesce(nullif(payload->>'latest_start',''),'offen')||'; Terminverbindlichkeit: '||CASE payload->>'timing' WHEN 'fixed' THEN 'verbindlich gewünscht' WHEN 'flexible' THEN 'flexibel' WHEN 'urgent' THEN 'schnellstmöglich' WHEN 'agreement' THEN 'nach Absprache' ELSE 'offen' END FROM gewerkora_erp.customer_budget_versions WHERE job_id=p_job AND id=(s->>'budget')::bigint),'')
$function$
;

CREATE OR REPLACE FUNCTION gewerkora_erp.lv400(p_job uuid, p_kind text, s jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v gewerkora_erp.lv_versions%rowtype; prev gewerkora_erp.lv_versions%rowtype; n jsonb; p jsonb; title text; body text; lines text; fields text; status text;
BEGIN

 SELECT * INTO STRICT v FROM gewerkora_erp.lv_versions WHERE job_id=p_job and id=(s->>'lv')::bigint;
 SELECT * INTO prev FROM gewerkora_erp.lv_versions WHERE job_id=p_job AND id=(s->>'prev')::bigint AND id<v.id;
 n:=s->'numbers'; p:=v.payload;
 title:=CASE p_kind WHEN 'scope_description' THEN 'Leistungsbeschreibung' WHEN 'scope_schedule' THEN 'Detailliertes Leistungsverzeichnis' WHEN 'scope_request' THEN 'Angebotsanfrage an Fachbetriebe' WHEN 'scope_changes' THEN 'Leistungsänderungsprotokoll' ELSE NULL END;
 IF title IS NULL THEN RAISE EXCEPTION 'Unknown scope document';END IF;
 IF p_kind='scope_changes' AND prev.id IS NULL THEN RAISE EXCEPTION 'Previous scope version required';END IF;
 SELECT coalesce(string_agg(lpad(i::text,3,'0')||' | '||coalesce(nullif(x->>'trade',''),'Gewerk offen')||' | '||(x->>'title')||' | Menge: '||coalesce(nullif(x->>'quantity',''),'offen')||' '||coalesce(x->>'unit','')||CASE WHEN length(x->>'description')>0 THEN chr(10)||'    '||(x->>'description') ELSE '' END,chr(10) ORDER BY i),'Noch keine Einzelpositionen erfasst.') INTO lines FROM jsonb_array_elements(p->'positions') WITH ORDINALITY t(x,i);
 fields:='Ausführungsort: '||coalesce(nullif(p->>'location',''),'offen')||chr(10)||'Beginn: '||coalesce(nullif(p->>'start',''),'offen')||chr(10)||'Fertigstellung: '||coalesce(nullif(p->>'end',''),'offen')||chr(10)||'Material / Qualität: '||coalesce(nullif(p->>'materials',''),'offen')||chr(10)||'Ausführungsbedingungen: '||coalesce(nullif(p->>'conditions',''),'offen')||chr(10)||'Zuständigkeiten: '||coalesce(nullif(p->>'responsibilities',''),'offen')||chr(10)||'Optionale Leistungen: '||coalesce(nullif(p->>'options',''),'nicht erfasst')||chr(10)||'Ausschlüsse: '||coalesce(nullif(p->>'exclusions',''),'nicht erfasst')||chr(10)||'Offene Fragen: '||coalesce(nullif(p->>'questions',''),'nicht erfasst');
 status:=CASE WHEN (s->>'approved')::boolean THEN 'LV intern freigegeben; Dokument gesondert prüfen.' ELSE 'LV noch nicht intern freigegeben.' END;
 body:='Gewerkora – ARBEITSENTWURF / keine externe Freigabe'||chr(10)||title||chr(10)||'Anfrage: '||coalesce(n->>'inquiry_number','–')||chr(10)||'Auftrag: '||coalesce(n->>'order_number','noch nicht vergeben')||chr(10)||'LV-Version: '||v.id||chr(10)||status||chr(10)||chr(10);
 IF p_kind='scope_request' THEN body:=body||'Guten Tag, bitte erstellen Sie ein nachvollziehbares Angebot zu den folgenden Kundenanforderungen. Bitte kennzeichnen Sie Abweichungen, nicht enthaltene Leistungen, Einzelpreise, Steuern, Gültigkeit und mögliche Ausführungszeiten. Offene Angaben bitte vor Kalkulation klären.'||chr(10)||chr(10);END IF;
 body:=body||'1. Projekt und gewünschtes Ergebnis'||chr(10)||(p->>'description')||chr(10)||chr(10)||'2. Leistungspositionen'||chr(10)||lines||chr(10)||chr(10)||'3. Rahmenbedingungen'||chr(10)||fields;
 IF p_kind='scope_changes' THEN
  body:=body||chr(10)||chr(10)||'4. Änderungen gegenüber LV-Version '||prev.id||chr(10)||'Vorherige Beschreibung: '||coalesce(prev.payload->>'description','')||chr(10)||'Geänderte Bereiche: '||(SELECT coalesce(string_agg(k,', ' ORDER BY k),'keine externen Felder') FROM jsonb_object_keys(p) k WHERE k<>'internal_notes' AND p->k IS DISTINCT FROM prev.payload->k)||chr(10)||'Vorherige Positionen:'||chr(10)||(SELECT coalesce(string_agg(lpad(i::text,3,'0')||' | '||(x->>'title')||' | '||coalesce(nullif(x->>'quantity',''),'offen')||' '||(x->>'unit'),chr(10) ORDER BY i),'keine') FROM jsonb_array_elements(prev.payload->'positions') WITH ORDINALITY t(x,i));
 END IF;
 IF gewerkora_erp.budget400(p_job,s)<>'' THEN body:=body||chr(10)||chr(10)||gewerkora_erp.budget400(p_job,s);END IF;
 IF length(body)>16000 THEN RAISE EXCEPTION 'Scope document too long; shorten specification';END IF;
 RETURN jsonb_build_object('title',title||' · LV '||v.id,'body',body);
END $function$
;

CREATE OR REPLACE FUNCTION gewerkora_erp.render400(p_job uuid, p_kind text, s jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare m190 jsonb:=s; u190 jsonb:=m190->'company'; b190 jsonb:=m190->'buyer';
 head190 text:=concat_ws(chr(10),nullif(u190->>'issuer',''),nullif(u190->>'address',''),nullif(u190->>'contact',''),nullif(u190->>'registerText',''));
 j gewerkora_v2.jobs%rowtype; f gewerkora_erp.fee_plans%rowtype; n jsonb; label text; content text; prefix text; payment text; selection jsonb;
begin
 if p_kind in ('scope_description','scope_schedule','scope_request','scope_changes') then selection:=gewerkora_erp.lv400(p_job,p_kind,s);
 return selection||jsonb_build_object('body',concat_ws(chr(10),nullif(head190,''),selection->>'body'));end if;
 n:=s->'numbers';
 j.title:=s->>'title'; j.region:=s->>'region';j.public_description:=s->>'description';j.sector:=s->>'sector';j.budget_cents:=(s->>'cents')::bigint;
 select * into f from gewerkora_erp.fee_plans where job_id=p_job and id=(s->>'fee')::bigint;
 prefix:=coalesce(nullif(head190,''),'Gewerkora')||' – ENTWURF / keine Freigabe' ||chr(10)||'Anfrage: '||coalesce(n->>'inquiry_number','–')||chr(10)||'Auftrag: '||(n->>'order_number')||chr(10)||'Projekt: '||j.title||chr(10)||'Region: '||j.region||chr(10)||'Auftraggeber: '||coalesce(nullif(b190->>'name',''),'[ergänzen]')||coalesce(' · '||(b190->>'code'),'')||chr(10)||'Anschrift: '||coalesce(nullif(b190->>'address',''),'[prüfen und ergänzen]')||chr(10)||'Kontakt: '||coalesce(nullif(b190->>'email',''),'[ergänzen]')||chr(10)||chr(10);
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
 if p_kind in ('order_confirmation','order_sheet','offer','company_comparison','service_evidence','completion_report') and gewerkora_erp.budget400(p_job,s)<>'' then content:=content||chr(10)||chr(10)||gewerkora_erp.budget400(p_job,s);end if;
 if p_kind in ('order_confirmation','mediation_agreement','order_sheet','company_comparison','completion_report') then
 selection:=s->'selection';
 if selection->>'name' is not null then content:=content||chr(10)||chr(10)||'Intern dokumentierte Kundenentscheidung (keine Beauftragung): '||(selection->>'name')||'; Angebotsreferenz: '||coalesce(selection->>'reference','im Vorgang hinterlegt');end if;
 end if;
 return jsonb_build_object('title',label,'body',prefix||content);
end $function$
;

-- A manual revision keeps only changed lines. Unchanged lines refer to the first template (or legacy source).
create function gewerkora_erp.patch400(original text, revised text) returns jsonb language plpgsql immutable set search_path=pg_catalog as $diff$
declare a text[]:=string_to_array(original,chr(10)); b text[]:=string_to_array(revised,chr(10)); result jsonb;
begin
 if original=revised then return null;end if;
 select jsonb_agg(case when a[i]=line then to_jsonb(i) when seen.idx is not null then to_jsonb(seen.idx) else to_jsonb(line) end order by i)
 into result from unnest(b) with ordinality as x(line,i)
 left join (select val,min(ord) idx from unnest(a) with ordinality as t(val,ord) group by val) seen on seen.val=line;
 return result;
end $diff$;

create function gewerkora_erp.restore400(src text, patch jsonb) returns text language sql immutable set search_path=pg_catalog as $restore$
 select case when patch is null then src else
 (select string_agg(case when jsonb_typeof(part)='number' then (string_to_array(src,chr(10)))[part::int] else part#>>'{}' end,chr(10) order by n)
 from jsonb_array_elements(patch) with ordinality as x(part,n)) end
$restore$;

create function gewerkora_erp.body400(v gewerkora_erp.order_doc_versions) returns text language plpgsql stable set search_path=pg_catalog as $body$
declare src jsonb:=v.source400; base gewerkora_erp.order_doc_versions%rowtype; result text;
begin
 if src is null then return v.body;end if;
 if src ? 'base' then
  select * into strict base from gewerkora_erp.order_doc_versions
    where job_id=v.job_id and document_id=v.document_id and kind=v.kind and id=(src->>'base')::bigint and id<v.id;
  if base.source400 ? 'base' then raise exception 'R400 source';end if;
  result:=gewerkora_erp.restore400(gewerkora_erp.body400(base),src->'patch');
 elsif src->>'v'='1' then result:=gewerkora_erp.render400(v.job_id,v.kind,src)->>'body';
 end if;
 if result is null or encode(sha256(convert_to(result,'UTF8')),'hex') is distinct from src->>'check' then raise exception 'R400 source';end if;
 return result;
end $body$;

create view gewerkora_erp.read400 with (security_invoker=true) as
 select id,document_id,job_id,kind,title,gewerkora_erp.body400(v) body,state,actor_id,created_at from gewerkora_erp.order_doc_versions v;
revoke all on gewerkora_erp.read400 from public,anon,authenticated,service_role;
revoke all on function gewerkora_erp.source400(uuid,text),gewerkora_erp.keep400(),gewerkora_erp.budget400(uuid,jsonb),
 gewerkora_erp.lv400(uuid,text,jsonb),gewerkora_erp.render400(uuid,text,jsonb),gewerkora_erp.patch400(text,text),
 gewerkora_erp.restore400(text,jsonb),gewerkora_erp.body400(gewerkora_erp.order_doc_versions) from public,anon,authenticated,service_role;

CREATE OR REPLACE FUNCTION gewerkora_erp.order_doc_record(p_job uuid, p_doc uuid, p_expected bigint, p_action text, p_data jsonb, p_actor uuid, p_session uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare base gewerkora_erp.order_doc_versions%rowtype; src jsonb; match400 gewerkora_erp.order_doc_versions%rowtype;
 old gewerkora_erp.order_doc_versions%rowtype; v jsonb; k text; ident uuid; rev bigint; title_value text; body_value text; state_value text:='draft';
begin
 if p_actor is null or p_session is null or p_doc is null or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>40000 then raise exception 'Invalid document';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found then raise exception 'Case required';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-order-doc:'||p_doc,0));
 select * into old from gewerkora_erp.order_doc_versions where document_id=p_doc order by id desc limit 1;
 if old.id is not null and old.job_id<>p_job then raise exception 'Document unavailable';end if;
 if gewerkora_erp.case_number_info(p_job)->>'order_number' is null AND (case when p_action='generate' then p_data->>'kind' else old.kind end IS NULL OR case when p_action='generate' then p_data->>'kind' else old.kind end NOT IN ('scope_description','scope_schedule','scope_request','scope_changes')) then raise exception 'Order required';end if;
 if coalesce(old.id,0) is distinct from p_expected then raise exception 'Document changed' using errcode='40001';end if;
 if old.state='deleted' then raise exception 'Document removed';end if;
 if p_action='generate' then
  if old.id is not null then raise exception 'Document exists or limit';end if;
  k:=p_data->>'kind';src:=gewerkora_erp.source400(p_job,k);
  v:=gewerkora_erp.render400(p_job,k,src);title_value:=v->>'title';body_value:=v->>'body';
  if v is distinct from gewerkora_erp.order_doc_template(p_job,k) then raise exception 'R400 source';end if;
  select * into match400 from (select distinct on(document_id) * from gewerkora_erp.order_doc_versions
      where job_id=p_job and kind=k order by document_id,id desc) z
      where z.state<>'deleted' and z.title=title_value and gewerkora_erp.body400(z)=body_value order by id desc limit 1;
  if found then return jsonb_build_object('recorded',true,'reused',true,'document_id',match400.document_id,
       'revision',match400.id::text,'state',match400.state,'external_action',false);end if;
  if (select count(*) from (select distinct on(document_id) state from gewerkora_erp.order_doc_versions where job_id=p_job order by document_id,id desc) latest where state<>'deleted')>=100 then raise exception 'Document exists or limit';end if;
 elsif p_action='delete' then
  if old.id is null then raise exception 'Unknown document';end if;
  k:=old.kind;title_value:='Entfernt';body_value:='Interner Löschvermerk';state_value:='deleted';
 elsif p_action='edit' then
  if old.id is null then raise exception 'Unknown document';end if;
  k:=old.kind;title_value:=btrim(p_data->>'title');body_value:=p_data->>'body';
 elsif p_action='review' then
  if old.id is null or old.state<>'draft' or not exists(select 1 from gewerkora_erp.order_doc_previews where version_id=old.id and actor_id=p_actor and session_id=p_session) then raise exception 'Open current preview first';end if;
  k:=old.kind;title_value:=old.title;body_value:=gewerkora_erp.body400(old);state_value:='reviewed';
 else raise exception 'Invalid action';end if;
 if body_value is null or length(btrim(body_value)) not between 1 and 16000 or length(body_value)>16000 then raise exception 'Invalid document';end if;
 if p_action in ('edit','review') then
  select * into strict base from gewerkora_erp.order_doc_versions where id=coalesce((old.source400->>'base')::bigint,old.id)
    and document_id=p_doc and job_id=p_job;
  src:=jsonb_strip_nulls(jsonb_build_object('base',base.id,'patch',gewerkora_erp.patch400(gewerkora_erp.body400(base),body_value),
      'numbers',coalesce(base.source400->'numbers',gewerkora_erp.case_number_info(p_job))));
 end if;
 if src is not null then
   src:=src||jsonb_build_object('check',encode(sha256(convert_to(body_value,'UTF8')),'hex'));
 end if;
 insert into gewerkora_erp.order_doc_versions(document_id,job_id,kind,title,body,state,actor_id,source400)
 values(p_doc,p_job,k,title_value,case when src is null then body_value else '@R400' end,state_value,p_actor,src) returning id into rev;
 return jsonb_build_object('recorded',true,'document_id',p_doc,'revision',rev::text,'state',state_value,'external_action',false);
end $function$
;

CREATE OR REPLACE FUNCTION gewerkora_erp.order_doc_open(p_job uuid, p_doc uuid, p_expected bigint)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); v gewerkora_erp.order_doc_versions%rowtype;
begin
 select * into strict v from gewerkora_erp.order_doc_versions where job_id=p_job and document_id=p_doc order by id desc limit 1;
 if v.state='deleted' then raise exception 'Document removed';end if;
 if v.id is distinct from p_expected then raise exception 'Document changed' using errcode='40001';end if;
 insert into gewerkora_erp.order_doc_previews(version_id,actor_id,session_id) values(v.id,auth.uid(),sid) on conflict do nothing;
 return jsonb_build_object('draft_only',true,'document_id',v.document_id,'revision',v.id::text,'job_id',v.job_id,'kind',v.kind,'title',v.title,'body',gewerkora_erp.body400(v),'state',v.state,'numbers',coalesce(v.source400->'numbers',gewerkora_erp.case_number_info(p_job)));
end $function$
;

CREATE OR REPLACE FUNCTION gewerkora_erp.order_doc_packet(p_job uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); n jsonb;
begin
 n:=gewerkora_erp.case_number_info(p_job);
 if not exists(select 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct')) then raise exception 'Case required';end if;
 return jsonb_build_object('draft_only',true,'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id),'[]'::jsonb) from (select distinct on(document_id) id,id::text revision,document_id,job_id,kind,title,gewerkora_erp.body400(v) body,state,coalesce(v.source400->'numbers',n) as numbers from gewerkora_erp.order_doc_versions v where job_id=p_job order by document_id,id desc)x where x.state<>'deleted'));
end $function$
;

-- Redirect existing reads without copying the access policies or changing procedure grants.
do $views$
declare f regprocedure; def text; nextdef text;
begin
 foreach f in array array['gewerkora_erp.run26(uuid,text,jsonb)'::regprocedure,'public.gw_insights(text,jsonb)'::regprocedure,
  'gewerkora_erp.files390()'::regprocedure,'gewerkora_erp.portal_docs_customer_record(uuid,uuid)'::regprocedure] loop
  def:=pg_get_functiondef(f);
  nextdef:=replace(replace(def,'from order_doc_versions','from gewerkora_erp.read400'),'gewerkora_erp.order_doc_versions','gewerkora_erp.read400');
  if nextdef=def or def ilike '%insert into order_doc_versions%' then raise exception 'Unexpected document reader %',f;end if;
  execute nextdef;
 end loop;
end $views$;

-- No entry, preview log, PDF or attachment is created via this route.
create function public.gw_output400(p_job uuid,p_kinds text[],p_doc uuid default null,p_revision bigint default null)
 returns jsonb language plpgsql security definer set search_path=pg_catalog as $out$
declare k text; v gewerkora_erp.order_doc_versions%rowtype; rows400 jsonb:='[]'; t jsonb; n jsonb;
begin
 if auth.uid() is null or gewerkora_erp.owner350() is distinct from auth.uid() then raise exception 'R400 session' using errcode='42501';end if;
 perform gewerkora_admin_security.require_lease();
 if not exists(select from gewerkora_v2.jobs where id=p_job and kind in ('request','direct','sos'))
 or gewerkora_erp.is_pilot_case(p_job) or exists(select from gewerkora_erp.case_list_disposition where job_id=p_job and state<>'active')
 then raise exception 'R390 job';end if;
 n:=gewerkora_erp.case_number_info(p_job);
 if p_doc is not null then
  select * into strict v from gewerkora_erp.order_doc_versions where document_id=p_doc and job_id=p_job order by id desc limit 1;
  if v.id is distinct from p_revision or v.state='deleted' then raise exception 'R390 changed';end if;
  rows400:=jsonb_build_array(jsonb_build_object('job_id',p_job,'title',v.title,'body',gewerkora_erp.body400(v),
    'revision',v.id::text,'state',v.state,'numbers',coalesce(v.source400->'numbers',n)));
 else
  if p_kinds is null or cardinality(p_kinds) not between 1 and 21 or cardinality(p_kinds)<>(select count(distinct x) from unnest(p_kinds) x) then raise exception 'R400 choice';end if;
  foreach k in array p_kinds loop
   t:=gewerkora_erp.order_doc_template(p_job,k);
   rows400:=rows400||jsonb_build_array(t||jsonb_build_object('job_id',p_job,'numbers',n,'revision','Direktausgabe','state','draft'));
  end loop;
 end if;
 return jsonb_build_object('rows',rows400,'test_only',true);
end $out$;
revoke all on function public.gw_output400(uuid,text[],uuid,bigint) from public,anon,authenticated,service_role;
grant execute on function public.gw_output400(uuid,text[],uuid,bigint) to authenticated;
notify pgrst,'reload schema';
