create table public.sc_launch_checklist(code text primary key,title text not null,category text not null,done boolean not null default false,evidence text not null default '',updated_at timestamptz,updated_by uuid);
alter table public.sc_launch_checklist enable row level security;
revoke all on public.sc_launch_checklist from public,anon,authenticated;
insert into public.sc_launch_checklist(code,title,category) values
('registration','Gewerbeanmeldung und Unternehmensdaten bestätigt','Gründung'),
('tax','Steuerliche Anmeldung und Rechnungsdaten bestätigt','Gründung'),
('bank','Geschäftskonto und Zahlungsprozess eingerichtet','Gründung'),
('insurance','Versicherungsschutz geprüft','Gründung'),
('imprint','Impressum mit echten Unternehmensdaten vervollständigt','Recht'),
('privacy','Datenschutzerklärung, Auftragsverarbeitung und Löschkonzept geprüft','Recht'),
('terms','AGB, Vermittlungsvertrag, Widerruf und Vergütungsmodell geprüft','Recht'),
('domain','Geschäftsadresse, Domain und Erreichbarkeit bestätigt','Betrieb'),
('email','Geschäftliche Kommunikation und Eingangskontrolle getestet','Betrieb'),
('billing','Rechnungs- und Zahlungseingangsprozess getestet','Betrieb'),
('backup','Datensicherung und Wiederherstellung praktisch geprüft','Technik'),
('security','Zugriffsrechte, Spam-Schutz, API und Kontosicherheit geprüft','Technik'),
('e2e','Vollständiger Vermittlungsvorgang und Kundenstatus praktisch getestet','Technik'),
('release','Ausdrückliche Geschäftsleiterfreigabe dokumentiert','Freigabe');
create or replace function public.sc_launch_checklist_read() returns jsonb language plpgsql stable security definer set search_path='' as $$
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 return jsonb_build_object('items',(select jsonb_agg(to_jsonb(c)-'updated_by' order by category,code) from public.sc_launch_checklist c),'intake_enabled',(select intake_enabled from public.sc_launch_control where singleton));
end $$;
create or replace function public.sc_launch_checklist_save(p_code text,p_done boolean,p_evidence text) returns void language plpgsql security definer set search_path='' as $$
begin
 if not public.sc_is_admin() then raise exception 'Nur Geschäftsleitung'; end if;
 if p_done is null or length(coalesce(p_evidence,''))>2000 or (p_done and length(trim(coalesce(p_evidence,'')))<5) then raise exception 'Bestätigung mit Nachweis erforderlich'; end if;
 update public.sc_launch_checklist set done=p_done,evidence=coalesce(p_evidence,''),updated_at=now(),updated_by=auth.uid() where code=p_code;
 if not found then raise exception 'Prüfpunkt fehlt'; end if;
end $$;
revoke all on function public.sc_launch_checklist_read(),public.sc_launch_checklist_save(text,boolean,text) from public,anon,authenticated;
grant execute on function public.sc_launch_checklist_read(),public.sc_launch_checklist_save(text,boolean,text) to authenticated;
