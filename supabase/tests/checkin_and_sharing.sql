-- Isolated database only. Verifies verified check-in codes, replay rejection,
-- attendance disputes, and privacy-safe public_plan_preview (no exact_place).
begin;
insert into auth.users(id,created_at) values
 ('fff00000-0000-4000-8000-000000000001',now()-interval '10 days'),
 ('fff00000-0000-4000-8000-000000000002',now()-interval '10 days');
set local role authenticated;
do $$
declare
 host constant uuid := 'fff00000-0000-4000-8000-000000000001';
 guest constant uuid := 'fff00000-0000-4000-8000-000000000002';
 profile jsonb := jsonb_build_object('name','Test','gender','female','city','Kochi',
   'birth_year',1995,'adult',true,'interests',jsonb_build_array('chai','study','turf'));
 pid uuid;
 code text;
 preview jsonb;
begin
 perform set_config('request.jwt.claim.sub',host::text,true);
 perform public.pokam('save_profile',profile);
 perform public.pokam('create',jsonb_build_object('title','Checkin tea','category','chai',
   'area_name','Kakkanad','exact_place','Private booth 4','lat',10.0159,'lng',76.3419,
   'starts_at',now()+interval '10 minutes','duration_minutes',60,'max_spots',4,
   'plan_type','open','visibility','public','eligibility','everyone','estimated_cost','free'));
 select (p->>'id')::uuid into strict pid from jsonb_array_elements(public.pokam('home')->'plans') p
   where p->>'title'='Checkin tea';

 -- Public preview must NOT leak exact_place.
 preview := public.pokam('public_plan_preview',jsonb_build_object('plan_id',pid));
 if preview ? 'exact_place' or preview::text like '%Private booth 4%' then
   raise exception 'exact_place leaked in public_plan_preview'; end if;

 perform set_config('request.jwt.claim.sub',guest::text,true);
 perform public.pokam('save_profile',profile);
 perform public.pokam('join',jsonb_build_object('plan_id',pid));

 -- Host generates 6-digit code within window.
 perform set_config('request.jwt.claim.sub',host::text,true);
 code := public.pokam('generate_checkin_code',jsonb_build_object('plan_id',pid))->>'code';
 if code !~ '^[0-9]{6}$' then raise exception 'invalid check-in code format'; end if;

 -- Guest verifies once; replay is rejected.
 perform set_config('request.jwt.claim.sub',guest::text,true);
 if (public.pokam('verify_checkin_code',jsonb_build_object('plan_id',pid,'code',code))->>'verified')::boolean is not true then
   raise exception 'check-in verification failed'; end if;
 begin
   perform public.pokam('verify_checkin_code',jsonb_build_object('plan_id',pid,'code',code));
   raise exception 'replay check-in accepted';
 exception when raise_exception then
   if sqlerrm <> 'You have already checked in for this plan.' then raise; end if;
 end;

 perform public.pokam('dispute_attendance',jsonb_build_object('plan_id',pid,'note','Code expired early'));
end $$;
reset role;
rollback;
