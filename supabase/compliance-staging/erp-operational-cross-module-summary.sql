-- Central internal operating metrics without customer content or external actions.
create function gewerkora_erp.operational_summary() returns jsonb language sql stable set search_path=pg_catalog as $gw$
select jsonb_build_object(
 'active_cases',(select count(*) from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id where j.kind in ('request','sos','direct') and j.status in ('pending','open','selection','approved','contracted','paid','disputed') and coalesce(w.stage,'new')<>'done'),
 'open_tasks',(select count(*) from gewerkora_v2.case_tasks where done_at is null),
 'overdue_tasks',(select count(*) from gewerkora_v2.case_tasks where done_at is null and due_on<(now() at time zone 'Europe/Berlin')::date),
 'signals',(select count(*) from gewerkora_erp.automation_signals()),
 'rules_enabled',(select count(*) from gewerkora_erp.automation_rules where enabled),
 'workflow_enabled',(select count(*) from gewerkora_erp.workflow_auto_settings c join gewerkora_erp.management_latest('workflow') v on v.record_id=c.workflow_id and v.id=c.workflow_revision where c.enabled),
 'workflow_candidates',(select count(*) from gewerkora_erp.workflow_auto_candidates()),
 'staff_active',(select count(*) from gewerkora_v2.staff_members where active),
 'unassigned_tasks',(select count(*) from gewerkora_v2.case_tasks t where t.done_at is null and not exists(select 1 from gewerkora_v2.staff_assignments a where a.task_id=t.id)),
 'case_cost_count',(select count(distinct job_id) from gewerkora_erp.case_cost_versions),
 'test_docs',(select count(*) from gewerkora_billing.test_documents),
 'journal_count',(select count(*) from gewerkora_erp.lab_journal),
 'journal_links',(select count(*) from gewerkora_erp.journal_document_links),
 'test_journal_result',(select coalesce(sum(case when credit='income' then cents else 0 end)-sum(case when debit='income' then cents else 0 end)-sum(case when debit='expense' then cents else 0 end)+sum(case when credit='expense' then cents else 0 end),0)::text from gewerkora_erp.lab_journal),
 'contacts_new',(select count(*) from gewerkora_v2.contact_inbox where status='new'),
 'mail_accepted',(select count(*) from gewerkora_mail.outbox where state='accepted'),
 'mail_blocked',(select count(*) from gewerkora_mail.outbox where state='blocked'),
 'campaign_count',(select count(*) from gewerkora_erp.management_latest('campaign')),
 'consents_granted',(select count(*) from gewerkora_erp.management_latest('marketing_consent') where data->>'state'='granted'),
 'consents_withdrawn',(select count(*) from gewerkora_erp.management_latest('marketing_consent') where data->>'state'='withdrawn'),
 'members_active',(select count(*) from gewerkora_erp.management_latest('membership') where data->>'state'='test_active'),
 'membership_due',(select count(*) from gewerkora_erp.membership_due_periods()),
 'studio_fields',(select count(*) from gewerkora_erp.management_latest('studio_field') where data->>'active'='true'),
 'tenant_count',(select count(*) from gewerkora_erp.tenant_registry),
 'staging_enabled',(select staging_enabled from gewerkora_v2.settings where singleton),
 'legal_release_enabled',(select legal_release_enabled from gewerkora_billing.compliance_profile where singleton),
 'issuance_enabled',(select issuance_enabled from gewerkora_billing.issuer_profile where singleton)
)
$gw$;
revoke all on function gewerkora_erp.operational_summary() from public,anon,authenticated,service_role;
create function gewerkora_erp.operational_summary_read() returns jsonb language plpgsql security definer set search_path=pg_catalog as $gw$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 return jsonb_build_object('test_only',true,'data',gewerkora_erp.operational_summary());
end $gw$;
revoke all on function gewerkora_erp.operational_summary_read() from public,anon,authenticated,service_role;
grant execute on function gewerkora_erp.operational_summary_read() to authenticated;
create function public.gw_erp_operational_summary() returns jsonb language sql security invoker set search_path=pg_catalog as $gw$ select gewerkora_erp.operational_summary_read() $gw$;
revoke all on function public.gw_erp_operational_summary() from public,anon,authenticated,service_role;
grant execute on function public.gw_erp_operational_summary() to authenticated;
