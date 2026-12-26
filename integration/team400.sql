-- R397–399. Re-evaluate the team after each rule change. Leave unresolved notices with the owner.
-- Editing or toggling a base rule must not silently forward different tasks under an old authorization.
do $upgrade$
declare def text; changed text;
begin
 def:=pg_get_functiondef('gewerkora_erp.routes390(jsonb)'::regprocedure);
 changed:=replace(def,'k.enabled and not (select stopped',
 $q$k.enabled and (spec is not null or r.d->>'rule_version'=k.rev::text) and not (select stopped$q$);
 if changed=def then raise exception 'Unexpected route version';end if;
 execute changed;
 def:=pg_get_functiondef('public.gw_ops390(text,jsonb)'::regprocedure);
 changed:=replace(def,$q$'ready',ready390(t.uid)$q$,$q$'ready',ready390(t.uid),'passed',t.passed,'released',t.released,'enabled',t.cfg->>'enabled'='true',
 'required',nullif(t.cfg->>'required',''),
 'proof_until',(select max(ff.expires) from files26 ff where ff.person=t.uid and ff.kind=t.cfg->>'required' and ff.state='geprüft'
   and not exists(select from files26 g where g.person=t.uid and g.kind=ff.kind and g.state='geprüft' and g.expires is null)),
 'finance',coalesce(t.cfg->>'finance28','false')='true','mail',coalesce(t.cfg->>'mail29','false')='true'$q$);
 changed:=replace(changed,$q$'trigger',r.trigger_key$q$,$q$'rule_version',r.rev,'trigger',r.trigger_key,
 'unresolved',(select count(*) from inbox350 it where it.rule_id=r.id and it.state='open' and it.job is not null)$q$);
 changed:=replace(changed,$q$x:=jsonb_build_object('rule',item_id,'active'$q$,$q$
 if (op='preview' or p->>'active'='yes') and not exists(select from rules350 b where b.id=item_id and b.rev=(p->>'rule_version')::int)
 then raise exception 'R400 rule';end if;
 x:=jsonb_build_object('rule',item_id,'rule_version',(select rev from rules350 b where b.id=item_id),'active'$q$);
 changed:=replace(changed,$q$'route',valid390(u,j,n)$q$,$q$'route',valid390(u,j,n),'assigned',(select g.person from assign26 g where g.job=j and g.phase in (0,phase390(n)) order by g.phase desc limit 1)$q$);
 if position('proof_until' in changed)=0 or position('R400 rule' in changed)=0 or position('unresolved' in changed)=0 or position('''assigned'',(select g.person' in changed)=0
 then raise exception 'Unexpected review centre version';end if;
 execute changed;
end $upgrade$;
notify pgrst,'reload schema';
