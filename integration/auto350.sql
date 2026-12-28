-- R281–350. Only local workflow items and internal case tasks. No transport.
create table gewerkora_erp.switch350(
 singleton boolean primary key default true check(singleton), stopped boolean not null default false,
 rev int not null default 1, last_tick timestamptz, reason text);
insert into gewerkora_erp.switch350 default values;

create table gewerkora_erp.templates350(
 trigger_key text primary key, area text not null, title text not null,
 condition_text text not null, delay_h int not null, effect text not null, message text not null, onboard boolean not null);
insert into gewerkora_erp.templates350 values
('intake','Anfragen','Anfrage prüfen','Neue Anfrage ohne Bearbeitungsstand',0,'review','{Fall} prüfen. Kontaktdaten, Gewerk, Ort und Zuständigkeit abgleichen.',true),
('duplicate','Anfragen','Mögliche Dublette','Gleiche E-Mail oder Telefonnummer in einer zweiten Akte',0,'notice','Kontaktdaten in {Fall} abgleichen. Keine automatische Zusammenführung.',true),
('missing','Anfragen','Kontaktdaten ergänzen','Name oder erreichbarer Kontakt fehlt',0,'review','Für {Fall} fehlen Kontaktdaten. Angaben in der Akte prüfen.',true),
('sos','Anfragen','SOS priorisieren','Aktive dringende Anfrage',0,'notice','{Fall} hat Priorität. Verfügbarkeit und Rückruf prüfen.',false),
('idle','Prozess','Stillstand erkennen','Keine neue Bearbeitung der aktiven Akte',72,'notice','Bei {Fall} den nächsten Schritt und die Zuständigkeit klären.',true),
('follow','Aufgaben','Wiedervorlage fällig','Wiedervorlage erreicht oder überschritten',0,'notice','{Fall} heute nachfassen und Ergebnis dokumentieren.',false),
('late','Aufgaben','Überfällige Aufgabe','Offene Aufgabe nach ihrem Fälligkeitstag',0,'notice','{Objekt} in {Fall} bearbeiten oder Termin neu abstimmen.',true),
('waiting','Prozess','Wartenden Schritt prüfen','Im Prozessleitfaden hinterlegte Frist erreicht',0,'task','{Objekt} in {Fall} nachverfolgen.',false),
('reply','Fachbetriebe','Fachbetrieb nachverfolgen','Dokumentierter Ausgang ohne spätere Antwort oder Angebot',48,'draft','Guten Tag, liegt Ihnen unsere Anfrage zu {Fall} vor? Bitte geben Sie uns eine kurze Rückmeldung zu Ihren Kapazitäten. Vielen Dank.',true),
('certificate','Fachbetriebe','Nachweis erneuern','Zertifikat abgelaufen oder höchstens 14 Tage gültig',0,'notice','Für {Objekt} die Verlängerung des Nachweises prüfen.',true),
('offer','Angebote','Angebote vergleichen','Mindestens zwei gültige Angebote mit gleicher Preisbasis',0,'review','Angebote für {Fall} vergleichen. Leistungsumfang, Termine und Preisbasis prüfen.',true),
('deadline','Ausschreibungen','Abgabefrist prüfen','Offenes Los mit höchstens drei Tagen Restzeit',0,'review','Für {Objekt} fehlende Angebote prüfen und Entscheidung vorbereiten.',true),
('evidence','Dokumente','Abschlussnachweis fehlt','Vermittlungserfolg bestätigt, geprüfter Nachweis fehlt',0,'review','Für {Fall} Leistungsnachweis in der Dokumentenakte erstellen und prüfen.',true),
('document','Dokumente','Dokumentenprüfung','Letzte Dokumentversion ist ein Entwurf',24,'review','{Objekt} auf Vollständigkeit, Parteien und Freigabe prüfen.',false),
('mail','Kommunikation','Antwort vorbereiten','Eingang ohne dokumentierte Antwort',4,'draft','Guten Tag, vielen Dank für Ihre Nachricht zu {Fall}. Wir prüfen Ihr Anliegen und melden uns mit dem weiteren Vorgehen.',true),
('invoice','Finanzen','Provisionsrechnung vorbereiten','Erfolg bestätigt, Vergütung vorhanden, Rechnung fehlt',0,'review','{Fall} für die Rechnungsstellung prüfen. Gebührenschuldner, Stammdaten und Leistungszeitraum kontrollieren.',true),
('approval','Finanzen','Rechnungsfreigabe offen','Rechnung zur Prüfung eingereicht',24,'notice','{Objekt} in der Finanzverwaltung prüfen.',true),
('failed','Finanzen','Versandproblem','Simulierter Rechnungsversand fehlgeschlagen',0,'notice','Bei {Objekt} Empfänger und E-Mail prüfen. Versand separat vormerken.',true),
('dunning','Finanzen','Mahnung vorbereiten','Nächste Mahnfrist einer unstrittigen Rechnung erreicht',0,'draft','Guten Tag, zu {Objekt} ist in unserer Übersicht noch ein Betrag offen. Bitte prüfen Sie den Zahlungseingang. Falls Sie bereits gezahlt haben, geben Sie uns kurz Bescheid.',true),
('refund','Finanzen','Guthaben prüfen','Überzahlung oder Erstattung nach Storno offen',0,'review','Guthaben für {Objekt} abgleichen. Eine Auszahlung erfolgt hier nicht.',true),
('settled','Finanzen','Abschluss vorbereiten','Zahlung abgeglichen und Finanzvorgang abgeschlossen',0,'review','Bei {Fall} alle Aufgaben und den Abschlussbericht vor dem Schließen prüfen.',true),
('budget','Marketing','Werbebudget prüfen','Mindestens 80 Prozent des gespeicherten Planbudgets verbraucht',0,'notice','Budget und Anzeigenkosten prüfen. Es werden keine Ausgaben ausgelöst.',true),
('marketing','Marketing','Werbekanäle auswerten','Wöchentliche Momentaufnahme des gespeicherten Marketingplans',0,'report','Auswertung der Werbekanäle aus dem aktuellen Marketingplan.',true),
('daily','Geschäftsführung','Tagesbericht','Täglich ab 07 Uhr für den vorigen Kalendertag',0,'report','Tagesbericht mit Anfragen, Aufgaben und simuliertem Geldfluss.',true),
('weekly','Geschäftsführung','Wochenbericht','Montags ab 07 Uhr für die Vorwoche',0,'report','Wochenbericht mit Anfragen, Aufgaben und simuliertem Geldfluss.',true);

