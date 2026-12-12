-- Isolated synthetic invoice archive; never use these documents as invoices.
create table gewerkora_billing.test_number_counter (
 invoice_year integer primary key check(invoice_year between 2020 and 2100),
 last_number integer not null check(last_number between 1 and 999999)
);
create table gewerkora_billing.test_documents (
 id uuid primary key default gen_random_uuid(),
 document_number text not null unique check(document_number ~ '^GW-TEST-[0-9]{4}-[0-9]{6}$'),
 request_key text not null unique check(length(request_key) between 1 and 100),
 kind text not null check(kind in ('invoice','cancellation','replacement')),
 original_id uuid references gewerkora_billing.test_documents(id),
 cancellation_id uuid references gewerkora_billing.test_documents(id),
 reason text,
 issue_date date not null,
 service_date date not null,
 gross_cents bigint not null check(gross_cents between -10000000000 and 10000000000),
 net_cents bigint generated always as (round(gross_cents::numeric*100/119)::bigint) stored,
 vat_cents bigint generated always as (gross_cents-round(gross_cents::numeric*100/119)::bigint) stored,
 vat_rate integer not null default 19 check(vat_rate=19),
 currency text not null default 'EUR' check(currency='EUR'),
 issuer_snapshot jsonb not null default '{"name":"Gewerkora Musterbetrieb","street":"Musterweg 1","postal_code":"12345","city":"Musterstadt","country":"DE","test":true}',
 recipient_snapshot jsonb not null default '{"name":"Muster-Fachbetrieb GmbH","street":"Beispielweg 2","postal_code":"12345","city":"Musterstadt","country":"DE","test":true}',
 created_at timestamptz not null default now(),
 check((kind='invoice' and original_id is null and cancellation_id is null and gross_cents>0) or
 (kind='cancellation' and original_id is not null and cancellation_id is null and gross_cents<0 and length(btrim(reason))>0) or
 (kind='replacement' and original_id is not null and cancellation_id is not null and gross_cents>0 and length(btrim(reason))>0))
);
create unique index test_one_cancellation on gewerkora_billing.test_documents(original_id) where kind='cancellation';
create unique index test_one_replacement on gewerkora_billing.test_documents(cancellation_id) where kind='replacement';
create table gewerkora_billing.test_artifacts (
 document_id uuid not null references gewerkora_billing.test_documents(id),
 format text not null check(format in ('pdf_preview','ubl_prototype','cii_prototype')),
 content bytea not null check(octet_length(content) between 1 and 2000000),
 sha256_hex text generated always as (encode(sha256(content),'hex')) stored,
 created_at timestamptz not null default now(),
 primary key(document_id,format),
 check(format<>'pdf_preview' or substring(content from 1 for 5)=convert_to('%PDF-','UTF8'))
);
alter table gewerkora_billing.test_number_counter enable row level security;
alter table gewerkora_billing.test_documents enable row level security;
alter table gewerkora_billing.test_artifacts enable row level security;
revoke all on gewerkora_billing.test_number_counter,gewerkora_billing.test_documents,gewerkora_billing.test_artifacts from public,anon,authenticated,service_role;
create function gewerkora_billing.reject_test_document_mutation() returns trigger language plpgsql security invoker set search_path=pg_catalog as $$
begin raise exception 'Archived test records are append-only';end $$;
revoke all on function gewerkora_billing.reject_test_document_mutation() from public,anon,authenticated,service_role;
create trigger test_documents_immutable before update or delete on gewerkora_billing.test_documents for each row execute function gewerkora_billing.reject_test_document_mutation();
create trigger test_artifacts_immutable before update or delete on gewerkora_billing.test_artifacts for each row execute function gewerkora_billing.reject_test_document_mutation();
create function gewerkora_billing.make_test_document(p_key text,p_kind text,p_gross bigint,p_original uuid default null,p_cancellation uuid default null,p_reason text default null)
returns gewerkora_billing.test_documents language plpgsql security invoker set search_path=pg_catalog as $$
declare d gewerkora_billing.test_documents%rowtype; orig gewerkora_billing.test_documents%rowtype; c gewerkora_billing.test_documents%rowtype; dt date:=(now() at time zone 'Europe/Berlin')::date; yr integer; n integer;
begin
 if not exists(select 1 from gewerkora_v2.settings where singleton and staging_enabled) or not exists(select 1 from gewerkora_billing.issuer_profile where singleton and not issuance_enabled) then raise exception 'Test-only guard';end if;
 if p_key is null or length(p_key) not between 1 and 100 or p_kind is null or p_kind not in ('invoice','cancellation','replacement') then raise exception 'Invalid test request';end if;
 perform pg_advisory_xact_lock(hashtextextended('gw-test-doc:'||p_key,0));
 select * into d from gewerkora_billing.test_documents where request_key=p_key;
 if found then
 if d.kind is distinct from p_kind or d.gross_cents is distinct from p_gross or d.original_id is distinct from p_original or d.cancellation_id is distinct from p_cancellation or d.reason is distinct from p_reason then raise exception 'Idempotency conflict';end if;
 return d;end if;
 if p_kind<>'invoice' then
 select * into strict orig from gewerkora_billing.test_documents where id=p_original for update;
 if orig.kind not in ('invoice','replacement') then raise exception 'Invalid original';end if;
 if p_reason is null or length(btrim(p_reason)) not between 1 and 300 then raise exception 'Reason required';end if;
 if p_kind='cancellation' and p_gross is distinct from -orig.gross_cents then raise exception 'Cancellation must reverse full gross';end if;
 if p_kind='replacement' then
 select * into strict c from gewerkora_billing.test_documents where id=p_cancellation and kind='cancellation' and original_id=orig.id;
 end if;
 end if;
 yr:=extract(year from dt)::integer;
 insert into gewerkora_billing.test_number_counter(invoice_year,last_number) values(yr,1)
 on conflict(invoice_year) do update set last_number=gewerkora_billing.test_number_counter.last_number+1 returning last_number into n;
 insert into gewerkora_billing.test_documents(document_number,request_key,kind,original_id,cancellation_id,reason,issue_date,service_date,gross_cents)
 values('GW-TEST-'||yr||'-'||lpad(n::text,6,'0'),p_key,p_kind,p_original,p_cancellation,p_reason,dt,coalesce(orig.service_date,dt),p_gross) returning * into d;
 return d;
end $$;
revoke all on function gewerkora_billing.make_test_document(text,text,bigint,uuid,uuid,text) from public,anon,authenticated,service_role;
-- No production number allocation, tax invoice, payment or email trigger.
