-- Isolated manual simulator-only invoice delivery. Never uses the automatic outbox.
create table gewerkora_admin_security.invoice_mail_previews(
 id uuid primary key default gen_random_uuid(), actor_id uuid not null references auth.users(id), session_id uuid not null,
 document_id uuid not null references gewerkora_billing.test_documents(id), payload jsonb not null,
 payload_hash text not null check(payload_hash ~ '^[0-9a-f]{64}$'), created_at timestamptz not null default now(), expires_at timestamptz not null default now()+interval '5 minutes'
);
create table gewerkora_admin_security.invoice_mail_attempts(
 id uuid primary key default gen_random_uuid(), preview_id uuid not null unique references gewerkora_admin_security.invoice_mail_previews(id),
 document_id uuid not null unique references gewerkora_billing.test_documents(id), actor_id uuid not null references auth.users(id),
 created_at timestamptz not null default now()
);
create table gewerkora_admin_security.invoice_mail_events(
 id bigint generated always as identity primary key, attempt_id uuid not null references gewerkora_admin_security.invoice_mail_attempts(id),
 event text not null check(event in ('accepted','rejected','uncertain','status_checked','status_unavailable')),
 provider_id uuid, http_status int check(http_status between 100 and 599), delivery_status text,
 recorded_at timestamptz not null default now(),
 check((event='accepted' and provider_id is not null) or (event<>'accepted' and provider_id is null)),
 check((event='status_checked' and delivery_status in ('sent','delivered','delivery_delayed','bounced','complained','failed','opened','clicked','scheduled','queued','canceled','suppressed')) or (event<>'status_checked' and delivery_status is null))
);
create unique index invoice_mail_one_result on gewerkora_admin_security.invoice_mail_events(attempt_id) where event in ('accepted','rejected','uncertain');
alter table gewerkora_admin_security.invoice_mail_previews enable row level security;
alter table gewerkora_admin_security.invoice_mail_attempts enable row level security;
alter table gewerkora_admin_security.invoice_mail_events enable row level security;
revoke all on gewerkora_admin_security.invoice_mail_previews,gewerkora_admin_security.invoice_mail_attempts,gewerkora_admin_security.invoice_mail_events from public,anon,authenticated,service_role;
revoke all on sequence gewerkora_admin_security.invoice_mail_events_id_seq from public,anon,authenticated,service_role;
create trigger immutable_mail_preview before update or delete on gewerkora_admin_security.invoice_mail_previews for each row execute function gewerkora_admin_security.reject_mutation();
create trigger immutable_mail_attempt before update or delete on gewerkora_admin_security.invoice_mail_attempts for each row execute function gewerkora_admin_security.reject_mutation();
create trigger immutable_mail_event before update or delete on gewerkora_admin_security.invoice_mail_events for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_admin_security.invoice_mail_payload(p_doc uuid) returns jsonb language plpgsql security invoker set search_path=pg_catalog as $gw$
declare d record;
begin
 if not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only gate closed' using errcode='42501';end if;
 select t.document_number,t.gross_cents,a.sha256_hex,a.content into strict d from gewerkora_billing.test_documents t join gewerkora_billing.test_artifacts a on a.document_id=t.id and a.format='pdf_preview' where t.id=p_doc;
 if d.document_number !~ '^GW-TEST-[0-9]{4}-[0-9]{6}$' or d.sha256_hex<>encode(sha256(d.content),'hex') or octet_length(d.content) not between 5 and 2000000 or substring(d.content from 1 for 5)<>decode('255044462d','hex') then raise exception 'Invalid test archive';end if;
 return jsonb_build_object('test_only',true,'document_number',d.document_number,'gross_cents',d.gross_cents::text,'from','Gewerkora | Rechnungswesen <noreply@mail.gewerkora.com>','reply_to','rechnung@gewerkora.com','to','delivered@resend.dev','subject','[TEST] Gewerkora – '+d.document_number,'text','Guten Tag,'||chr(10)||chr(10)||'anbei erhalten Sie einen fiktiven Testbeleg zur technischen Prüfung des Gewerkora-Rechnungsversands. Kein Zahlungsanspruch. Keine echte Kundenrechnung.'||chr(10)||chr(10)||'Mit freundlichen Grüßen'||chr(10)||'Ihr Gewerkora-Team'||chr(10)||chr(10)||'GEWERKORA'||chr(10)||'Persönliche Fachbetriebsvermittlung'||chr(10)||'Bau · Handwerk · Gewerbe'||chr(10)||'rechnung@gewerkora.com · https://gewerkora.com','filename',d.document_number||'.pdf','pdf_sha256',d.sha256_hex);
