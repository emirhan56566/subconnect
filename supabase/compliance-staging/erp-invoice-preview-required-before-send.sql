-- Test invoices require the archived PDF to be served and explicitly reviewed in the current owner session.
create table gewerkora_admin_security.invoice_pdf_views(
 intent_id uuid primary key references gewerkora_admin_security.approval_intents(id),
 actor_id uuid not null references auth.users(id),session_id uuid not null,
 document_id uuid not null references gewerkora_billing.test_documents(id),
 pdf_sha256 text not null check(pdf_sha256~'^[0-9a-f]{64}$'),viewed_at timestamptz not null default now()
);
alter table gewerkora_admin_security.invoice_pdf_views enable row level security;
revoke all on gewerkora_admin_security.invoice_pdf_views from public,anon,authenticated,service_role;
create trigger gw_invoice_pdf_view_immutable before update or delete on gewerkora_admin_security.invoice_pdf_views for each row execute function gewerkora_admin_security.reject_mutation();
create function gewerkora_admin_security.invoice_pdf_reviewed(p_doc uuid,p_sha text,p_actor uuid,p_session uuid) returns boolean
language sql stable set search_path=pg_catalog as $gw$
select exists(select 1 from gewerkora_admin_security.invoice_pdf_views v join gewerkora_admin_security.approval_events e on e.intent_id=v.intent_id join gewerkora_admin_security.approval_intents i on i.id=v.intent_id where v.document_id=p_doc and v.pdf_sha256=p_sha and v.actor_id=p_actor and v.session_id=p_session and e.actor_id=p_actor and e.target_id=p_doc and e.kind='test_invoice_review' and e.outcome='test_review_only' and e.payload_hash=i.payload_hash and e.recorded_at>=v.viewed_at)
$gw$;
revoke all on function gewerkora_admin_security.invoice_pdf_reviewed(uuid,text,uuid,uuid) from public,anon,authenticated,service_role;
CREATE OR REPLACE FUNCTION gewerkora_admin_security.test_invoice_pdf(p_intent uuid, p_hash text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); i gewerkora_admin_security.approval_intents%rowtype; a record; expected_hash text;
begin
 select * into i from gewerkora_admin_security.approval_intents where id=p_intent;
 if not found or i.kind is distinct from 'test_invoice_review' or i.actor_id is distinct from auth.uid() or i.session_id is distinct from sid or i.expires_at<=now() or i.payload_hash is distinct from p_hash then raise exception 'Invalid PDF preview intent' using errcode='42501';end if;
 if exists(select 1 from gewerkora_admin_security.approval_events where intent_id=i.id) then raise exception 'Approval already consumed' using errcode='42501';end if;
 select x->>'sha256' into expected_hash from jsonb_array_elements(i.payload->'artifacts') x where x->>'format'='pdf_preview';
 select d.document_number,t.content,t.sha256_hex into a from gewerkora_billing.test_documents d join gewerkora_billing.test_artifacts t on t.document_id=d.id where d.id=i.target_id and t.format='pdf_preview';
 if not found or a.document_number !~ '^GW-TEST-[0-9]{4}-[0-9]{6}$' or expected_hash is null or a.sha256_hex is distinct from expected_hash or encode(sha256(a.content),'hex') is distinct from expected_hash or octet_length(a.content) not between 5 and 2000000 or substring(a.content from 1 for 5)<>decode('255044462d','hex') then raise exception 'Archived PDF unavailable or changed' using errcode='42501';end if;
 insert into gewerkora_admin_security.invoice_pdf_views(intent_id,actor_id,session_id,document_id,pdf_sha256) values(i.id,auth.uid(),sid,i.target_id,a.sha256_hex) on conflict(intent_id) do nothing;
 return jsonb_build_object('document_number',a.document_number,'mime_type','application/pdf','sha256',a.sha256_hex,'size_bytes',octet_length(a.content),'pdf_base64',replace(encode(a.content,'base64'),chr(10),''),'test_only',true);