create table gewerkora_erp.rules350(
 id bigint generated always as identity primary key, trigger_key text not null references gewerkora_erp.templates350,
 title text not null check(length(btrim(title)) between 3 and 90), enabled boolean not null default false, rev int not null default 1,
 scope text not null default 'all' check(scope in ('all','inquiry','order','sos')),
 effect text not null check(effect in ('notice','review','draft','task','report')),
 delay_h integer not null check(delay_h between 0 and 2160), due_days int not null default 0 check(due_days between 0 and 90),
 escalate_h int not null default 48 check(escalate_h between 0 and 2160),
 priority text not null default 'normal' check(priority in ('normal','high','urgent')),
 message text not null check(length(btrim(message)) between 3 and 1000), max_day int not null default 12 check(max_day between 1 and 50),
 updated timestamptz not null default now());
insert into gewerkora_erp.rules350(trigger_key,title,enabled,effect,delay_h,message,priority,escalate_h)
 select trigger_key,title,onboard,effect,delay_h,message,
 case when trigger_key in ('sos','refund','failed') then 'urgent' when trigger_key in ('late','idle','dunning') then 'high' else 'normal' end,
 case when effect='report' then 0 else 48 end from gewerkora_erp.templates350 order by trigger_key;

create table gewerkora_erp.inbox350(
 id bigint generated always as identity primary key, rule_id bigint not null references gewerkora_erp.rules350,
 rule_rev int not null, trigger_key text not null, entity text not null, job uuid,
 effect text not null, title text not null, note text not null, info jsonb not null,
 priority text not null, due_on date not null, task uuid, state text not null default 'open'
 check(state in ('open','approved','dismissed','resolved','error')),
 rev int not null default 1, created timestamptz not null default now(), escalated timestamptz,
 unique(rule_id,entity));
create index inbox350_open on gewerkora_erp.inbox350(state,rule_id,id desc);
create index inbox350_task on gewerkora_erp.inbox350(task) where task is not null;
create table gewerkora_erp.audit350(
 id bigint generated always as identity primary key, at timestamptz not null default now(),
 actor uuid, op text not null, rule_id bigint, item bigint, data jsonb not null default '{}');
create index audit350_recent on gewerkora_erp.audit350(at desc);
do $acl$
declare rel text;
begin
 foreach rel in array array['switch350','templates350','rules350','inbox350','audit350'] loop
  execute format('alter table gewerkora_erp.%I enable row level security',rel);
  execute format('revoke all on gewerkora_erp.%I from public,anon,authenticated,service_role',rel);
 end loop;
end $acl$;
revoke all on sequence gewerkora_erp.rules350_id_seq,gewerkora_erp.inbox350_id_seq,gewerkora_erp.audit350_id_seq from public,anon,authenticated,service_role;

create function gewerkora_erp.owner350() returns uuid language sql stable set search_path=pg_catalog as $$
 select o.user_id from gewerkora_v2.owner_identity o join auth.users u on u.id=o.user_id
 where o.singleton and u.email_confirmed_at is not null and u.deleted_at is null and not coalesce(u.is_anonymous,false)
 and (u.banned_until is null or u.banned_until<=now())
 and exists(select from gewerkora_v2.settings where singleton and staging_enabled)
 and exists(select from gewerkora_billing.compliance_profile where singleton and not legal_release_enabled)
 and exists(select from gewerkora_billing.issuer_profile where singleton and not issuance_enabled)
$$;

-- Marketing uses the existing plan. One case counts at most once per ad.
create function gewerkora_erp.ads350() returns jsonb language sql stable set search_path=pg_catalog as $$
with m as (select snapshot s,rev,saved_at from gewerkora_erp.marketing_versions order by rev desc limit 1),
costs as (select x->>'ad' ad,sum(case when x->>'amount' ~ '^[0-9]{1,9}([.][0-9]{1,2})?$' then round((x->>'amount')::numeric*100) else 0 end) cents from m,
 lateral jsonb_array_elements(case when jsonb_typeof(s->'costs')='array' then s->'costs' else '[]' end) x group by 1),
leads as (select ad::text ad,job::text j from gewerkora_erp.marketing_sources
 union select x->>'ad',coalesce(nullif(x->>'job',''),x->>'id') from m,
 lateral jsonb_array_elements(case when jsonb_typeof(s->'leads')='array' then s->'leads' else '[]' end) x),
ads as (select a->>'id' ad,coalesce(c->>'name',a->>'name','Ohne Kanal') channel from m
 cross join lateral jsonb_array_elements(case when jsonb_typeof(s->'ads')='array' then s->'ads' else '[]' end) a
 left join lateral jsonb_array_elements(case when jsonb_typeof(s->'channels')='array' then s->'channels' else '[]' end) c on c->>'id'=a->>'channel'),
