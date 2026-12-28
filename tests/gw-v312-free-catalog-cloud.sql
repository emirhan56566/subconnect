-- Executes only against Gewerkora staging. All synthetic accounts and writes roll back.
do $$
declare a uuid:=gen_random_uuid(); b uuid:=gen_random_uuid(); job uuid; profile uuid; d jsonb; e jsonb; blocked boolean;
begin
 if exists(select 1 from gewerkora_v2.basic_entitlements where user_id in (a,b)) then raise exception 'Fixture collision';end if;
 begin
  insert into auth.users(id,email,email_confirmed_at,is_anonymous) values(a,'gw-free-'||a||'@example.invalid',now(),false),(b,'gw-free-'||b||'@example.invalid',now(),false);
  insert into gewerkora_v2.cloud_testers(user_id) values(a),(b);
  select j.id into strict job from gewerkora_v2.jobs j join gewerkora_v2.sources s on s.id=j.source_id where j.kind='information' and j.status='open' and j.deadline>now() and s.enabled and s.allow_display and not s.allow_commission order by j.id limit 1;
  set local role service_role;
  d:=public.gw_v32_catalog(null,1,'{}');e:=public.gw_v32_catalog(null,2,'{}');
  if d->>'access'<>'free' or d->>'locked'<>'0' or e->>'page'<>'2' or jsonb_array_length(d->'items')<>50 or jsonb_array_length(e->'items')<>50 then raise exception 'Guest catalog or pagination failed';end if;
  if exists(select 1 from jsonb_array_elements(d->'items') x join jsonb_array_elements(e->'items') y on x->>'id'=y->>'id') then raise exception 'Page overlap';end if;
  if public.gw_v32_catalog(a,1,'{}')<>d then raise exception 'Unequal access';end if;
  if public.gw_v32_account(a,'account','{}')->>'catalog_access'<>'free' then raise exception 'Free account denied';end if;
  profile:=(public.gw_v32_account(a,'save_search','{"name":"synthetic free profile","filters":{"country":"DEU","cpv":"45"}}')->>'id')::uuid;
  if jsonb_array_length(public.gw_v32_account(a,'searches','{}'))<>1 or jsonb_array_length(public.gw_v32_account(b,'searches','{}'))<>0 then raise exception 'Search isolation';end if;
  perform public.gw_v32_account(b,'delete_search',jsonb_build_object('id',profile));
  if jsonb_array_length(public.gw_v32_account(a,'searches','{}'))<>1 then raise exception 'Cross-account deletion';end if;
  perform public.gw_v34_customer(a,'add_favorite',jsonb_build_object('id',job));
  if jsonb_array_length(public.gw_v34_customer(a,'favorites','{}'))<>1 or jsonb_array_length(public.gw_v34_customer(b,'favorites','{}'))<>0 then raise exception 'Favorite isolation';end if;
  perform public.gw_v34_customer(b,'remove_favorite',jsonb_build_object('id',job));
  if jsonb_array_length(public.gw_v34_customer(a,'favorites','{}'))<>1 then raise exception 'Cross-account favorite deletion';end if;
  d:=public.gw_v34_alert_preferences(a,'set_alert_preferences','{"email_digest_requested":true}');
  if d->>'email_digest_requested'<>'true' or d->>'email_delivery_enabled'<>'false' then raise exception 'Free alert preferences';end if;
  perform public.gw_v32_account(a,'tender_alerts','{}');
  perform public.gw_v34_customer(a,'alert_count','{}');
  blocked:=false;begin perform public.gw_v32_account(null,'searches','{}');exception when others then blocked:=true;end;if not blocked then raise exception 'Guest private search access';end if;
  blocked:=false;begin perform public.gw_v32_account(a,'grant_test_basic',jsonb_build_object('user_id',a,'days',30));exception when others then blocked:=true;end;if not blocked then raise exception 'Old subscription action still active';end if;
  blocked:=false;begin perform public.gw_v3_set_price(a,30000);exception when others then blocked:=true;end;if not blocked then raise exception 'Old price action still active';end if;
  reset role;
  raise sqlstate 'PZ001' using message='rollback fixture';
 exception when sqlstate 'PZ001' then null;
 end;
end $$;
select 'free guest catalog, approved user features, privacy, retired subscription and rollback passed' as result;