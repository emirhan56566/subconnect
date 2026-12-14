-- Read-only archived synthetic PDF preview; no real invoice creation or delivery.
create function gewerkora_admin_security.test_invoice_pdf(p_intent uuid,p_hash text) returns jsonb
language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease(); i gewerkora_admin_security.approval_intents%rowtype; a record; expected_hash text;
begin
 select * into i from gewerkora_admin_security.approval_intents where id=p_intent;
 if not found or i.kind is distinct from 'test_invoice_review' or i.actor_id is distinct from auth.uid() or i.session_id is distinct from sid or i.expires_at<=now() or i.payload_hash is distinct from p_hash then raise exception 'Invalid PDF preview intent' using errcode='42501';end if;
 if exists(select 1 from gewerkora_admin_security.approval_events where intent_id=i.id) then raise exception 'Approval already consumed' using errcode='42501';end if;
 select x->>'sha256' into expected_hash from jsonb_array_elements(i.payload->'artifacts') x where x->>'format'='pdf_preview';
 select d.document_number,t.content,t.sha256_hex into a from gewerkora_billing.test_documents d join gewerkora_billing.test_artifacts t on t.document_id=d.id where d.id=i.target_id and t.format='pdf_preview';
 if not found or a.document_number !~ '^GW-TEST-[0-9]{4}-[0-9]{6}$' or expected_hash is null or a.sha256_hex is distinct from expected_hash or encode(sha256(a.content),'hex') is distinct from expected_hash or octet_length(a.content) not between 5 and 2000000 or substring(a.content from 1 for 5)<>decode('255044462d','hex') then raise exception 'Archived PDF unavailable or changed' using errcode='42501';end if;
 return jsonb_build_object('document_number',a.document_number,'mime_type','application/pdf','sha256',a.sha256_hex,'size_bytes',octet_length(a.content),'pdf_base64',replace(encode(a.content,'base64'),chr(10),''),'test_only',true);
end $gw$;
revoke all on function gewerkora_admin_security.test_invoice_pdf(uuid,text) from public,anon,authenticated,service_role;
grant execute on function gewerkora_admin_security.test_invoice_pdf(uuid,text) to authenticated;
create function public.gw_owner_test_invoice_pdf(p_intent uuid,p_hash text) returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_admin_security.test_invoice_pdf(p_intent,p_hash) $gw$;
revoke all on function public.gw_owner_test_invoice_pdf(uuid,text) from public,anon,authenticated,service_role;
grant execute on function public.gw_owner_test_invoice_pdf(uuid,text) to authenticated;
-- No storage policy, public URL or direct archive table access is granted.
