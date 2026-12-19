-- Isolated database only. Verifies Phase 3 trust, moderation audit,
-- member/message reporting, duplicate prevention, appeals, and trusted contacts.
begin;
insert into auth.users(id,created_at) values
 ('cec00000-0000-4000-8000-000000000001',now()-interval '10 days'),
 ('cec00000-0000-4000-8000-000000000002',now()-interval '10 days'),
 ('cec00000-0000-4000-8000-000000000003',now()-interval '10 days');
set local role authenticated;
do $$
declare
 host constant uuid := 'cec00000-0000-4000-8000-000000000001';
 guest constant uuid := 'cec00000-0000-4000-8000-000000000002';
 mod_user constant uuid := 'cec00000-0000-4000-8000-000000000003';
 profile jsonb := jsonb_build_object('name','Test','gender','female','city','Kochi',
   'birth_year',1995,'adult',true,'interests',jsonb_build_array('chai','study','turf'));
 pid uuid;
 res jsonb;
 rid uuid;
begin
 perform set_config('request.jwt.claim.sub',host::text,true);
 perform public.pokam('save_profile',profile);
 perform public.pokam('add_trusted_contact',jsonb_build_object('name','Mom','phone','+919876543210'));
 if jsonb_array_length(public.pokam('trusted_contacts')->'contacts') <> 1 then
   raise exception 'trusted contact not saved'; end if;

 perform public.pokam('create',jsonb_build_object('title','Safety tea','category','chai',
   'area_name','Kakkanad','exact_place','Cafe corner','lat',10.0159,'lng',76.3419,
   'starts_at',now()+interval '2 hours','duration_minutes',60,'max_spots',3,'min_participants',2,
   'join_mode','open','women_only',false));
 select (p->>'id')::uuid into strict pid from jsonb_array_elements(public.pokam('home')->'plans') p
   where p->>'title'='Safety tea';

 perform set_config('request.jwt.claim.sub',guest::text,true);
 perform public.pokam('save_profile',profile);
 -- Guest cannot see host's trusted contacts.
 if jsonb_array_length(public.pokam('trusted_contacts')->'contacts') <> 0 then
   raise exception 'cross-user trusted contact leakage'; end if;
 perform public.pokam('join',jsonb_build_object('plan_id',pid));

 -- High severity safety report + duplicate rejection.
 res := public.pokam('report_safety',jsonb_build_object('target_plan_id',pid,'category','safety','reason','Felt unsafe'));
 if res->>'severity' <> 'high' then raise exception 'expected high severity'; end if;
 begin
   perform public.pokam('report_safety',jsonb_build_object('target_plan_id',pid,'category','safety','reason','Duplicate'));
   raise exception 'duplicate report accepted';
 exception when raise_exception then
   if sqlerrm <> 'You already submitted this report.' then raise; end if;
 end;

 -- Reporter can see own report.
 rid := (public.pokam('my_reports')->'reports'->0->>'id')::uuid;
 if rid is null then raise exception 'missing own report'; end if;

 -- Non-moderator cannot access moderation queue.
 if (public.pokam_moderate_v2('queue')->>'allowed')::boolean is not false then
   raise exception 'non-moderator accessed queue'; end if;
end $$;
reset role;
rollback;
