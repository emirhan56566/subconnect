-- Separate, private staging directory. Never enables issuance.
create table gewerkora_erp.master190(
 owner_id uuid not null, code text not null, kind text not null check(kind in ('company','buyer','supplier')),
 rev int not null, data jsonb not null, saved timestamptz not null default now(),primary key(owner_id,code,rev));
create table gewerkora_erp.links190(
 owner_id uuid not null, job uuid references gewerkora_v2.jobs(id),kind text not null,code text not null,
 saved timestamptz not null default now(),primary key(owner_id,job,kind));
alter table gewerkora_erp.master190 enable row level security;
alter table gewerkora_erp.links190 enable row level security;
revoke all on gewerkora_erp.master190,gewerkora_erp.links190 from public,anon,authenticated,service_role;

create function gewerkora_erp.context190(j uuid) returns jsonb language sql stable set search_path=pg_catalog as $$
 with latest as (select distinct on(code) * from gewerkora_erp.master190 where owner_id=auth.uid() order by code,rev desc),
 linked as (select m.kind,m.data||jsonb_build_object('code',m.code,'rev',m.rev) item from latest m join gewerkora_erp.links190 l using(owner_id,code,kind) where l.job=j),
 contact as (select * from gewerkora_admin_security.case_contact_history where job_id=j order by recorded_at desc,id desc limit 1)
 select jsonb_build_object('company',coalesce((select data from latest where kind='company'),'{}'),
 'buyer',coalesce((select item from linked where kind='buyer'),
 (select jsonb_build_object('name',coalesce(nullif(c.company,''),nullif(c.name,''),r.contact_name,o.name),'person',c.name,
 'email',coalesce(nullif(c.email,''),r.contact_email,k.email),'phone',coalesce(nullif(c.phone,''),r.contact_phone,k.phone),'address',c.address,'project',b.title)
 from gewerkora_v2.jobs b left join contact c on true left join gewerkora_v2.request_contacts r on r.job_id=b.id
 left join gewerkora_v2.companies o on o.id=b.company_id left join gewerkora_v2.company_contacts k on k.company_id=o.id where b.id=j limit 1),'{}'),
 'supplier',coalesce((select item from linked where kind='supplier'),'{}'),
 'numbers',case when j is not null then gewerkora_erp.case_number_info(j) end,
 'project',(select title from gewerkora_v2.jobs where id=j))
$$;
revoke all on function gewerkora_erp.context190(uuid) from public,anon,authenticated,service_role;

create function gewerkora_erp.rate190() returns integer language sql stable set search_path=pg_catalog as $$
 select coalesce((select case when data->>'regime'='small' then 0 else nullif(data->>'tax','')::int end
 from gewerkora_erp.master190 where owner_id=auth.uid() and kind='company' and
 coalesce(nullif(data->>'valid','')::date,current_date)<=current_date order by rev desc limit 1),19)
$$;
revoke all on function gewerkora_erp.rate190() from public,anon,authenticated,service_role;