stats as (select coalesce(ads.channel,'Ohne Zuordnung') channel,sum(coalesce(cents,0)) cents,sum(coalesce(n,0)) n from costs full join (select ad,count(distinct j) n from leads group by 1) l using(ad) left join ads using(ad) group by 1)
select jsonb_build_object('rev',rev,'saved',saved_at,'budget',case when s#>>'{config,0,budget}' ~ '^[0-9]{1,9}([.][0-9]{1,2})?$' then round((s#>>'{config,0,budget}')::numeric*100) end,
 'spent',coalesce((select sum(cents) from costs),0),'channels',coalesce((select jsonb_agg(jsonb_build_object('channel',channel,'spent',cents,'leads',n,'cpl',round(cents/nullif(n,0))) order by cents desc) from stats),'[]')) from m
$$;

create function gewerkora_erp.signals350(a uuid) returns table(trigger_key text,entity text,job uuid,scope text,since_at timestamptz,info jsonb)
language sql stable set search_path=pg_catalog as $$
with clock350 as (select (now() at time zone 'Europe/Berlin')::date d),
cases as materialized (
 select j.id,j.kind,j.created_at,coalesce(w.stage,'new') stage,w.followup_on,w.priority,
 coalesce(q.n,left(j.title,96),'Akte') label,case when j.kind='sos' then 'sos' when q.ord then 'order' else 'inquiry' end sc,
 greatest(j.created_at,w.updated_at,
 (select max(e.created_at) from gewerkora_erp.process_events e where e.job_id=j.id),
 (select max(e.created_at) from gewerkora_erp.candidate_case_events e where e.job_id=j.id and e.kind<>'read'),
 (select max(e.created_at) from gewerkora_erp.order_doc_versions e where e.job_id=j.id),
 (select max(e.recorded_at) from gewerkora_erp.case_entries e where e.job_id=j.id),
 (select max(e.created) from gewerkora_erp.post29 e where e.job=j.id),
 (select max(e.updated) from gewerkora_erp.bills100 e where e.job=j.id and e.actor=a),
 (select max(e.done_at) from gewerkora_v2.case_tasks e where e.job_id=j.id)) recent,
 (select m.display_name from gewerkora_erp.assign26 x join gewerkora_v2.staff_members m on x.person=m.user_id and m.active where x.job=j.id order by x.phase desc limit 1) responsible
 from gewerkora_v2.jobs j left join gewerkora_v2.case_work w on w.job_id=j.id
 left join lateral (select coalesce(max(n.code) filter(where kind='order'),max(n.code)) n,bool_or(n.kind='order') ord from gewerkora_erp.case_numbers n where n.job_id=j.id)q on true
 where j.kind in ('request','sos','direct') and j.status in ('pending','open','selection','approved','contracted','paid','disputed')
 and coalesce(w.stage,'new')<>'done' and not gewerkora_erp.is_pilot_case(j.id)
 and not exists(select from gewerkora_erp.case_list_disposition x where x.job_id=j.id and x.state<>'active')
 and not exists(select from gewerkora_erp.bills100 b where b.actor=a and b.job=j.id and b.finished is not null and b.state='sent')
),contact as (
 select c.id j, nullif(trim(r.contact_name),'') nm,nullif(lower(trim(r.contact_email)),'') em,
 nullif(regexp_replace(r.contact_phone,'[^0-9]','','g'),'') tel from cases c left join gewerkora_v2.request_contacts r on r.job_id=c.id
),steps as (
 select distinct on(e.job_id,e.step_key) e.* from gewerkora_erp.process_events e join cases c on c.id=e.job_id order by e.job_id,e.step_key,e.id desc
), docs as (
 select distinct on(v.document_id) v.* from gewerkora_erp.order_doc_versions v join cases c on c.id=v.job_id order by v.document_id,v.id desc
), partner as (
 select distinct on(e.candidate_id) e.* from gewerkora_erp.candidate_case_events e join cases c on c.id=e.job_id
 where e.kind in ('outgoing','incoming','phone') or (e.kind='status' and e.payload->>'status' in ('declined','reply','questions','announced'))
 order by e.candidate_id,e.id desc
), bills as (
 select b.* from gewerkora_erp.bills100 b where b.actor=a and b.state not in ('discarded','draft','rejected') and b.finished is null
), events(k,key350,j,ts,obj,more) as (
 select 'intake',id::text,id,created_at,'Anfrage','{}'::jsonb from cases where sc<>'order' and stage='new'
 union all select 'sos',id::text,id,created_at,'Dringend','{}' from cases where kind='sos' or priority='urgent'
 union all select 'missing',j::text,j,c.created_at,'Kontakt','{}' from contact x join cases c on c.id=x.j where nm is null or (em is null and tel is null)
 union all select 'duplicate',x.j::text,x.j,c.created_at,'Kontakt','{}' from contact x join cases c on c.id=x.j where exists(
   select from gewerkora_v2.request_contacts r where r.job_id<>x.j and
   (x.em=lower(trim(r.contact_email)) or (length(x.tel)>=7 and x.tel=regexp_replace(r.contact_phone,'[^0-9]','','g'))))
 union all select 'idle',id||'/'||extract(epoch from recent),id,recent,'Bearbeitung','{}' from cases
 union all select 'follow',id||'/'||followup_on,id,followup_on::timestamp at time zone 'Europe/Berlin','Wiedervorlage','{}' from cases,clock350 where followup_on<=d
 union all select 'late',t.id||'/'||t.due_on,t.job_id,(t.due_on+1)::timestamp at time zone 'Europe/Berlin',t.title,'{}'
 from gewerkora_v2.case_tasks t,clock350 where t.done_at is null and t.due_on<d and not exists(select from gewerkora_erp.inbox350 i where i.task=t.id)
 union all select 'waiting',s.id::text,s.job_id,s.due_on::timestamp at time zone 'Europe/Berlin',s.step_key,'{}' from steps s,clock350 where s.action='waiting' and s.due_on<=d
 union all select 'reply',e.id::text,e.job_id,e.created_at,f.name,jsonb_build_object('linked',e.payload->>'task_id','partner',e.candidate_id)
 from partner e join gewerkora_v2.case_candidates f on f.id=e.candidate_id and f.job_id=e.job_id
 where e.kind='outgoing' and f.status<>'declined'
 and not exists(select from gewerkora_v2.case_tasks t where t.id::text=e.payload->>'task_id' and t.job_id=e.job_id and t.done_at is not null) and not exists(select from gewerkora_erp.received_offers o where o.candidate_id=f.id and o.created_at>=e.created_at)
 union all select 'offer',o.job_id||'/'||o.basis||'/'||count(*)||'/'||extract(epoch from max(o.created_at))||'/'||sum(o.amount_cents),o.job_id,max(o.created_at),o.basis,
 jsonb_build_object('count',count(*),'min',min(amount_cents),'max',max(amount_cents),'spread',max(amount_cents)-min(amount_cents))
 from gewerkora_erp.received_offers o,clock350 where o.valid_until>=d or o.valid_until is null group by o.job_id,o.basis having count(distinct o.candidate_id)>=2
 union all select 'deadline',l.id||'/'||l.deadline,l.job,(l.deadline-3)::timestamp at time zone 'Europe/Berlin',l.title,jsonb_build_object('deadline',l.deadline,'pending',(select count(*) from gewerkora_erp.invites55 i where i.lot=l.id and i.answered is null))
 from gewerkora_erp.lots55 l,clock350 where l.actor=a and l.cancelled is null and l.deadline between d and d+3
 union all select 'evidence',s.id::text,s.job_id,s.created_at,'Abschlussnachweis','{}' from steps s where step_key='success' and s.action='confirm'
 and not exists(select from docs v where v.job_id=s.job_id and v.kind in ('service_evidence','mediation_evidence') and v.state='reviewed')
 union all select 'document',v.id::text,v.job_id,v.created_at,v.title,jsonb_build_object('document',v.document_id) from docs v where v.state='draft'
 union all select 'mail',m.id::text,m.job,m.created,left(m.subject,120),jsonb_build_object('message',m.id)
 from gewerkora_erp.post29 m where m.kind='in' and coalesce((select t.state from gewerkora_erp.trail29 t where t.msg=m.id order by t.id desc limit 1),'Eingang') in ('Eingang','Geprüft')
 and not exists(select from gewerkora_erp.post29 x where x.parent=m.id and x.kind='out')
 union all select 'invoice',f.id||'/'||s.id,s.job_id,greatest(f.created_at,s.created_at),'Provision',jsonb_build_object('gross',f.gross_cents,'payer',f.payer_side)
 from steps s join lateral(select * from gewerkora_erp.fee_plans p where p.job_id=s.job_id and p.actor_id=a order by id desc limit 1) f on true
 where s.step_key='success' and s.action='confirm' and f.gross_cents>0 and not exists(select from gewerkora_erp.bills100 b where b.actor=a and b.job=s.job_id and b.state<>'discarded')
 and not exists(select from gewerkora_erp.case_invoices b where b.job_id=s.job_id)
 union all select x.k,b.id||'/'||b.rev,b.job,b.updated,coalesce(b.num,'Entwurf '||b.id),jsonb_build_object('bill',b.id,'balance',b.gross-b.credit-b.paid,'due',b.due,'level',b.level)
 from bills b cross join clock350 cross join lateral(values
 ('approval',b.state='review'),('failed',b.state='approved' and b.delivery280='failed'),('refund',b.paid>b.gross-b.credit),
 ('settled',b.state='sent' and b.settled is not null and b.paid=b.gross-b.credit and not b.dispute),
 ('dunning',b.state='sent' and coalesce(b.delivery280,'delivered')='delivered' and not b.dispute and b.paid<b.gross-b.credit and b.level<4
  and b.due+coalesce((gewerkora_erp.rule280(a,'policy')->'days'->>b.level)::int,(array[1,7,14,30])[b.level+1])<=d
  and coalesce(gewerkora_erp.rule280(a,'bill:'||b.id)->>'mode','') not in ('rates','pause')
  and not exists(select from gewerkora_erp.events100 e where e.bill=b.id and e.op='remind' and (e.at at time zone 'Europe/Berlin')::date=d)
  and not exists(select from gewerkora_erp.support_tickets k where k.job_id=b.job and coalesce((select state from gewerkora_erp.support_events where ticket_id=k.id order by id desc limit 1),'open')<>'resolved'))
 ) x(k,ok) where x.ok
), certs as (
 select distinct on(t.master_id,lower(t.payload->>'name')) t.* from gewerkora_erp.partner_master_entries t where t.kind='certificate' order by t.master_id,lower(t.payload->>'name'),id desc
), marketing as materialized(select gewerkora_erp.ads350() v),
periods as (
 select 'daily' k,d-1 start_d,d end_d from clock350
 union all select 'weekly',d-extract(isodow from d)::int-6,d-extract(isodow from d)::int+1 from clock350
)
select e.k,e.key350,e.j,c.sc,e.ts,e.more||jsonb_build_object('label',c.label,'object',left(e.obj,150),'person',c.responsible)
from events e join cases c on c.id=e.j
union all select 'deadline',l.id||'/'||l.deadline,null,'global',(l.deadline-3)::timestamp at time zone 'Europe/Berlin',jsonb_build_object('object',l.title,'deadline',l.deadline)
 from gewerkora_erp.lots55 l,clock350 where l.actor=a and l.job is null and l.cancelled is null and l.deadline between d and d+3
