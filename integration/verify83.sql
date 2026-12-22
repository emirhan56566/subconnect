begin;
select set_config('gw83.test', (select json_build_object('k',code,'uuid',job_id)::text from gewerkora_erp.case_numbers limit 1),true);
set local role gw83_writer;
set local search_path=pg_catalog,gewerkora_r83;
select pg_advisory_xact_lock(830081,1);
do $$
declare v jsonb:=current_setting('gw83.test')::jsonb;
begin
insert into records(kind,k,payload) values('links',v->>'k',v::text);
begin
insert into records(kind,k,payload) values('links','invalid','{}');
raise exception 'test failed';
exception when foreign_key_violation then null;end;
insert into log(at,kind,k,hash) values('test','test','test',repeat('0',64));
begin
delete from log where kind='test';
raise exception 'test failed';
exception when insufficient_privilege then null;end;
end $$;
select count(*)=1 as link_ok, (select count(*)=1 from log) as log_ok from records;
rollback;
