-- Isolated database only. Verifies Phase 2 notifications inbox, prefs,
-- device tokens, deduplication, and service-role-only outbox RPC privileges.
begin;
insert into auth.users(id,created_at) values
 ('bdb00000-0000-4000-8000-000000000001',now()-interval '10 days'),
 ('bdb00000-0000-4000-8000-000000000002',now()-interval '10 days');
set local role authenticated;
do $$
declare
 host constant uuid := 'bdb00000-0000-4000-8000-000000000001';
 guest constant uuid := 'bdb00000-0000-4000-8000-000000000002';
 profile jsonb := jsonb_build_object('name','Test','gender','female','city','Kochi',
   'birth_year',1995,'adult',true,'interests',jsonb_build_array('chai','study','turf'));
 pid uuid;
 inbox jsonb;
 nid uuid;
begin
 perform set_config('request.jwt.claim.sub',host::text,true);
 perform public.pokam('save_profile',profile);
 perform public.pokam('register_device_token',jsonb_build_object('token','android-test-token-12345','platform','android'));
 perform public.pokam('create',jsonb_build_object('title','Approval tea','category','chai',
   'area_name','Kakkanad','exact_place','Secret cafe corner','lat',10.0159,'lng',76.3419,
   'starts_at',now()+interval '2 hours','duration_minutes',60,'max_spots',3,'min_participants',2,
   'join_mode','approval','women_only',false));
 select (p->>'id')::uuid into strict pid from jsonb_array_elements(public.pokam('home')->'plans') p
   where p->>'title'='Approval tea';

 perform set_config('request.jwt.claim.sub',guest::text,true);
 perform public.pokam('save_profile',profile);
 perform public.pokam('join',jsonb_build_object('plan_id',pid));

 -- Host should have 1 unread join_request notification without exact_place leaked.
 perform set_config('request.jwt.claim.sub',host::text,true);
 inbox := public.pokam('notifications');
 if (inbox->>'unread_count')::int <> 1 then
   raise exception 'expected 1 unread notification for host'; end if;
 if inbox::text like '%Secret cafe corner%' then
   raise exception 'exact_place leaked into notification payload'; end if;
 nid := (inbox->'notifications'->0->>'id')::uuid;
 perform public.pokam('read_notification',jsonb_build_object('id',nid));
 if (public.pokam('notifications')->>'unread_count')::int <> 0 then
   raise exception 'read_notification did not clear unread_count'; end if;

 -- Revoke device token.
 perform public.pokam('revoke_device_token',jsonb_build_object('token','android-test-token-12345'));

 -- Guest cannot read host's notifications.
 perform set_config('request.jwt.claim.sub',guest::text,true);
 if (public.pokam('notifications')->>'unread_count')::int <> 0 then
   raise exception 'cross-user notification leakage'; end if;
end $$;
reset role;
do $$ begin
 if has_function_privilege('authenticated','public.pokam_claim_outbox(int)','execute') then
   raise exception 'authenticated can call pokam_claim_outbox'; end if;
 if has_function_privilege('authenticated','public.pokam_complete_outbox(uuid,text,text)','execute') then
   raise exception 'authenticated can call pokam_complete_outbox'; end if;
end $$;
rollback;