union all select 'certificate',v.id::text,null,'global',((v.payload->>'expires_on')::date-14)::timestamp at time zone 'Europe/Berlin',jsonb_build_object('object',p.name||' · '||(v.payload->>'name'),'expires',v.payload->>'expires_on')
 from certs v join gewerkora_erp.partner_master p on p.id=v.master_id cross join clock350 where nullif(v.payload->>'expires_on','')::date<=d+14
union all select 'budget',v->>'rev',null,'global',(v->>'saved')::timestamptz,v-'channels' from marketing where (v->>'budget')::numeric>0 and (v->>'spent')::numeric>=(v->>'budget')::numeric*0.8
union all select 'marketing',end_d::text,null,'global',(end_d+time '07:00') at time zone 'Europe/Berlin',v from marketing,periods where k='weekly' and (v->>'spent')::numeric>0
union all select k,end_d::text,null,'global',(end_d+time '07:00') at time zone 'Europe/Berlin',
 jsonb_build_object('start',start_d,'end',end_d-1,
 'intakes',(select count(*) from gewerkora_v2.jobs j where j.kind in ('request','sos','direct') and (j.created_at at time zone 'Europe/Berlin')::date>=start_d and (j.created_at at time zone 'Europe/Berlin')::date<end_d and not gewerkora_erp.is_pilot_case(j.id)),
 'tasks',(select count(*) from gewerkora_v2.case_tasks t join cases c on c.id=t.job_id where t.done_at is null),
 'cash',coalesce((select sum((e.payload->>'amount')::bigint*case when e.op='pay' then 1 else -1 end) from gewerkora_erp.events100 e join gewerkora_erp.bills100 b on b.id=e.bill
 where b.actor=a and e.op in ('pay','refund') and coalesce(nullif(e.payload->>'posted280','')::date,(e.at at time zone 'Europe/Berlin')::date)>=start_d and coalesce(nullif(e.payload->>'posted280','')::date,(e.at at time zone 'Europe/Berlin')::date)<end_d),0)) from periods
