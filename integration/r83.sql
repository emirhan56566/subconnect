-- Gewerkora staging. No public API or user credentials.
create role gw83_writer nologin noinherit nobypassrls;
grant gw83_writer to current_user;
create schema gewerkora_r83;
revoke all on schema gewerkora_r83 from public, anon, authenticated, service_role;
grant usage on schema gewerkora_r83 to gw83_writer;
create table gewerkora_r83.records (
  kind text not null, k text not null, payload text not null check(jsonb_typeof(payload::jsonb)='object'),
  position bigint generated always as identity, primary key(kind,k)
);
create index records_order on gewerkora_r83.records(kind,position desc);
create table gewerkora_r83.log (
  seq bigint generated always as identity primary key, at text not null,
  kind text not null, k text not null, hash text not null check(hash ~ '^[0-9a-f]{64}$')
);
revoke all on all tables in schema gewerkora_r83 from public,anon,authenticated,service_role;
alter table gewerkora_r83.records enable row level security;
alter table gewerkora_r83.log enable row level security;
grant select,insert,update,delete on gewerkora_r83.records to gw83_writer;
grant select,insert on gewerkora_r83.log to gw83_writer;
create policy internal_records on gewerkora_r83.records for all to gw83_writer using(true) with check(true);
create policy internal_log_read on gewerkora_r83.log for select to gw83_writer using(true);
create policy internal_log_append on gewerkora_r83.log for insert to gw83_writer with check(true);
create function gewerkora_r83.check_link() returns trigger
language plpgsql security definer set search_path='' as $$
begin
 if new.kind='links' and not exists (
    select 1 from gewerkora_erp.case_numbers n where n.code=new.k
    and n.job_id=(new.payload::jsonb->>'uuid')::uuid
 ) then raise exception 'Aktenzuordnung ungültig' using errcode='23503'; end if;
 return new;
end $$;
revoke all on function gewerkora_r83.check_link() from public,anon,authenticated,service_role;
create trigger validate_link before insert or update on gewerkora_r83.records
for each row execute function gewerkora_r83.check_link();