end $gw$;
create function gewerkora_admin_security.invoice_mail_prepare(p_document uuid) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); v jsonb; p gewerkora_admin_security.invoice_mail_previews%rowtype;
begin
 if exists(select 1 from gewerkora_admin_security.invoice_mail_attempts where document_id=p_document) then raise exception 'Test document already attempted' using errcode='23505';end if;
 v:=gewerkora_admin_security.invoice_mail_payload(p_document);
 insert into gewerkora_admin_security.invoice_mail_previews(actor_id,session_id,document_id,payload,payload_hash) values(auth.uid(),sid,p_document,v,encode(sha256(convert_to(v::text,'UTF8')),'hex')) returning * into p;
 return jsonb_build_object('id',p.id,'hash',p.payload_hash,'payload',p.payload,'expires_at',p.expires_at);
end $gw$;
-- Consume the owner approval atomically, before any provider request. No retry.
create function gewerkora_admin_security.invoice_mail_consume(p_preview uuid,p_hash text) returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_fresh(); p gewerkora_admin_security.invoice_mail_previews%rowtype; a uuid; last_totp numeric; bytes bytea;
begin
 perform gewerkora_admin_security.require_lease();
 select * into strict p from gewerkora_admin_security.invoice_mail_previews where id=p_preview for update;
 if p.actor_id is distinct from auth.uid() or p.session_id is distinct from sid or p.expires_at<=now() or p.payload_hash is distinct from p_hash then raise exception 'Invalid mail preview' using errcode='42501';end if;
 select max(case when jsonb_typeof(x->'timestamp')='number' and (x->>'timestamp') ~ '^[0-9]{1,12}$' then (x->>'timestamp')::numeric end) into last_totp from jsonb_array_elements(auth.jwt()->'amr') x where x->>'method'='totp';
 if last_totp is null or last_totp<=floor(extract(epoch from p.created_at)) then raise exception 'Verify TOTP after preview' using errcode='42501';end if;
 if gewerkora_admin_security.invoice_mail_payload(p.document_id) is distinct from p.payload then raise exception 'Mail preview changed' using errcode='42501';end if;
 select content into strict bytes from gewerkora_billing.test_artifacts where document_id=p.document_id and format='pdf_preview';
 if encode(sha256(bytes),'hex') is distinct from p.payload->>'pdf_sha256' then raise exception 'Attachment changed' using errcode='42501';end if;
 insert into gewerkora_admin_security.invoice_mail_attempts(preview_id,document_id,actor_id) values(p.id,p.document_id,auth.uid()) returning id into a;
 return jsonb_build_object('attempt_id',a,'payload',p.payload,'pdf_base64',replace(encode(bytes,'base64'),chr(10),''));