$$;

create function gewerkora_erp.config350(p jsonb) returns gewerkora_erp.rules350 language plpgsql set search_path=pg_catalog as $$
declare r gewerkora_erp.rules350; t gewerkora_erp.templates350;
begin
 select * into t from gewerkora_erp.templates350 where trigger_key=p->>'trigger_key';
 if not found then raise exception 'R350 config';end if;
 r.id:=(p->>'id')::bigint; r.trigger_key:=t.trigger_key; r.scope:=p->>'scope';r.title:=trim(p->>'title');r.effect:=p->>'effect';r.priority:=p->>'priority';
 r.delay_h:=(p->>'delay_h')::int; r.due_days:=(p->>'due_days')::int; r.escalate_h:=(p->>'escalate_h')::int;r.max_day:=(p->>'max_day')::int;r.message:=trim(p->>'message');
 if not coalesce(length(r.title) between 3 and 90 and r.scope in ('all','inquiry','order','sos') and r.effect in ('notice','review','draft','task','report') and
  r.priority in ('normal','high','urgent') and r.delay_h between 0 and 2160 and r.due_days between 0 and 90 and r.escalate_h between 0 and 2160 and r.max_day between 1 and 50 and length(r.message) between 3 and 1000,false)
 or (t.effect='report')<>(r.effect='report') or (r.effect='report' and (r.delay_h<>0 or r.scope<>'all'))
 or (r.trigger_key in ('deadline','certificate','budget','late') and r.effect='task')
 or (r.trigger_key in ('certificate','budget') and r.scope<>'all') then raise exception 'R350 config';end if;
 return r;
exception when invalid_text_representation or numeric_value_out_of_range then raise exception 'R350 config';
end $$;

create function gewerkora_erp.task350(a uuid, j uuid, k text, linked text, title350 text, day350 date) returns uuid language plpgsql set search_path=pg_catalog as $$
declare tid uuid;
begin
 if j is null then raise exception 'R350 job';end if;
 perform 1 from gewerkora_v2.jobs where id=j for update;
 if not found then raise exception 'R350 job';end if;
 -- Reuse an existing reminder instead of creating a second task.
 select t.id into tid from gewerkora_v2.case_tasks t where t.job_id=j and t.done_at is null and
 (t.id::text=linked or t.title=title350 or exists(select from gewerkora_erp.automation_actions z where z.job_id=j and z.task_id=t.id and z.rule_key=case when k='sos' then 'urgent' else k end)) order by t.created_at limit 1;
 if tid is null then
  insert into gewerkora_v2.case_tasks(job_id,title,due_on,created_by) values(j,title350,day350,a) returning id into tid;
  insert into gewerkora_v2.audit_log(actor,action,entity_id) values(a,'erp.automation.internal350',j);
 end if;
 return tid;
end $$;

create function gewerkora_erp.run350(manual_run boolean) returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare a uuid; dt date:=(now() at time zone 'Europe/Berlin')::date; x record; remaining int; iid bigint; tid uuid; body text;
 n int:=0; failed_count int:=0; closed_count int:=0; raised_count int:=0; result jsonb;
