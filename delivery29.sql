-- A reservation and a final outcome are separate. A timeout never causes an automatic resend.
create table gewerkora_erp.delivery29(
 msg uuid primary key references gewerkora_erp.post29(id) on delete cascade,
 provider uuid unique, state text not null,actor uuid not null,changed timestamptz not null default now());
alter table gewerkora_erp.delivery29 enable row level security;
revoke all on gewerkora_erp.delivery29 from public,anon,authenticated;
create function public.gw_dispatch29(p_id uuid,p_op text,p_actor uuid,p_provider uuid default null,p_state text default null)
returns jsonb language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare m post29;rec delivery29;att jsonb;st text;
begin
 if not exists(select from gewerkora_v2.owner_identity where user_id=p_actor) or not exists(select from gewerkora_v2.settings where staging_enabled and singleton) then raise exception 'Testzugang erforderlich';end if;
 select * into strict m from post29 where id=p_id and kind='out';
 perform 1 from gewerkora_v2.jobs where id=m.job for update;
 if is_pilot_case(m.job) or exists(select from case_list_disposition where job_id=m.job and state<>'active') then raise exception 'Nur aktive Testakten';end if;
 if p_op='reserve' then
 if (process_state(m.job)->>'closed')::boolean or (select state from trail29 where msg=p_id order by id desc limit 1) is distinct from 'Intern geprüft' then raise exception 'Prüfung fehlt';end if;
 if m.attachment is not null then
 perform 1 from case_file_archive where id=m.attachment and job_id=m.job and category='email_attachment' for update;
 if not found or (select kind from case_file_events where file_id=m.attachment order by id desc limit 1) is distinct from 'reviewed' then raise exception 'Dateiprüfung fehlt';end if;
 select jsonb_build_object('filename',filename,'content',replace(encode(bytes,'base64'),chr(10),'')) into strict att from case_file_archive where id=m.attachment;
 end if;
 insert into delivery29(msg,state,actor) values(p_id,'reserviert',p_actor);
 insert into trail29(msg,state,note,actor) values(p_id,'Testpostfach · ausstehend','Zustellung unbestätigt. Kein automatischer Neuversand.',p_actor);
 return jsonb_build_object('subject',m.subject,'body',m.body,'attachment',att);
 end if;
 select * into strict rec from delivery29 where msg=p_id and actor=p_actor for update;
 if p_op='lookup' then return jsonb_build_object('provider',rec.provider);end if;
 if p_op='finish' and rec.provider is null and rec.state='reserviert' and ((p_provider is not null and p_state='accepted') or (p_provider is null and p_state in ('failed','unknown'))) then
 st:=p_state;
 elsif p_op='sync' and rec.provider=p_provider and p_state in ('sent','delivered','delivery_delayed','bounced','complained','failed','suppressed','opened','clicked','canceled','queued') then
 st:=p_state;
 else raise exception 'Status ungültig';end if;
 if st<>rec.state then
 update delivery29 set provider=p_provider,state=st,changed=now() where msg=p_id;
 insert into trail29(msg,state,note,actor) values(p_id,'Testpostfach · '||st,'Resend · nur internes Testpostfach',p_actor);
 end if;
 return jsonb_build_object('status',st);
end $$;
revoke all on function public.gw_dispatch29(uuid,text,uuid,uuid,text) from public,anon,authenticated;
grant execute on function public.gw_dispatch29(uuid,text,uuid,uuid,text) to service_role;
