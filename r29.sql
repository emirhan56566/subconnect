create table gewerkora_erp.post29(
 id uuid primary key default gen_random_uuid(),job uuid not null references gewerkora_v2.jobs(id) on delete cascade,
 parent uuid references gewerkora_erp.post29(id),kind text not null check(kind in('in','out')),
 address text not null,subject text not null,body text not null,ref text unique,
 actor uuid not null,created timestamptz not null default now(),task uuid, attachment uuid references gewerkora_erp.case_file_archive(id));
create index post29_job on gewerkora_erp.post29(job,created desc);
create table gewerkora_erp.trail29(
 id bigint generated always as identity primary key,msg uuid not null references gewerkora_erp.post29(id) on delete cascade,
 state text not null,note text not null,actor uuid not null,created timestamptz not null default now());
create index trail29_msg on gewerkora_erp.trail29(msg,id desc);
alter table gewerkora_erp.post29 enable row level security;
alter table gewerkora_erp.trail29 enable row level security;
revoke all on gewerkora_erp.post29,gewerkora_erp.trail29 from public,anon,authenticated;
create function public.gw_post29(p_job uuid,p_op text,p_data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path=pg_catalog,gewerkora_erp as $$
declare a uuid:=auth.uid();j uuid:=p_job;d jsonb:=p_data;own boolean:=exists(select from gewerkora_v2.owner_identity where user_id=a);
 m post29; t trail29; fid uuid:=(d->>'file')::uuid;mid uuid:=(d->>'id')::uuid;pid uuid:=(d->>'parent')::uuid;
 adr text:=lower(trim(d->>'address'));sub text:=trim(d->>'subject');body29 text:=trim(d->>'body');st text:=d->>'state';
 note text:=trim(d->>'note');due date:=nullif(d->>'due','')::date;tid uuid;res jsonb;ref29 text:=nullif(trim(d->>'ref'),'');match29 uuid[];
begin
 if a is null or not exists(select from gewerkora_v2.settings where singleton and staging_enabled) or coalesce(length(d::text),0)>2920000 then raise exception 'Testzugang erforderlich';end if;
 if own then
 perform gewerkora_admin_security.require_lease();
 if p_op='provider' then perform gewerkora_admin_security.require_fresh();return 'true'::jsonb;end if;
 if p_op='match' then
 select array_agg(distinct job_id) into match29 from case_numbers where position(code in upper(sub))>0;
 if match29 is null then select array_agg(distinct job_id) into match29 from gewerkora_v2.request_contacts where lower(contact_email)=adr;end if;
 return jsonb_build_object('count',coalesce(cardinality(match29),0),'job',case when cardinality(match29)=1 and not is_pilot_case(match29[1]) then match29[1] end);
 end if;
 else
 perform 1 from team26 where uid=a and cfg->>'mail29'='true' for share;
 if not found or access26(a,j,1,1) is distinct from 'direct' or access26(a,j,3,1) is distinct from 'direct' then raise exception 'Postzugriff fehlt';end if;
 end if;
 perform 1 from gewerkora_v2.jobs where id=j and kind in ('request','direct','sos') for update;
 if not found or is_pilot_case(j) or exists(select from case_list_disposition where job_id=j and state<>'active') then raise exception 'Nur aktive Testakten';end if;
 if p_op='list' then
 return jsonb_build_object('owner',own,'numbers',case_number_info(j),
 'messages',(select coalesce(jsonb_agg(z order by z.created desc),'[]') from (
 select p.*,c.done_at,(select jsonb_agg(to_jsonb(h) order by h.id desc) from trail29 h where h.msg=p.id) history
 from post29 p left join gewerkora_v2.case_tasks c on c.id=p.task where p.job=j order by p.created desc limit 100) z),
 'files',(select coalesce(jsonb_agg(z order by z.created_at desc),'[]') from (select f.id,f.filename,f.mime,f.created_at,f.sha256,octet_length(f.bytes) size,f.source_note,
 coalesce(ev.id,0)::text rev,coalesce(ev.kind,'open') state,ev.note
 from case_file_archive f left join lateral(select ev1.id,ev1.kind,ev1.note from case_file_events ev1 where ev1.file_id=f.id order by ev1.id desc limit 1) ev on true where f.job_id=j and f.category='email_attachment' order by f.created_at desc limit 150) z));
 end if;
 if fid is not null then
 perform 1 from case_file_archive where id=fid and job_id=j and category='email_attachment';
 if not found then raise exception 'Anlage nicht zugeordnet';end if;
 select kind into st from case_file_events where file_id=fid order by id desc limit 1;
 if st='withdrawn' then raise exception 'Anlage zurückgezogen';end if;
 if p_op='download' then
 insert into log26(actor,op,subject_id,job) values(a,'post_download',fid,j);
 return (select jsonb_build_object('name',filename,'mime',mime,'data',encode(bytes,'base64')) from case_file_archive where id=fid);
 end if;
 if p_op='out' and st is distinct from 'reviewed' then raise exception 'Anlage erst prüfen';end if;
 end if;
 if d->>'confirmed' is distinct from 'true' or (process_state(j)->>'closed')::boolean then raise exception 'Bestätigung fehlt oder Akte abgeschlossen';end if;
 if p_op in ('reviewed','rejected','withdrawn') and fid is not null then
 if not own then raise exception 'Dokumentenprüfung durch Inhaber';end if;
 res:=case_file_write_record(j,p_op,d,a);
 elsif p_op in ('in','out','upload') then
 if d ? 'upload' then
 res:=case_file_write_record(j,'upload',(d->'upload')||jsonb_build_object('confirmed',true,'category','email_attachment','candidate',null,'offer',null,'note',coalesce(note,sub)),a);
 fid:=(res->>'file_id')::uuid;
 end if;
 if p_op='upload' then
 if res is null then raise exception 'Datei fehlt';end if;return res;end if;
 if coalesce(adr,'') !~ '^[^[:space:]<>@]+@[^[:space:]<>@]+[.][^[:space:]<>@]+$' or length(adr)>254 or coalesce(length(sub),0) not between 2 and 200 or sub ~ '[[:cntrl:]]' or coalesce(length(body29),0) not between 2 and 30000 or (p_op='in' and coalesce(length(ref29),0) not between 3 and 254) or (p_op='out' and d ? 'upload') then raise exception 'Absender, Referenz, Betreff und Inhalt prüfen';end if;
 if pid is not null and not exists(select from post29 where id=pid and job=j and address=adr) then raise exception 'Antwort gehört zu anderer Nachricht';end if;
 if due is not null then
 if due<(now() at time zone 'Europe/Berlin')::date then raise exception 'Wiedervorlage liegt zurück';end if;
 insert into gewerkora_v2.case_tasks(job_id,created_by,title,due_on) values(j,a,'Post · '||left(sub,95),due) returning id into tid;
 end if;
 insert into post29(job,kind,parent,address,subject,body,ref,actor,task,attachment)
 values(j,p_op,pid,adr,sub,body29,case when p_op='in' then ref29 end,a,tid,fid) returning id into mid;
 insert into trail29(msg,state,note,actor) values(mid,case when p_op='in' then 'Eingang' else 'Entwurf' end,'Testakte',a);
 elsif p_op='state' then
 select * into strict m from post29 where job=j and id=mid for update;
 select * into strict t from trail29 where msg=mid order by id desc limit 1;
 if coalesce(length(note),0) not between 3 and 500 or t.id is distinct from (d->>'rev')::bigint or not coalesce(case t.state
 when 'Eingang' then st in ('Geprüft','Erledigt')
 when 'Geprüft' then st='Erledigt'
 when 'Entwurf' then st in ('Verworfen','Intern geprüft') and (own or st='Verworfen')
 when 'Intern geprüft' then st in ('Testversand','Verworfen')
 when 'Testversand' then st in ('Testzustellung','Testfehler') else false end,false) then raise exception 'Status, Prüfrecht oder Nachweis prüfen';end if;
 if st in ('Intern geprüft','Testversand') and m.attachment is not null and (select kind from case_file_events where file_id=m.attachment order by id desc limit 1) is distinct from 'reviewed' then raise exception 'Anlage nicht freigegeben';end if;
 insert into trail29(msg,state,note,actor) values(mid,st,note,a);
 else raise exception 'Aktion prüfen';end if;
 insert into log26(actor,op,subject_id,job,detail) values(a,'post29',coalesce(mid,fid),j,p_op);
 return jsonb_build_object('id',mid,'task',tid,'file',fid);
exception when unique_violation then raise exception 'Nachricht oder Datei bereits erfasst';
end $$;
revoke all on function public.gw_post29(uuid,text,jsonb) from public,anon;
grant execute on function public.gw_post29(uuid,text,jsonb) to authenticated;
