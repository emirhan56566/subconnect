create table gewerkora_v2.bkms_backfill(
 singleton boolean primary key default true check(singleton),
 next_day date not null, stop_day date not null, enabled boolean not null default true,
 failures integer not null default 0
);
insert into gewerkora_v2.bkms_backfill(next_day,stop_day) values(current_date-2,current_date-30);
alter table gewerkora_v2.bkms_backfill enable row level security;
revoke all on gewerkora_v2.bkms_backfill from public,anon,authenticated;
create function gewerkora_v2.run_bkms_backfill() returns void
language plpgsql security invoker set search_path=pg_catalog,gewerkora_v2 as $$
declare b bkms_backfill%rowtype; a bigint; success boolean;
begin
 if not exists(select 1 from settings where singleton and staging_enabled) or not exists(select 1 from sources where name='BKMS' and enabled and allow_display) then return;end if;
 select * into b from bkms_backfill where singleton for update;
 if not b.enabled then return;end if;
 if b.next_day<b.stop_day or b.next_day<current_date-90 then update bkms_backfill set enabled=false where singleton;return;end if;
 select coalesce(max(id),0) into a from bkms_attempts;
 perform run_cloud_bkms(b.next_day);
 select exists(select 1 from bkms_attempts where id>a and export_day=b.next_day and outcome='ok') into success;
 if success then update bkms_backfill set next_day=next_day-1,failures=0,enabled=(next_day-1>=stop_day) where singleton;
 else update bkms_backfill set failures=failures+1,enabled=(failures+1<3) where singleton;end if;
 perform auto_publish_bkms();
 perform reconcile_open_catalog();
end $$;
revoke all on function gewerkora_v2.run_bkms_backfill() from public,anon,authenticated,service_role;