end $gw$;
create function gewerkora_admin_security.invoice_mail_status() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 return coalesce((select jsonb_agg(to_jsonb(x) order by x.created_at desc) from (select a.id,a.document_id,d.document_number,a.created_at,coalesce(r.event,'uncertain') as send_status,r.provider_id is not null as provider_accepted,r.http_status,s.delivery_status,s.recorded_at as status_checked_at from gewerkora_admin_security.invoice_mail_attempts a join gewerkora_billing.test_documents d on d.id=a.document_id left join gewerkora_admin_security.invoice_mail_events r on r.attempt_id=a.id and r.event in ('accepted','rejected','uncertain') left join lateral(select e.delivery_status,e.recorded_at from gewerkora_admin_security.invoice_mail_events e where e.attempt_id=a.id and e.event in ('status_checked','status_unavailable') order by e.id desc limit 1)s on true where a.actor_id=auth.uid() order by a.created_at desc limit 20)x),'[]'::jsonb);
end $gw$;
create function gewerkora_admin_security.invoice_mail_provider_ref(p_attempt uuid) returns uuid language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); v uuid;
begin
 select e.provider_id into v from gewerkora_admin_security.invoice_mail_attempts a join gewerkora_admin_security.invoice_mail_events e on e.attempt_id=a.id and e.event='accepted' where a.id=p_attempt and a.actor_id=auth.uid();
 if v is null then raise exception 'No accepted provider reference' using errcode='42501';end if;return v;
end $gw$;
-- Service-only outcome append. Cannot authorize or initiate a send.
create function gewerkora_admin_security.invoice_mail_record(p_attempt uuid,p_event text,p_provider uuid,p_http int,p_delivery text) returns boolean language plpgsql security definer set search_path=pg_catalog as $gw$
begin
 if auth.jwt()->>'role' is distinct from 'service_role' and current_setting('request.jwt.claim.role',true) is distinct from 'service_role' then raise exception 'Service required' using errcode='42501';end if;
 if p_event in ('status_checked','status_unavailable') and not exists(select 1 from gewerkora_admin_security.invoice_mail_events where attempt_id=p_attempt and event='accepted') then raise exception 'No accepted send';end if;
 insert into gewerkora_admin_security.invoice_mail_events(attempt_id,event,provider_id,http_status,delivery_status) values(p_attempt,p_event,p_provider,p_http,p_delivery);return true;
end $gw$;
revoke all on function gewerkora_admin_security.invoice_mail_payload(uuid),gewerkora_admin_security.invoice_mail_prepare(uuid),gewerkora_admin_security.invoice_mail_consume(uuid,text),gewerkora_admin_security.invoice_mail_status(),gewerkora_admin_security.invoice_mail_provider_ref(uuid),gewerkora_admin_security.invoice_mail_record(uuid,text,uuid,int,text) from public,anon,authenticated,service_role;
grant execute on function gewerkora_admin_security.invoice_mail_prepare(uuid),gewerkora_admin_security.invoice_mail_consume(uuid,text),gewerkora_admin_security.invoice_mail_status(),gewerkora_admin_security.invoice_mail_provider_ref(uuid) to authenticated;
grant usage on schema gewerkora_admin_security to service_role;
grant execute on function gewerkora_admin_security.invoice_mail_record(uuid,text,uuid,int,text) to service_role;
create function public.gw_invoice_mail_prepare(p_document uuid) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.invoice_mail_prepare(p_document) $gw$;
create function public.gw_invoice_mail_consume(p_preview uuid,p_hash text) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.invoice_mail_consume(p_preview,p_hash) $gw$;
create function public.gw_invoice_mail_status() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.invoice_mail_status() $gw$;
create function public.gw_invoice_mail_provider_ref(p_attempt uuid) returns uuid language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.invoice_mail_provider_ref(p_attempt) $gw$;
create function public.gw_invoice_mail_record(p_attempt uuid,p_event text,p_provider uuid,p_http int,p_delivery text) returns boolean language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.invoice_mail_record(p_attempt,p_event,p_provider,p_http,p_delivery) $gw$;
revoke all on function public.gw_invoice_mail_prepare(uuid),public.gw_invoice_mail_consume(uuid,text),public.gw_invoice_mail_status(),public.gw_invoice_mail_provider_ref(uuid),public.gw_invoice_mail_record(uuid,text,uuid,int,text) from public,anon,authenticated,service_role;
grant execute on function public.gw_invoice_mail_prepare(uuid),public.gw_invoice_mail_consume(uuid,text),public.gw_invoice_mail_status(),public.gw_invoice_mail_provider_ref(uuid) to authenticated;
grant execute on function public.gw_invoice_mail_record(uuid,text,uuid,int,text) to service_role;
