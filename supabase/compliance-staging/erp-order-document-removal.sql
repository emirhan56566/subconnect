-- Remove internal document drafts from active use with append-only tombstones.
-- No physical deletion; original revisions and access rules are retained.
ALTER TABLE gewerkora_erp.order_doc_versions DROP CONSTRAINT order_doc_versions_state_check, ADD CONSTRAINT order_doc_versions_state_check CHECK (state IN ('draft','reviewed','deleted'));
CREATE OR REPLACE FUNCTION gewerkora_erp.order_close_snapshot(p_job uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'pg_catalog'
AS $function$
with docs as (select distinct on(document_id) id,state from gewerkora_erp.order_doc_versions where job_id=p_job order by document_id,id desc),
inv as (select d.id,d.gross_cents,d.net_cents,l.plan_id,exists(select 1 from gewerkora_billing.test_documents c where c.original_id=d.id and c.kind='cancellation') cancelled,coalesce((select sum(p.cents)::bigint from gewerkora_erp.payment_entries p where p.document_id=d.id),0) paid from gewerkora_erp.case_invoices l join gewerkora_billing.test_documents d on d.id=l.document_id where l.job_id=p_job)
select jsonb_build_object('order_number',gewerkora_erp.case_number_info(p_job)->>'order_number',
 'stage',coalesce((select stage from gewerkora_v2.case_work where job_id=p_job),'new'),
 'open_tasks',(select count(*) from gewerkora_v2.case_tasks where job_id=p_job and done_at is null),
 'task_revision',(select coalesce(max(greatest(created_at,done_at))::text,'') from gewerkora_v2.case_tasks where job_id=p_job),
 'drafts',(select count(*) from docs where state='draft'),'documents',(select count(*) from docs where state<>'deleted'),
 'document_revision',(select coalesce(max(id),0)::text from docs),
 'fee_revision',(select coalesce(max(id),0)::text from gewerkora_erp.fee_plans where job_id=p_job),
 'invoice',(select to_jsonb(i) from inv i),
 'payment_revision',(select coalesce(max(p.id),0)::text from gewerkora_erp.payment_entries p join inv i on i.id=p.document_id),
 'case_updated_at',(select updated_at from gewerkora_v2.case_work where job_id=p_job),
 'status',(select status from gewerkora_v2.jobs where id=p_job),'pilot',gewerkora_erp.is_pilot_case(p_job))
$function$;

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
 return jsonb_build_object('draft_only',true,'document_id',v.document_id,'revision',v.id::text,'job_id',v.job_id,'kind',v.kind,'title',v.title,'body',v.body,'state',v.state,'numbers',gewerkora_erp.case_number_info(p_job));
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.order_doc_packet(p_job uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease(); n jsonb;
begin
 n:=gewerkora_erp.case_number_info(p_job);
 if n->>'order_number' is null then raise exception 'Order required';end if;
 return jsonb_build_object('draft_only',true,'rows',(select coalesce(jsonb_agg(to_jsonb(x)||jsonb_build_object('numbers',n) order by x.id),'[]'::jsonb) from (select distinct on(document_id) id,id::text revision,document_id,job_id,kind,title,body,state from gewerkora_erp.order_doc_versions where job_id=p_job order by document_id,id desc)x where x.state<>'deleted'));
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.order_doc_read(p_job uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
declare sid uuid:=gewerkora_admin_security.require_lease();
begin
 if gewerkora_erp.case_number_info(p_job)->>'order_number' is null then raise exception 'Order required';end if;
 return jsonb_build_object('draft_only',true,'rows',(select coalesce(jsonb_agg(to_jsonb(x) order by x.id desc),'[]'::jsonb) from (select distinct on(document_id) id::text revision, id,document_id,kind,title,state,created_at from gewerkora_erp.order_doc_versions where job_id=p_job order by document_id,id desc)x where x.state<>'deleted'),'history_count',(select count(*) from gewerkora_erp.order_doc_versions where job_id=p_job));
end $function$;

CREATE OR REPLACE FUNCTION gewerkora_erp.order_doc_record(p_job uuid, p_doc uuid, p_expected bigint, p_action text, p_data jsonb, p_actor uuid, p_session uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
declare old gewerkora_erp.order_doc_versions%rowtype; v jsonb; k text; ident uuid; rev bigint; title_value text; body_value text; state_value text:='draft';
begin
 if p_actor is null or p_session is null or p_doc is null or jsonb_typeof(p_data) is distinct from 'object' or length(p_data::text)>40000 then raise exception 'Invalid document';end if;
 perform 1 from gewerkora_v2.jobs where id=p_job and kind in ('request','sos','direct') for update;
 if not found or gewerkora_erp.case_number_info(p_job)->>'order_number' is null then raise exception 'Order required';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-order-doc:'||p_doc,0));
 select * into old from gewerkora_erp.order_doc_versions where document_id=p_doc order by id desc limit 1;
 if old.id is not null and old.job_id<>p_job then raise exception 'Document unavailable';end if;
 if coalesce(old.id,0) is distinct from p_expected then raise exception 'Document changed' using errcode='40001';end if;
 if old.state='deleted' then raise exception 'Document removed';end if;
 if p_action='generate' then
  if old.id is not null or (select count(*) from (select distinct on(document_id) state from gewerkora_erp.order_doc_versions where job_id=p_job order by document_id,id desc) latest where state<>'deleted')>=100 then raise exception 'Document exists or limit';end if;
  k:=p_data->>'kind';v:=gewerkora_erp.order_doc_template(p_job,k);title_value:=v->>'title';body_value:=v->>'body';
 elsif p_action='delete' then
  if old.id is null then raise exception 'Unknown document';end if;
  k:=old.kind;title_value:='Entfernt';body_value:='Interner Löschvermerk';state_value:='deleted';
 elsif p_action='edit' then
  if old.id is null then raise exception 'Unknown document';end if;
  k:=old.kind;title_value:=btrim(p_data->>'title');body_value:=p_data->>'body';
 elsif p_action='review' then
  if old.id is null or old.state<>'draft' or not exists(select 1 from gewerkora_erp.order_doc_previews where version_id=old.id and actor_id=p_actor and session_id=p_session) then raise exception 'Open current preview first';end if;
  k:=old.kind;title_value:=old.title;body_value:=old.body;state_value:='reviewed';
 else raise exception 'Invalid action';end if;
 insert into gewerkora_erp.order_doc_versions(document_id,job_id,kind,title,body,state,actor_id) values(p_doc,p_job,k,title_value,body_value,state_value,p_actor) returning id into rev;
 return jsonb_build_object('recorded',true,'document_id',p_doc,'revision',rev::text,'state',state_value,'external_action',false);
end $function$;

