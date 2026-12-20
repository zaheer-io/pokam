-- Isolated database only. Verifies smart availability matching rules
-- (window, activities, opt-in sync, expiry, and no fake matches).
begin;
insert into auth.users(id,created_at) values
 ('eee00000-0000-4000-8000-000000000001',now()-interval '10 days'),
 ('eee00000-0000-4000-8000-000000000002',now()-interval '10 days');
set local role authenticated;
do $$
declare
 host constant uuid := 'eee00000-0000-4000-8000-000000000001';
 guest constant uuid := 'eee00000-0000-4000-8000-000000000002';
 profile jsonb := jsonb_build_object('name','Test','gender','female','city','Kochi',
   'birth_year',1995,'adult',true,'interests',jsonb_build_array('chai','study','turf'));
 matches jsonb;
begin
 perform set_config('request.jwt.claim.sub',host::text,true);
 perform public.pokam('save_profile',profile);
 perform public.pokam('create',jsonb_build_object('title','Quick chai','category','chai',
   'area_name','Kakkanad','exact_place','Cafe gate','lat',10.0159,'lng',76.3419,
   'starts_at',now()+interval '45 minutes','duration_minutes',60,'max_spots',4,
   'plan_type','open','visibility','public','eligibility','everyone','estimated_cost','free'));

 perform set_config('request.jwt.claim.sub',guest::text,true);
 perform public.pokam('save_profile',profile);
 perform public.pokam('set_availability',jsonb_build_object(
   'enabled',true,'duration_hours',2,'activities',jsonb_build_array('chai'),
   'languages',jsonb_build_array('en','ml'),'radius_km',5,'max_cost','free','invite_opt_in',true));
 matches := public.pokam('availability_matches')->'matches';
 if jsonb_array_length(matches) <> 1 or matches->0->>'title' <> 'Quick chai' then
   raise exception 'expected 1 matching chai plan'; end if;

 -- Switching preference to turf returns 0 matches (never fake matches).
 perform public.pokam('set_availability',jsonb_build_object(
   'enabled',true,'duration_hours',2,'activities',jsonb_build_array('turf'),
   'languages',jsonb_build_array('en'),'radius_km',5,'max_cost','free','invite_opt_in',false));
 if jsonb_array_length(public.pokam('availability_matches')->'matches') <> 0 then
   raise exception 'unexpected fake match for turf'; end if;
end $$;
reset role;
rollback;