begin
 perform pg_advisory_xact_lock(hashtextextended('gewerkora:workflow350',0));
 a:=gewerkora_erp.owner350();
 if a is null or (select stopped from gewerkora_erp.switch350) is not false then return jsonb_build_object('blocked',true);end if;
 if manual_run and auth.uid() is distinct from a then raise exception 'R350 session';end if;
 begin
  -- Cancel obsolete pending work. No existing case task is marked done by this sweep.
  with active as materialized (select * from gewerkora_erp.signals350(a)),
  expired as (
   update gewerkora_erp.inbox350 i set state='resolved',rev=i.rev+1
   where i.state in ('open','error') and i.effect<>'report' and
   (not exists(select from active s join gewerkora_erp.rules350 r on r.id=i.rule_id
    where s.trigger_key=i.trigger_key and s.entity=i.entity and (r.scope='all' or s.scope=r.scope))
    or exists(select from gewerkora_v2.case_tasks t where i.task=t.id and t.done_at is not null))
   returning i.id,i.rule_id)
  insert into gewerkora_erp.audit350(op,item,rule_id) select 'resolved',id,rule_id from expired;
  get diagnostics closed_count=row_count;
  with raised as (
   update gewerkora_erp.inbox350 i set escalated=now(),rev=i.rev+1
   from gewerkora_erp.rules350 r where r.id=i.rule_id and r.enabled and i.state='open' and i.effect<>'report'
    and i.escalated is null and r.escalate_h>0 and i.created+make_interval(hours=>r.escalate_h)<=now() returning i.id,i.rule_id)
  insert into gewerkora_erp.audit350(op,item,rule_id) select 'escalated',id,rule_id from raised;
  get diagnostics raised_count=row_count;
  select greatest(0,100-count(*))::int into remaining from gewerkora_erp.inbox350 where created>=dt::timestamp at time zone 'Europe/Berlin';
  for x in
   with signals as materialized(select * from gewerkora_erp.signals350(a)),
   ranked as (
    select r.*,s.entity,s.job,s.info,s.since_at,row_number() over(partition by r.id order by s.since_at,s.entity) pos,
     (select count(*) from gewerkora_erp.inbox350 i where i.rule_id=r.id and i.created>=dt::timestamp at time zone 'Europe/Berlin') used
    from gewerkora_erp.rules350 r join signals s on s.trigger_key=r.trigger_key
    where r.enabled and (r.scope='all' or r.scope=s.scope) and s.since_at+make_interval(hours=>r.delay_h)<=now()
    and not exists(select from gewerkora_erp.inbox350 i where i.rule_id=r.id and i.entity=s.entity))
   select * from ranked where pos+used<=max_day order by case priority when 'urgent' then 0 when 'high' then 1 else 2 end,since_at,id,entity limit least(remaining,25)
  loop
   iid:=null;tid:=null;
   body:=replace(replace(x.message,'{Fall}',coalesce(x.info->>'label','Vorgang')),'{Objekt}',coalesce(x.info->>'object',x.title));
   begin
    if x.effect='task' then
     perform 1 from gewerkora_v2.jobs where id=x.job for update;
     if not exists(select from gewerkora_erp.signals350(a) s where s.entity=x.entity and s.trigger_key=x.trigger_key and s.job=x.job and (x.scope='all' or s.scope=x.scope)) then continue;end if;
     select i.task into tid from gewerkora_erp.inbox350 i join gewerkora_v2.case_tasks t on t.id=i.task where i.trigger_key=x.trigger_key and i.entity=x.entity and i.effect='task' limit 1;
     if tid is null then tid:=gewerkora_erp.task350(a,x.job,x.trigger_key,x.info->>'linked',left('[Workflow] '||x.title||' · '||coalesce(x.info->>'object',''),200),dt+x.due_days);end if;
    end if;
    insert into gewerkora_erp.inbox350(rule_id,rule_rev,trigger_key,entity,job,effect,title,note,info,priority,due_on,task)
    values(x.id,x.rev,x.trigger_key,x.entity,x.job,x.effect,x.title,body,x.info,x.priority,dt+x.due_days,tid) returning id into iid;
    insert into gewerkora_erp.audit350(op,item,rule_id,data) values('created',iid,x.id,jsonb_build_object('effect',x.effect,'task',tid,'revision',x.rev));
    n:=n+1;
   exception when others then
    insert into gewerkora_erp.inbox350(rule_id,rule_rev,trigger_key,entity,job,effect,title,note,info,priority,due_on,state)
    values(x.id,x.rev,x.trigger_key,x.entity,x.job,x.effect,x.title,body,x.info,x.priority,dt+x.due_days,'error') on conflict do nothing returning id into iid;
    insert into gewerkora_erp.audit350(op,item,rule_id,data) values('error',iid,x.id,jsonb_build_object('code',sqlstate));
    failed_count:=failed_count+1;
   end;
  end loop;
  result:=jsonb_build_object('created',n,'resolved',closed_count,'escalated',raised_count,'errors',failed_count);
  update gewerkora_erp.switch350 set last_tick=now();
  if manual_run or n+closed_count+raised_count+failed_count>0 then
    insert into gewerkora_erp.audit350(actor,op,data) values(case when manual_run then a end,case when manual_run then 'run' else 'scheduled' end,result);
  end if;
  return result;
 exception when others then
  insert into gewerkora_erp.audit350(op,data) values('engine_error',jsonb_build_object('code',sqlstate));
  return jsonb_build_object('errors',1,'blocked',true);
 end;
end $$;

