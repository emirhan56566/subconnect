-- Test-only workflows. No provider, payment initiation or binding award.
create table gewerkora_erp.audit220(
 id bigint generated always as identity primary key, actor uuid not null, section text not null,
 ref text not null, action text not null, payload jsonb not null, created timestamptz not null default now());
create unique index once220 on gewerkora_erp.audit220(actor,section,ref) where action in ('reconcile','receive');
create index timeline220 on gewerkora_erp.audit220(actor,section,id desc);
alter table gewerkora_erp.audit220 enable row level security;
revoke all on gewerkora_erp.audit220 from public,anon,authenticated,service_role;

create function public.gw_desk220(op text,p jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare a uuid:=auth.uid(); today date:=(now() at time zone 'Europe/Berlin')::date;
 k text:=p->>'section'; r text:=trim(p->>'ref'); note text:=trim(p->>'note');
 z jsonb; x jsonb; amount bigint; total bigint:=0; last_id bigint; previous text;
 b gewerkora_erp.bills100%rowtype; l gewerkora_erp.lots55%rowtype; i gewerkora_erp.invites55%rowtype;
begin
 if a is null or not exists(select from gewerkora_v2.owner_identity where user_id=a)
 or not exists(select from gewerkora_v2.settings where singleton and staging_enabled)
 or not exists(select from gewerkora_billing.issuer_profile where singleton and not issuance_enabled)
 then raise exception 'Owner staging only';end if;
 perform gewerkora_admin_security.require_lease();
 if coalesce(k,'') not in ('mail','finance','tender') or jsonb_typeof(p) is distinct from 'object' or octet_length(p::text)>900000 then raise exception 'Invalid input';end if;
 if k='mail' and op in ('suggest','incoming') then
 if coalesce(length(trim(p->>'address')),0) not between 5 and 254 or coalesce(length(trim(p->>'subject')),0) not between 2 and 200 then raise exception 'Invalid message';end if;
 with contacts as (
 select job_id from gewerkora_v2.request_contacts where lower(trim(contact_email))=lower(trim(p->>'address'))
 union select linkrow.job from gewerkora_erp.links190 linkrow join lateral (select data from gewerkora_erp.master190 m where m.owner_id=a and m.code=linkrow.code order by rev desc limit 1) m on true
 where linkrow.owner_id=a and lower(trim(m.data->>'email'))=lower(trim(p->>'address'))
 ), codes as (
 select distinct job_id from gewerkora_erp.case_numbers where upper(code)=any(regexp_split_to_array(upper(p->>'subject'),'[^A-Z0-9-]+'))
 ), hits as (
 select j.id,gewerkora_erp.case_number_info(j.id) numbers,j.title,c.job_id is not null sender,n.job_id is not null exact
 from gewerkora_v2.jobs j left join contacts c on c.job_id=j.id left join codes n on n.job_id=j.id
 where (n.job_id is not null or c.job_id is not null) and j.kind in ('request','direct','sos')
 and not gewerkora_erp.is_pilot_case(j.id) and not exists(select from gewerkora_erp.case_list_disposition where job_id=j.id and state<>'active')
 order by exact desc,sender desc,j.id limit 21)
 select coalesce(jsonb_agg(hits),'[]') into z from hits;
 if op='suggest' then return jsonb_build_object('test',true,'matches',z);end if;
 if p->>'confirm' is distinct from 'yes' or not exists(select from jsonb_array_elements(z) h where h->>'id'=p->>'job' and (h->>'sender')::boolean
 and ((h->>'exact')::boolean or not exists(select from jsonb_array_elements(z) y where (y->>'exact')::boolean)))
 then raise exception 'Conflict220';end if;
 return public.gw_post29((p->>'job')::uuid,'in',jsonb_build_object('address',p->>'address','body',p->>'body','subject',p->>'subject',
 'due',p->>'due','ref',nullif(trim(p->>'ref'),''),'confirmed',true));
 end if;
 if op='read' then
 if k='mail' then
 select coalesce(jsonb_agg(q),'[]') into z from (
 select m.id,m.job,m.kind,m.subject,m.address,m.created,m.parent,m.attachment,m.task,c.due_on,c.done_at,
 h.state,h.id rev,gewerkora_erp.case_number_info(m.job) numbers
 from gewerkora_erp.post29 m join gewerkora_v2.jobs j on j.id=m.job
 join lateral(select state,id from gewerkora_erp.trail29 where msg=m.id order by id desc limit 1) h on true
 left join gewerkora_v2.case_tasks c on c.id=m.task
 where j.kind in ('request','direct','sos') and not gewerkora_erp.is_pilot_case(m.job)
 and not exists(select from gewerkora_erp.case_list_disposition where job_id=m.job and state<>'active')
 and (nullif(p->>'query','') is null or position(lower(p->>'query') in lower(concat_ws(' ',m.subject,m.address,m.body,gewerkora_erp.case_number_info(m.job)::text)))>0)
 order by m.created desc,m.id limit 201 offset least(100000,greatest(0,(p->>'offset')::int))) q;
 elsif k='tender' then
 select coalesce(jsonb_agg(q),'[]') into z from (
 select t.id,t.title,t.deadline,t.lines,t.trade,t.region,t.job,
 (select coalesce(jsonb_agg(jsonb_build_object('partner',v.partner,'name',m.name,'state',v.state,'valid',v.valid,'total',v.total,'prices',v.prices,'seen',v.seen) order by v.total,m.name),'[]')
 from gewerkora_erp.invites55 v join gewerkora_erp.partner_master m on m.id=v.partner where v.lot=t.id) bids,
 (select jsonb_agg(jsonb_build_object('id',e.id,'action',e.action,'data',e.payload,'at',e.created) order by e.id desc) from gewerkora_erp.audit220 e where e.section=k and e.actor=a and e.ref=t.id::text) trail
 from gewerkora_erp.lots55 t where t.actor=a and t.cancelled is null order by t.created desc limit 200) q;
 else
 select coalesce(jsonb_agg(q),'[]') into z from (select id,job,rev,num,state,gross,credit,paid,due,dispute,finished is not null locked,
 doc->>'customer' customer,doc->>'date' issued from gewerkora_erp.bills100 where actor=a and num is not null order by id desc) q;
 end if;
 return jsonb_build_object('test',true,'today',today,'rows',z,'events',case when k='finance' then
 (select coalesce(jsonb_agg(q),'[]') from (select id,ref,action,payload-'xml' data,created from gewerkora_erp.audit220 where actor=a and section=k order by id desc limit 500)q) end);
 end if;
 if op='original' and k='finance' then
 select payload->>'xml' into strict r from gewerkora_erp.audit220 where actor=a and section=k and id=(p->>'id')::bigint and action='receive';
 return jsonb_build_object('test',true,'xml',r);
 end if;
 if p->>'confirm' is distinct from 'yes' or coalesce(length(r),0) not between 1 and 200 then raise exception 'Confirmation missing';end if;
 perform pg_advisory_xact_lock(hashtextextended(a::text,220));
 if k='finance' and op='reconcile' then
 if exists(select from gewerkora_erp.audit220 where actor=a and section=k and ref=r and action=op) then raise exception 'Duplicate220';end if;
 if coalesce(p->>'amount','') !~ '^-?[1-9][0-9]{0,11}$' or jsonb_typeof(p->'items') is distinct from 'array' or jsonb_array_length(p->'items') not between 1 and 40 or
 coalesce(p->>'date','') !~ '^[0-9]{4}-[0-9]{2}-[0-9]{2}$' or (p->>'date')::date>today then raise exception 'Invalid amount or date';end if;
 amount:=(p->>'amount')::bigint;
 if exists(select from jsonb_array_elements(p->'items') v group by v->>'bill' having count(*)>1) then raise exception 'Duplicate bill';end if;
 for x in select value from jsonb_array_elements(p->'items') order by value->>'bill' loop
 select * into strict b from gewerkora_erp.bills100 where id=(x->>'bill')::bigint and actor=a for update;
 if b.finished is not null or b.dispute or b.rev is distinct from (x->>'rev')::int or b.num is distinct from x->>'num' or b.num is null
 or coalesce(x->>'cents','') !~ '^[1-9][0-9]{0,8}$' or
 (amount>0 and (b.state<>'sent' or b.gross-b.credit-b.paid<(x->>'cents')::bigint)) or
 (amount<0 and (b.state not in ('sent','cancelled') or b.paid<(x->>'cents')::bigint)) then raise exception 'Conflict220';end if;
 total:=total+(x->>'cents')::bigint;
 perform gewerkora_erp.finance100(b.job,case when amount>0 then 'pay' else 'refund' end,b.id,b.rev,
 jsonb_build_object('confirm','yes','amount',x->>'cents','reason','Testabgleich '||r,'transaction220',r));
 end loop;
 if total<>abs(amount) then raise exception 'Mismatch220';end if;
 z:=jsonb_build_object('amount',amount,'date',p->>'date','items',p->'items');
 elsif k='finance' and op='receive' then
 if coalesce(p->>'format','') not in ('Invoice','CreditNote','CrossIndustryInvoice') or coalesce(length(p->>'xml'),0) not between 30 and 600000
 or (p->>'xml') ~* '<!(DOCTYPE|ENTITY)' or nullif(trim(p->>'seller'),'') is null or nullif(trim(p->>'number'),'') is null
 or coalesce(p->>'cents','') !~ '^-?[0-9]{1,12}$' then raise exception 'Invalid XML';end if;
 r:=lower(trim(p->>'seller'))||'|'||lower(trim(p->>'number'));
 z:=p-'confirm'-'section';
 elsif k='finance' and op in ('reviewed','rejected') then
 if not exists(select from gewerkora_erp.audit220 where section=k and actor=a and action='receive' and ref=r)
 or exists(select from gewerkora_erp.audit220 where section=k and actor=a and action in ('reviewed','rejected') and ref=r)
 or coalesce(length(note),0) not between 4 and 500 then raise exception 'Conflict220';end if;
 z:=jsonb_build_object('note',note);
 elsif k='tender' and op in ('question','negotiate','shortlist','recommend','withdraw','reminder') then
 select * into strict l from gewerkora_erp.lots55 where actor=a and id=r::uuid and cancelled is null for update;
 r:=l.id::text;
 select * into strict i from gewerkora_erp.invites55 where lot=l.id and partner=(p->>'partner')::uuid for update;
 select id,action into last_id,previous from gewerkora_erp.audit220 where section=k and actor=a and ref=r order by id desc limit 1;
 if coalesce(last_id,0) is distinct from (p->>'rev')::bigint or coalesce(length(note),0) not between 4 and 500
 or (op='withdraw') is distinct from coalesce(previous='recommend',false)
 or (op='withdraw' and (select payload->>'partner' from gewerkora_erp.audit220 where id=last_id) is distinct from i.partner::text)
 or (op='reminder' and (i.state<>'Offen' or l.deadline<today))
 or (op in ('shortlist','recommend','negotiate') and (i.state<>'Angebot' or i.valid is null or i.valid<today or coalesce(i.total,0)<=0 or jsonb_array_length(i.prices) is distinct from jsonb_array_length(l.lines)))
 or (op='negotiate' and coalesce(p->>'target','') !~ '^[1-9][0-9]{0,11}$')
 or (op='recommend' and not exists(select from gewerkora_erp.audit220 where actor=a and section=k and ref=r and action='shortlist' and payload->>'partner'=i.partner::text))
 then raise exception 'Conflict220';end if;
 z:=jsonb_build_object('partner',i.partner,'note',note,'target',case when op='negotiate' then (p->>'target')::bigint end,'total',i.total,'valid',i.valid);
 else raise exception 'Unknown operation';end if;
 insert into gewerkora_erp.audit220(actor,section,ref,action,payload) values(a,k,r,op,z);
 return jsonb_build_object('test',true,'saved',true);
exception when unique_violation then raise exception 'Duplicate220';
end $$;
revoke all on function public.gw_desk220(text,jsonb) from public,anon,service_role;
grant execute on function public.gw_desk220(text,jsonb) to authenticated;
notify pgrst,'reload schema';
