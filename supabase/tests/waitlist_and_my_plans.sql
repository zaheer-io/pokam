-- Isolated database only. Verifies Phase 6 waitlist isolation, promotion
-- on withdraw, and exact_place remaining redacted until offer accepted.
begin;
insert into auth.users(id,created_at) values
 ('dfd00000-0000-4000-8000-000000000001',now()-interval '10 days'),
 ('dfd00000-0000-4000-8000-000000000002',now()-interval '10 days'),
 ('dfd00000-0000-4000-8000-000000000003',now()-interval '10 days');
set local role authenticated;
do $$
declare
 host constant uuid := 'dfd00000-0000-4000-8000-000000000001';
 g1 constant uuid := 'dfd00000-0000-4000-8000-000000000002';
 g2 constant uuid := 'dfd00000-0000-4000-8000-000000000003';
 profile jsonb := jsonb_build_object('name','Test','gender','female','city','Kochi',
   'birth_year',1995,'adult',true,'interests',jsonb_build_array('chai','study','turf'));
 pid uuid;
begin
 perform set_config('request.jwt.claim.sub',host::text,true);
 perform public.pokam('save_profile',profile);
 perform public.pokam('create',jsonb_build_object('title','Full chai','category','chai',
   'area_name','Kakkanad','exact_place','Hidden cafe spot','lat',10.0159,'lng',76.3419,
   'starts_at',now()+interval '3 hours','duration_minutes',60,'max_spots',2,'min_participants',2,
   'join_mode','open','women_only',false));
 select (p->>'id')::uuid into strict pid from jsonb_array_elements(public.pokam('home')->'plans') p
   where p->>'title'='Full chai';

 perform set_config('request.jwt.claim.sub',g1::text,true);
 perform public.pokam('save_profile',profile);
 perform public.pokam('join',jsonb_build_object('plan_id',pid));

 -- Plan is now full (2/2). g2 joins waitlist and must NOT see exact_place.
 perform set_config('request.jwt.claim.sub',g2::text,true);
 perform public.pokam('save_profile',profile);
 perform public.pokam('join_waitlist',jsonb_build_object('plan_id',pid));
 if not exists(select 1 from jsonb_array_elements(public.pokam('home')->'plans') p
   where p->>'id'=pid::text and p->>'waitlist_status'='waiting' and p->>'exact_place' is null) then
   raise exception 'waitlist state or venue redaction failed'; end if;

 -- g1 withdraws -> g2 automatically gets an offered spot.
 perform set_config('request.jwt.claim.sub',g1::text,true);
 perform public.pokam('withdraw',jsonb_build_object('plan_id',pid));

 perform set_config('request.jwt.claim.sub',g2::text,true);
 if not exists(select 1 from jsonb_array_elements(public.pokam('home')->'plans') p
   where p->>'id'=pid::text and p->>'waitlist_status'='offered' and p->>'exact_place' is null) then
   raise exception 'waitlist promotion or offer redaction failed'; end if;

 perform public.pokam('accept_waitlist_offer',jsonb_build_object('plan_id',pid));
 if not exists(select 1 from jsonb_array_elements(public.pokam('home')->'plans') p
   where p->>'id'=pid::text and p->>'member_status'='approved' and p->>'exact_place'='Hidden cafe spot') then
   raise exception 'accepting open waitlist offer did not unlock venue'; end if;
end $$;
reset role;
rollback;