-- Apply the same emergency stop to the two earlier rule engines and their manual start.
do $legacy$
declare fn regprocedure;src text;oldsrc text;
begin
 foreach fn in array array['gewerkora_erp.automation_tick(text)'::regprocedure,'gewerkora_erp.workflow_auto_tick()'::regprocedure,'gewerkora_erp.workflow_apply(uuid,uuid,bigint,boolean)'::regprocedure] loop
  oldsrc:=pg_get_functiondef(fn);
  src:=regexp_replace(oldsrc,E'\\mbegin\\M', $stop$begin
    perform pg_advisory_xact_lock(hashtextextended('gewerkora:workflow350',0));
    if (select stopped from gewerkora_erp.switch350) is not false then
      $stop$||case when fn='gewerkora_erp.workflow_apply(uuid,uuid,bigint,boolean)'::regprocedure then 'raise exception ''R350 stopped'';' else 'return jsonb_build_object(''blocked'',true,''created'',0);' end||' end if;','i');
  if src=oldsrc then raise exception 'Unexpected legacy rules';end if;
  execute src;
 end loop;
end $legacy$;

create function public.gw_auto350(op text,p jsonb) returns jsonb language plpgsql security definer set search_path=pg_catalog as $$
declare a uuid:=auth.uid(); sw gewerkora_erp.switch350; r gewerkora_erp.rules350; x gewerkora_erp.rules350; i gewerkora_erp.inbox350;
 z jsonb; note350 text; dt date:=(now() at time zone 'Europe/Berlin')::date; rid bigint; used int;
