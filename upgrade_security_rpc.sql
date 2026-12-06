do $$
declare f record;
begin
 for f in select p.oid,p.oid::regprocedure as signature,has_function_privilege('authenticated',p.oid,'execute') as auth_access,has_function_privilege('service_role',p.oid,'execute') as service_access from pg_proc p where p.pronamespace='public'::regnamespace and p.proname like 'sc\_%' escape '\' and p.prosecdef and p.proname<>'sc_track' and has_function_privilege('anon',p.oid,'execute')
 loop
  execute format('revoke execute on function %s from public,anon',f.signature);
  if f.auth_access then execute format('grant execute on function %s to authenticated',f.signature); end if;
  if f.service_access then execute format('grant execute on function %s to service_role',f.signature); end if;
 end loop;
end $$;