end $function$;
CREATE OR REPLACE FUNCTION gewerkora_admin_security.confirm_approval(p_intent uuid, p_hash text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); i gewerkora_admin_security.approval_intents%rowtype; cur jsonb; out_kind text; last_totp numeric;
begin
 perform gewerkora_admin_security.require_lease();
 select * into strict i from gewerkora_admin_security.approval_intents where id=p_intent for update;
 if i.actor_id is distinct from auth.uid() or i.session_id is distinct from sid or i.expires_at<=now() or i.payload_hash is distinct from p_hash then raise exception 'Invalid approval intent' using errcode='42501';end if;

 if exists(select 1 from gewerkora_admin_security.approval_events where intent_id=i.id) then raise exception 'Approval already consumed' using errcode='23505';end if;
 if i.kind in ('quality_clear','quality_suspend') then
 perform 1 from gewerkora_quality.scopes where id=i.target_id for update;
 perform 1 from gewerkora_v2.companies where id=(select company_id from gewerkora_quality.scopes where id=i.target_id) for update;
 end if;
 cur:=gewerkora_admin_security.approval_payload(i.kind,i.target_id,i.payload->>'reason');
 if cur is distinct from i.payload then raise exception 'Approval payload changed' using errcode='42501';end if;
 if i.kind='test_invoice_review' then
 if not exists(select 1 from gewerkora_admin_security.invoice_pdf_views v where v.intent_id=i.id and v.actor_id=auth.uid() and v.session_id=sid and v.document_id=i.target_id) then raise exception 'Open the archived PDF first' using errcode='42501';end if;
 out_kind:='test_review_only';
 else perform gewerkora_quality.decide(auth.uid(),i.target_id,case when i.kind='quality_clear' then 'cleared' else 'suspended' end,i.payload->>'reason');out_kind:='staging_quality_decision';end if;
 insert into gewerkora_admin_security.approval_events(intent_id,actor_id,kind,target_id,payload_hash,outcome) values(i.id,auth.uid(),i.kind,i.target_id,i.payload_hash,out_kind);
 return jsonb_build_object('accepted',true,'outcome',out_kind,'invoice_sent',false,'production_eligible',false);
end $function$;
CREATE OR REPLACE FUNCTION gewerkora_admin_security.invoice_mail_prepare(p_document uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); v jsonb; p gewerkora_admin_security.invoice_mail_previews%rowtype;
begin
 if exists(select 1 from gewerkora_admin_security.invoice_mail_attempts where document_id=p_document) then raise exception 'Test document already attempted' using errcode='23505';end if;
 v:=gewerkora_admin_security.invoice_mail_payload(p_document);
 if not gewerkora_admin_security.invoice_pdf_reviewed(p_document,v->>'pdf_sha256',auth.uid(),sid) then raise exception 'Current PDF review required' using errcode='42501';end if;
 insert into gewerkora_admin_security.invoice_mail_previews(actor_id,session_id,document_id,payload,payload_hash) values(auth.uid(),sid,p_document,v,encode(sha256(convert_to(v::text,'UTF8')),'hex')) returning * into p;
 return jsonb_build_object('id',p.id,'hash',p.payload_hash,'payload',p.payload,'expires_at',p.expires_at);
end $function$;
CREATE OR REPLACE FUNCTION gewerkora_admin_security.invoice_mail_consume(p_preview uuid, p_hash text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); p gewerkora_admin_security.invoice_mail_previews%rowtype; a uuid; last_totp numeric; bytes bytea;
begin
 perform gewerkora_admin_security.require_lease();
 select * into strict p from gewerkora_admin_security.invoice_mail_previews where id=p_preview for update;
 if p.actor_id is distinct from auth.uid() or p.session_id is distinct from sid or p.expires_at<=now() or p.payload_hash is distinct from p_hash then raise exception 'Invalid mail preview' using errcode='42501';end if;

 if not gewerkora_admin_security.invoice_pdf_reviewed(p.document_id,p.payload->>'pdf_sha256',auth.uid(),sid) then raise exception 'Current PDF review required' using errcode='42501';end if;
 if gewerkora_admin_security.invoice_mail_payload(p.document_id) is distinct from p.payload then raise exception 'Mail preview changed' using errcode='42501';end if;
 select content into strict bytes from gewerkora_billing.test_artifacts where document_id=p.document_id and format='pdf_preview';
 if encode(sha256(bytes),'hex') is distinct from p.payload->>'pdf_sha256' then raise exception 'Attachment changed' using errcode='42501';end if;
 insert into gewerkora_admin_security.invoice_mail_attempts(preview_id,document_id,actor_id) values(p.id,p.document_id,auth.uid()) returning id into a;
 return jsonb_build_object('attempt_id',a,'payload',p.payload,'pdf_base64',replace(encode(bytes,'base64'),chr(10),''));
end $function$;