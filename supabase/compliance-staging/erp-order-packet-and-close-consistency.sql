CREATE OR REPLACE FUNCTION gewerkora_erp.order_doc_template(p_job uuid, p_kind text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
declare j gewerkora_v2.jobs%rowtype; r gewerkora_v2.request_contacts%rowtype; f gewerkora_erp.fee_plans%rowtype; n jsonb; label text; content text; prefix text; payment text; company_name text; company_email text;
begin
 select * into strict j from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct');
 n:=gewerkora_erp.case_number_info(p_job);
 if n->>'order_number' is null then raise exception 'Order required';end if;
 select * into r from gewerkora_v2.request_contacts where job_id=p_job;
 select c.name,k.email into company_name,company_email from gewerkora_v2.companies c left join gewerkora_v2.company_contacts k on k.company_id=c.id where c.id=j.company_id;
 select * into f from gewerkora_erp.fee_plans where job_id=p_job order by id desc limit 1;
 prefix:='Gewerkora – ENTWURF / keine Freigabe' ||chr(10)||'Anfrage: '||coalesce(n->>'inquiry_number','–')||chr(10)||'Auftrag: '||(n->>'order_number')||chr(10)||'Projekt: '||j.title||chr(10)||'Region: '||j.region||chr(10)||'Auftraggeber: '||coalesce(r.contact_name,company_name,'[ergänzen]')||chr(10)||'Anschrift: [prüfen und ergänzen]'||chr(10)||'Kontakt: '||coalesce(r.contact_email,company_email,'[ergänzen]')||chr(10)||chr(10);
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
end $function$;
CREATE OR REPLACE FUNCTION gewerkora_erp.order_close_ready(p_snapshot jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'pg_catalog'
AS $function$
select coalesce(p_snapshot->>'order_number' is not null and p_snapshot->>'stage'='done' and (p_snapshot->>'open_tasks')::bigint=0 and (p_snapshot->>'drafts')::bigint=0 and (p_snapshot->>'documents')::bigint>0 and p_snapshot->>'status' not in ('rejected','expired','disputed') and ((p_snapshot->'invoice'='null'::jsonb and p_snapshot->>'fee_revision'='0') or ((p_snapshot->'invoice'->>'cancelled')::boolean=false and (p_snapshot->'invoice'->>'gross_cents')::bigint=(p_snapshot->'invoice'->>'paid')::bigint)),false)
$function$;
create function gewerkora_erp.order_doc_packet(p_job uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); n jsonb;
begin
 n:=gewerkora_erp.case_number_info(p_job);
 if n->>'order_number' is null then raise exception 'Order required';end if;
 return jsonb_build_object('draft_only',true,'rows',(select coalesce(jsonb_agg(to_jsonb(x)||jsonb_build_object('numbers',n) order by x.id),'[]'::jsonb) from (select distinct on(document_id) id,id::text revision,document_id,job_id,kind,title,body,state from gewerkora_erp.order_doc_versions where job_id=p_job order by document_id,id desc)x));
end $gw$;
revoke all on function gewerkora_erp.order_doc_packet(uuid) from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.order_doc_packet(uuid) to authenticated;
create function public.gw_erp_order_doc_packet(p_job uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.order_doc_packet(p_job) $gw$;
revoke all on function public.gw_erp_order_doc_packet(uuid) from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_order_doc_packet(uuid) to authenticated;