create function public.gw_master190(op text,j uuid,p jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare a uuid:=auth.uid(); k text:=p->>'kind'; c text:=nullif(p->>'code',''); d jsonb:=p->'data'; v int; n bigint; pref text; cfg jsonb; dup jsonb;
begin
 if a is null or not exists(select from gewerkora_v2.owner_identity where user_id=a) or
 not exists(select from gewerkora_v2.settings where singleton and staging_enabled) or
 not exists(select from gewerkora_billing.issuer_profile where singleton and not issuance_enabled)
 then raise exception 'Owner staging only';end if;
 perform gewerkora_admin_security.require_lease();
 if j is not null and not exists(select from gewerkora_v2.jobs where id=j and kind in ('request','direct','sos')) then raise exception 'Invalid job';end if;
 if op='rate' then return jsonb_build_object('rate',gewerkora_erp.rate190());end if;
 if op='context' then
 return jsonb_set(gewerkora_erp.context190(j),'{company}',coalesce((select data from gewerkora_erp.master190 where owner_id=a and kind='company' and coalesce(nullif(data->>'valid','')::date,current_date)<=current_date order by rev desc limit 1),'{}'::jsonb));end if;
 if op='list' then
 return jsonb_build_object('context',gewerkora_erp.context190(j),'rows',coalesce((select jsonb_agg(to_jsonb(t) order by t.saved desc)
 from (select distinct on(m.code) m.code,m.kind,m.rev,m.data,m.saved,
 (select jsonb_agg(jsonb_build_object('id',l.job,'title',b.title,'numbers',gewerkora_erp.case_number_info(l.job))) from gewerkora_erp.links190 l join gewerkora_v2.jobs b on b.id=l.job where l.owner_id=a and l.code=m.code) jobs
 from gewerkora_erp.master190 m where owner_id=a order by m.code,m.rev desc)t),'[]'));
 end if;
 if op='history' then return jsonb_build_object('versions',(select jsonb_agg(jsonb_build_object('rev',rev,'at',saved) order by rev desc) from gewerkora_erp.master190 where owner_id=a and code=c));end if;
 if k is null or k not in ('company','buyer','supplier') then raise exception 'Kind';end if;
 perform pg_advisory_xact_lock(hashtextextended(a::text,190));
 select data into cfg from gewerkora_erp.master190 where owner_id=a and kind='company' order by rev desc limit 1;
 if op='save' then
 if jsonb_typeof(d) is distinct from 'object' or length(d::text)>240000 or d ?| array['code','rev','owner_id','issuance_enabled']
 or exists(select from jsonb_each(d) where jsonb_typeof(value)<>'string' or (key<>'logo' and length(value::text)>2002))
 or coalesce(d->>'logo','')<>'' and d->>'logo' !~ '^data:image/(png|jpeg);base64,[A-Za-z0-9+/=]+$'
 then raise exception 'Invalid fields';end if;
 if k='company' then
 c:='COMPANY';
 if nullif(d->>'valid','') is not null then perform (d->>'valid')::date;end if;
 if coalesce(d->>'regime','') not in ('','regular','small','other') or coalesce(d->>'tax','') not in ('','0','7','19') then raise exception 'Tax';end if;
 foreach pref in array array['buyer','supplier'] loop
 if coalesce(d->>pref,'') !~ '^[A-Z]{2,6}$' or d->>'buyer'=d->>'supplier' or (exists(select from gewerkora_erp.master190 where owner_id=a and kind=pref)
 and d->>pref is distinct from coalesce(cfg->>pref,case pref when 'buyer' then 'KD' else 'FB' end)) then raise exception 'Prefix locked';end if;
 end loop;
 else
 if nullif(trim(d->>'name'),'') is null then raise exception 'Name';end if;
 if c is null then
 select jsonb_agg(x.code) into dup from (select distinct on(code) code,data from gewerkora_erp.master190 where owner_id=a and kind=k order by code,rev desc)x
 where exists(select from unnest(array['name','email','vat','address']) u where nullif(lower(trim(d->>u)),'')=lower(trim(x.data->>u)))
 or nullif(regexp_replace(d->>'phone','[^0-9]','','g'),'')=regexp_replace(x.data->>'phone','[^0-9]','','g');
 if dup is not null and p->>'separate' is distinct from 'yes' then return jsonb_build_object('duplicates',dup);end if;
 select count(*)+1 into n from gewerkora_erp.master190 where owner_id=a and kind=k and rev=1;
 pref:=coalesce(cfg->>k,case k when 'buyer' then 'KD' else 'FB' end);
 c:=pref||'-'||lpad(n::text,greatest(6,length(n::text)),'0');
 elsif not exists(select from gewerkora_erp.master190 where owner_id=a and code=c and kind=k) then raise exception 'Unknown number';end if;
 end if;
 select coalesce(max(rev),0) into v from gewerkora_erp.master190 where owner_id=a and code=c and kind=k;
 if v is distinct from (p->>'rev')::int then raise exception 'Version changed';end if;
 insert into gewerkora_erp.master190(owner_id,code,kind,rev,data) values(a,c,k,v+1,d);
 elsif op is distinct from 'link' or j is null or k='company' or not exists(select from gewerkora_erp.master190 where owner_id=a and code=c and kind=k) then raise exception 'Invalid link';end if;
 if j is not null and k<>'company' then
 if (select code from gewerkora_erp.links190 where owner_id=a and job=j and kind=k) is distinct from (p->>'previous') then raise exception 'Version changed';end if;
 insert into gewerkora_erp.links190 values(a,j,k,c,now()) on conflict(owner_id,job,kind) do update set code=excluded.code,saved=now();
 end if;
 return jsonb_build_object('code',c,'saved',true);
end $$;
revoke all on function public.gw_master190(text,uuid,jsonb) from public,anon,service_role;
grant execute on function public.gw_master190(text,uuid,jsonb) to authenticated;
-- Populate new documents only. No private tax or bank fields in general templates.
do $patch$
declare src text;
begin
 src:=pg_get_functiondef('gewerkora_erp.order_doc_template(uuid,text)'::regprocedure);
 src:=replace(src,'declare j gewerkora_v2.jobs%rowtype;', $x$declare m190 jsonb:=gewerkora_erp.context190(p_job); u190 jsonb:=m190->'company'; b190 jsonb:=m190->'buyer';
 head190 text:=concat_ws(chr(10),nullif(u190->>'issuer',''),nullif(u190->>'address',''),nullif(u190->>'contact',''),nullif(u190->>'registerText',''));
 j gewerkora_v2.jobs%rowtype;$x$);
 src:=replace(src,'return gewerkora_erp.lv_doc_template(p_job,p_kind);', $x$selection:=gewerkora_erp.lv_doc_template(p_job,p_kind);
 return selection||jsonb_build_object('body',concat_ws(chr(10),nullif(head190,''),selection->>'body'));$x$);
 src:=replace(src,$x$prefix:='Gewerkora – ENTWURF$x$,$x$prefix:=coalesce(nullif(head190,''),'Gewerkora')||' – ENTWURF$x$);
 src:=replace(src,$x$coalesce(r.contact_name,company_name,'[ergänzen]')$x$,$x$coalesce(nullif(b190->>'name',''),r.contact_name,company_name,'[ergänzen]')||coalesce(' · '||(b190->>'code'),'')$x$);
 src:=replace(src,$x$'Anschrift: [prüfen und ergänzen]'$x$,$x$'Anschrift: '||coalesce(nullif(b190->>'address',''),'[prüfen und ergänzen]')$x$);
 src:=replace(src,'coalesce(r.contact_email,company_email,','coalesce(nullif(b190->>''email'',''''),r.contact_email,company_email,');
 if src not like '%head190%head190%head190%b190%address%' then raise exception 'Unexpected template';end if;
 execute src;
 src:=pg_get_functiondef('gewerkora_erp.commission_plan_write(uuid,jsonb)'::regprocedure);
 src:=replace(src,'gross:=(actual*119+50)/100;', 'gross:=(actual*(100+gewerkora_erp.rate190())+50)/100;');
 src:=replace(src,'(oldp.gross_cents*100+59)/119=actual','(oldp.gross_cents*100+(100+gewerkora_erp.rate190())/2)/(100+gewerkora_erp.rate190())=actual');
 if src not like '%rate190%rate190%' then raise exception 'Unexpected commission plan';end if;
 execute src;
 src:=pg_get_functiondef('gewerkora_erp.finance100(uuid,text,bigint,integer,jsonb)'::regprocedure);
 src:=replace(src,$x$if op='submit' then$x$,$x$if op='submit' then
 declare m jsonb:=gewerkora_erp.context190(j); u jsonb:=m->'company'; side text:=z->>'recipient190';
 begin
 select data into u from gewerkora_erp.master190 where owner_id=auth.uid() and kind='company' and coalesce(nullif(data->>'valid','')::date,(z->>'date')::date)<=(z->>'date')::date order by rev desc limit 1;
 if coalesce(side,'') not in ('buyer','supplier','custom') or nullif(trim(z->>'taxId'),'') is null or coalesce(u->>'regime','')='' or
 (nullif(u->>'valid','')::date > (z->>'date')::date) or
 (side<>'custom' and nullif(z->>'number190','') is distinct from (m->side->>'code')) or
 (side='custom' and nullif(z->>'number190','') is not null) or
 (u->>'regime'='small' and (exists(select from jsonb_array_elements(z->'lines') l where l->>'tax'<>'0') or z->>'notice190' is distinct from 'Steuerbefreiung für Kleinunternehmer gemäß § 19 UStG.')) or
 (exists(select from jsonb_array_elements(z->'lines') l where l->>'tax'='0') and nullif(trim(z->>'notice190'),'') is null)
 then raise exception 'R190 check';end if;
 end;$x$);
 if src not like '%R190 check%' then raise exception 'Unexpected ledger';end if;
 execute src;
end $patch$;
notify pgrst,'reload schema';
