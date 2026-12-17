-- Follow-up to R23: supported pgsql-http timeout and bounded HTML text extraction.
-- Apply after marketplace-v3-13-source-center.sql.
CREATE OR REPLACE FUNCTION gewerkora_v2.watch_source_terms(p_name text)
 RETURNS text
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog', 'gewerkora_v2'
AS $function$
declare u text; sid uuid; pol source_policies%rowtype; r extensions.http_response; body text; fingerprint text; outcome text;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) then return 'staging_disabled';end if;
 -- Never fetch a URL supplied by an ERP user or the content of a partner's payload.
 u:=case p_name when 'TED' then 'https://ted.europa.eu/de/legal-notice'
 when 'TenderNed' then 'https://data.overheid.nl/dataset/aankondigingen-van-overheidsopdrachten---tenderned'
 when 'UK FTS' then 'https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/'
 when 'BOAMP' then 'https://www.boamp.fr/pages/donnees-ouvertes-et-api/'
 when 'BKMS' then 'https://oeffentlichevergabe.de/ui/de/publicationPolicy'
 else null end;
 if u is null then raise exception 'Unsupported watch';end if;
 select p.* into pol from source_policies p join sources s on s.id=p.source_id where s.name=p_name for update of p;
 if not found or pol.terms_url<>u then return 'no_policy';end if;
 begin
  perform extensions.http_set_curlopt('CURLOPT_TIMEOUT_MS','12000');
  select * into r from extensions.http_get(u);
  if r.status<>200 or octet_length(r.content)>2000000 then raise exception 'HTTP/content error';end if;
  body:=regexp_replace(regexp_replace(regexp_replace(r.content,'<script[^>]*>[^<]*(?:<(?!/script[[:space:]]*>)[^<]*)*</script[[:space:]]*>',' ','gi'),'<style[^>]*>[^<]*(?:<(?!/style[[:space:]]*>)[^<]*)*</style[[:space:]]*>',' ','gi'),'<noscript[^>]*>[^<]*(?:<(?!/noscript[[:space:]]*>)[^<]*)*</noscript[[:space:]]*>',' ','gi');
  body:=btrim(regexp_replace(regexp_replace(body,'<[^>]*>',' ','g'),'[[:space:]]+',' ','g'));
  -- A client-rendered shell (such as BKMS) is not evidence of unchanged terms.
  if length(body)<500 or body ilike '%doesn''t work properly without JavaScript%' then raise exception 'Unreadable policy';end if;
  fingerprint:=encode(sha256(convert_to(body,'UTF8')),'hex');
  outcome:=case when pol.watch_digest is null then 'baseline' when pol.watch_digest=fingerprint then 'unchanged' else 'changed' end;
  update source_policies set watch_digest=fingerprint,watch_checked_at=now(),
    watch_state=case when watch_state='changed' or outcome='changed' then 'changed' else outcome end,
    state=case when outcome='changed' and state='active' then 'paused' else state end,
    policy_version=policy_version+case when outcome='changed' then 1 else 0 end
    where source_id=pol.source_id;
  if outcome='changed' then insert into source_policy_events(source_id,operation,actor,note,policy_version)
    values(pol.source_id,'watch_changed',null,'Potenzielle Änderung der Webseite; manuelle Lizenzprüfung erforderlich.',pol.policy_version+1);end if;
  return outcome;
 exception when others then
  update source_policies set watch_checked_at=now(),watch_state=case when watch_state='changed' then 'changed' else 'needs_manual_check' end where source_id=pol.source_id;
  return 'needs_manual_check';
 end;
end $function$
;
