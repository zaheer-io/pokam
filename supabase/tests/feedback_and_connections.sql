-- Isolated database only. Verifies P2 post-meetup feedback and that
-- unilateral "Meet again" choices stay private until mutual agreement.
begin;
insert into auth.users(id,created_at) values
 ('aa100000-0000-4000-8000-000000000001',now()-interval '10 days'),
 ('aa100000-0000-4000-8000-000000000002',now()-interval '10 days');
set local role authenticated;
do $$
declare
 host constant uuid := 'aa100000-0000-4000-8000-000000000001';
 guest constant uuid := 'aa100000-0000-4000-8000-000000000002';
 profile jsonb := jsonb_build_object('name','Test','gender','female','city','Kochi',
   'birth_year',1995,'adult',true,'interests',jsonb_build_array('chai','study','turf'));
 pid uuid;
begin
 perform set_config('request.jwt.claim.sub',host::text,true);
 perform public.pokam('save_profile',profile);
 perform public.pokam('create',jsonb_build_object('title','Feedback tea','category','chai',
   'area_name','Kakkanad','exact_place','Cafe','lat',10.0159,'lng',76.3419,
   'starts_at',now()+interval '1 hour','duration_minutes',60,'max_spots',4,
   'plan_type','open','visibility','public','eligibility','everyone','estimated_cost','free'));
 select (p->>'id')::uuid into strict pid from jsonb_array_elements(public.pokam('home')->'plans') p
   where p->>'title'='Feedback tea';

 perform set_config('request.jwt.claim.sub',guest::text,true);
 perform public.pokam('save_profile',profile);
 perform public.pokam('join',jsonb_build_object('plan_id',pid));

 -- Move start into past inside isolated transaction so feedback window is open.
 reset role;
 update pokam_private.plans set starts_at = now() - interval '2 hours' where id = pid;
 set local role authenticated;

 -- Unilateral pick must create 0 connections.
 perform set_config('request.jwt.claim.sub',guest::text,true);
 if (public.pokam('submit_feedback',jsonb_build_object(
   'plan_id',pid,'attended',true,'felt_comfortable',true,
   'meet_again_ids',jsonb_build_array(host)))->>'new_matches')::int <> 0 then
   raise exception 'unilateral choice created connection'; end if;

 -- Reciprocal pick creates exactly 1 mutual connection.
 perform set_config('request.jwt.claim.sub',host::text,true);
 if (public.pokam('submit_feedback',jsonb_build_object(
   'plan_id',pid,'attended',true,'felt_comfortable',true,
   'meet_again_ids',jsonb_build_array(guest)))->>'new_matches')::int <> 1 then
   raise exception 'mutual choice did not create connection'; end if;

 if jsonb_array_length(public.pokam('connections')->'connections') <> 1 then
   raise exception 'connections list missing match'; end if;

 perform public.pokam('remove_connection',jsonb_build_object('user_id',guest));
 if jsonb_array_length(public.pokam('connections')->'connections') <> 0 then
   raise exception 'remove_connection failed'; end if;
end $$;
reset role;
rollback;