begin
 if a is null or a is distinct from gewerkora_erp.owner350() then raise exception 'R350 session' using errcode='42501';end if;
 perform gewerkora_admin_security.require_lease();
 if op is null or p is null or jsonb_typeof(p)<>'object' or length(p::text)>9000 then raise exception 'R350 config';end if;
 if op not in ('read','preview','archive') then
  if p->>'confirm' is distinct from 'yes' then raise exception 'R350 confirm';end if;
  perform pg_advisory_xact_lock(hashtextextended('gewerkora:workflow350',0));
 end if;
 select * into strict sw from gewerkora_erp.switch350;
 if op='read' then
  return jsonb_build_object('test_only',true,'today',dt,'switch',to_jsonb(sw),
   'scheduler',exists(select from cron.job where jobname='gw-erp-workflows350' and active),
   'legacy',jsonb_build_object('rules',(select count(*) from gewerkora_erp.automation_rules where enabled),'plans',(select count(*) from gewerkora_erp.workflow_auto_settings where enabled)),
   'templates',(select jsonb_agg(to_jsonb(t) order by area,title) from gewerkora_erp.templates350 t),
   'rules',(select jsonb_agg(to_jsonb(t)||jsonb_build_object('runs',(select count(*) from gewerkora_erp.inbox350 m where m.rule_id=t.id),'done_today',(select count(*) from gewerkora_erp.inbox350 m where m.rule_id=t.id and m.created>=dt::timestamp at time zone 'Europe/Berlin')) order by t.id) from gewerkora_erp.rules350 t),
   'items',coalesce((select jsonb_agg(to_jsonb(m)-'entity' order by m.id desc) from gewerkora_erp.inbox350 m where m.state in ('open','error')),'[]'),
   'history',coalesce((select jsonb_agg(to_jsonb(l) order by id desc) from (select * from gewerkora_erp.audit350 order by id desc limit 120)l),'[]'));
 elsif op='archive' then
  return jsonb_build_object('test_only',true,'rows',coalesce((select jsonb_agg(to_jsonb(q)-'entity' order by id desc) from (
   select * from gewerkora_erp.inbox350 where state not in ('open','error') and id<coalesce((p->>'before')::bigint,9223372036854775807) order by id desc limit 80) q),'[]'));
 elsif op='preview' then
  r:=gewerkora_erp.config350(p);
  select count(*) into used from gewerkora_erp.inbox350 m where m.rule_id=r.id and m.created>=dt::timestamp at time zone 'Europe/Berlin';
  with matched as (select s.*,s.since_at+make_interval(hours=>r.delay_h) fire,
    exists(select from gewerkora_erp.inbox350 m where m.rule_id=r.id and m.entity=s.entity) taken
    from gewerkora_erp.signals350(a) s where s.trigger_key=r.trigger_key and (r.scope='all' or s.scope=r.scope)),
   hits as (select *,row_number() over(order by taken,fire,entity) seq from matched)
  select jsonb_build_object('test_only',true,'total',count(*),'ready',count(*) filter(where not taken and fire<=now()),
   'left',greatest(0,r.max_day-used),'rows',coalesce(jsonb_agg(jsonb_build_object('info',info,'when',fire,'used',taken,'ready',fire<=now(),'job',job,
   'note',replace(replace(r.message,'{Fall}',coalesce(info->>'label','Vorgang')),'{Objekt}',coalesce(info->>'object',r.title))) order by seq) filter(where seq<=25),'[]')) into z from hits;
  return z;
 elsif op='stop' or op='resume' then
  if (p->>'rev')::int is distinct from sw.rev or sw.stopped=(op='stop') then raise exception 'R350 conflict';end if;
  note350:=trim(p->>'reason');
  if coalesce(length(note350),0) not between 4 and 300 then raise exception 'R350 reason';end if;
  update gewerkora_erp.switch350 set stopped=op='stop',rev=rev+1,reason=note350;
  insert into gewerkora_erp.audit350(actor,op,data) values(a,op,jsonb_build_object('reason',note350));
 elsif op in ('save','toggle') then
  rid:=(p->>'id')::bigint;
  select * into r from gewerkora_erp.rules350 where id=rid for update;
  if (rid is not null or op='toggle') and (r.id is null or (p->>'rev')::int is distinct from r.rev) then raise exception 'R350 conflict';end if;
  if op='toggle' then
   if sw.stopped and not r.enabled then raise exception 'R350 stopped';end if;
   update gewerkora_erp.rules350 set enabled=not enabled,rev=rev+1,updated=now() where id=rid returning * into x;
  else
   x:=gewerkora_erp.config350(p);
   if r.id is null then
    if (select count(*) from gewerkora_erp.rules350)>=100 then raise exception 'R350 limit';end if;
    insert into gewerkora_erp.rules350(trigger_key,title,scope,effect,delay_h,due_days,escalate_h,priority,message,max_day)
     values(x.trigger_key,x.title,x.scope,x.effect,x.delay_h,x.due_days,x.escalate_h,x.priority,x.message,x.max_day) returning * into x;
   else
    if r.trigger_key<>x.trigger_key then raise exception 'R350 config';end if;
    update gewerkora_erp.rules350 set rev=rev+1,updated=now(),enabled=false,title=x.title,scope=x.scope,effect=x.effect,
      delay_h=x.delay_h,due_days=x.due_days,escalate_h=x.escalate_h,priority=x.priority,message=x.message,max_day=x.max_day where id=rid returning * into x;
   end if;
  end if;
  insert into gewerkora_erp.audit350(actor,op,rule_id,data) values(a,op,x.id,jsonb_build_object('revision',x.rev,'enabled',x.enabled,'effect',x.effect,'before',to_jsonb(r),'after',to_jsonb(x)));
 elsif sw.stopped then raise exception 'R350 stopped';
 elsif op='transfer' then
  select * into i from gewerkora_erp.inbox350 where id=(p->>'id')::bigint;
  if i.id is null or i.rev is distinct from (p->>'rev')::int or i.state<>'approved' or i.trigger_key not in ('mail','invoice')
   or not exists(select from gewerkora_erp.signals350(a) s where s.entity=i.entity and s.trigger_key=i.trigger_key and s.job=i.job)
   then raise exception 'R350 stale';end if;
  return jsonb_build_object('test_only',true,'job',i.job,'note',i.note,'message',i.info->>'message');
 elsif op='run' then
  z:=gewerkora_erp.run350(true);
  return z||jsonb_build_object('test_only',true,'saved',op);
 elsif op in ('approve','dismiss','retry','edit') then
  select * into i from gewerkora_erp.inbox350 where id=(p->>'id')::bigint for update;
  if i.id is null or i.rev is distinct from (p->>'rev')::int or i.state not in ('open','error') then raise exception 'R350 conflict';end if;
  if op='dismiss' then
    note350:=trim(p->>'reason');
    if coalesce(length(note350),0) not between 4 and 300 then raise exception 'R350 reason';end if;
    i.state:='dismissed';
  elsif op='edit' then
    if i.effect<>'draft' or i.state<>'open' or coalesce(length(trim(p->>'note')),0) not between 3 and 2000 then raise exception 'R350 config';end if;
    i.note:=trim(p->>'note');
  else
    select * into strict r from gewerkora_erp.rules350 where id=i.rule_id;
    if op='retry' and (not r.enabled or i.state<>'error' or r.effect<>i.effect) or op='approve' and i.state<>'open' then raise exception 'R350 conflict';end if;
    if i.job is not null then perform 1 from gewerkora_v2.jobs where id=i.job for update;end if;
    if i.effect<>'report' and not exists(select from gewerkora_erp.signals350(a) s where s.trigger_key=i.trigger_key and s.entity=i.entity and (r.scope='all' or r.scope=s.scope)) then
      i.state:='resolved';op:='resolved';
    elsif op='retry' then
      if i.effect='task' then
       select prior.task into i.task from gewerkora_erp.inbox350 prior join gewerkora_v2.case_tasks t on t.id=prior.task where prior.trigger_key=i.trigger_key and prior.entity=i.entity and prior.effect='task' limit 1;
       if i.task is null then i.task:=gewerkora_erp.task350(a,i.job,i.trigger_key,i.info->>'linked',left('[Workflow] '||i.title||' · '||coalesce(i.info->>'object',''),200),dt+r.due_days);end if;
      end if;
      i.state:='open';
    else i.state:='approved';end if;
  end if;
  update gewerkora_erp.inbox350 set rev=rev+1,state=i.state,note=i.note,task=i.task where id=i.id;
  insert into gewerkora_erp.audit350(actor,op,rule_id,item,data) values(a,op,i.rule_id,i.id,jsonb_build_object('reason',note350,'revision',i.rev+1));
 else raise exception 'R350 config';end if;
 return jsonb_build_object('test_only',true,'saved',op,'rule',x.id);
end $$;

revoke all on function gewerkora_erp.owner350(),gewerkora_erp.ads350(),gewerkora_erp.signals350(uuid),gewerkora_erp.config350(jsonb),gewerkora_erp.task350(uuid,uuid,text,text,text,date),gewerkora_erp.run350(boolean),public.gw_auto350(text,jsonb) from public,anon,authenticated,service_role;
grant execute on function public.gw_auto350(text,jsonb) to authenticated;
-- Schedule only after installing all guards. No external API or credentials.
do $timer$
begin
 if exists(select from cron.job where jobname='gw-erp-workflows350') then raise exception 'Schedule already exists';end if;
 perform cron.schedule('gw-erp-workflows350','*/10 * * * *','select gewerkora_erp.run350(false)');
end $timer$;
notify pgrst,'reload schema';
