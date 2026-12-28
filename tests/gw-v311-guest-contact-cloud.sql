do $$
declare o uuid; a text; b text; j uuid; c uuid; v jsonb; blocked boolean;
begin
 select user_id into strict o from gewerkora_v2.owner_identity;
 begin
 set local role service_role;
 a:=public.gw_v311_intake(o,'create_code','{"purpose":"request"}')->>'code';
 b:=public.gw_v311_intake(o,'create_code','{"purpose":"contact"}')->>'code';
 j:=(public.gw_v311_intake(null,'submit_guest',jsonb_build_object('code',a,'kind','sos','trade','Elektro','zip','56068','title','Fiktiver Gast-SOS','name','Fiktiv','email','guest@example.invalid','phone','000000000','description','Fiktive Beschreibung','urgency','Heute'))->>'id')::uuid;
 v:=public.gw_v311_intake(null,'guest_status',jsonb_build_object('code',a));
 if v->>'status'<>'pending' or v->>'id'<>j::text or v?'email' then raise exception 'Tracking failure';end if;
 blocked:=false;begin perform public.gw_v311_intake(null,'submit_guest',jsonb_build_object('code',a,'kind','request','trade','Elektro','zip','56068','title','Fiktiv','name','Fiktiv','email','guest@example.invalid','description','Test'));exception when others then blocked:=true;end;if not blocked then raise exception 'Replay accepted';end if;
 blocked:=false;begin perform public.gw_v311_intake(null,'guest_status',jsonb_build_object('code',b));exception when others then blocked:=true;end;if not blocked then raise exception 'Wrong purpose accepted';end if;
 c:=(public.gw_v311_intake(null,'contact',jsonb_build_object('code',b,'name','Fiktiv','email','guest@example.invalid','description','Fiktive Kontaktanfrage'))->>'id')::uuid;
 if not exists(select 1 from jsonb_array_elements(public.gw_v311_intake(o,'contacts','{}')) x where x->>'id'=c::text) then raise exception 'Contact missing';end if;
 perform public.gw_v311_intake(o,'close_contact',jsonb_build_object('id',c));
 perform public.gw_v311_intake(o,'revoke_code',jsonb_build_object('id',(select id from gewerkora_v2.guest_test_codes where job_id=j)));
 blocked:=false;begin perform public.gw_v311_intake(null,'guest_status',jsonb_build_object('code',a));exception when others then blocked:=true;end;if not blocked then raise exception 'Revoked token accepted';end if;
 reset role;raise sqlstate 'PZ001' using message='rollback fixture';
 exception when sqlstate 'PZ001' then null;
 end;
end $$;
select 'Guest SOS intake, status only, replay denial, purpose separation, contact inbox and revocation passed; rolled back' as result;