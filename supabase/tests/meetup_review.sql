begin;
insert into auth.users(id,created_at) values
 ('ada00000-0000-4000-8000-000000000041',now()-interval '10 days'),
 ('ada00000-0000-4000-8000-000000000042',now()-interval '10 days');
insert into pokam_private.profiles(id,name,gender,birth_year,city,interests,location_lat,location_lng) values
 ('ada00000-0000-4000-8000-000000000041','Host','female',1990,'Kochi',array['chai','turf','study'],10.01,76.34),
 ('ada00000-0000-4000-8000-000000000042','Guest','female',1990,'Kochi',array['chai','turf','study'],10.01,76.34);
set local role authenticated;
do $$
declare
 host constant uuid := 'ada00000-0000-4000-8000-000000000041';
 guest constant uuid := 'ada00000-0000-4000-8000-000000000042';
 plan jsonb := jsonb_build_object('title','Meetup review test','category','chai','area_name','Public Kochi',
  'exact_place','Public landmark entrance','lat',10.0159,'lng',76.3419,'max_spots',4,'plan_type','closed',
  'starts_at',now()+interval '25 minutes','estimated_cost','under_100');
 feed jsonb;
 args jsonb;
begin
 perform set_config('request.jwt.claim.sub',host::text,true);
 begin
   perform public.pokam('create',plan);
   raise exception 'Missing age gate';
 exception when raise_exception then
   if sqlerrm <> 'Confirm your age to participate in meetups.' then raise; end if;
 end;
 begin
   perform public.pokam('attest_adult',jsonb_build_object('birth_date',(current_date-interval '17 years')::date));
   raise exception 'Accepted underage date';
 exception when raise_exception then
   if sqlerrm <> 'Pokam meetups are currently for people aged 18 and over.' then raise; end if;
 end;
 perform public.pokam('attest_adult','{"birth_date":"1990-01-01"}');
 perform public.pokam('save_profile','{"name":"Host","city":"Kochi","gender":"female","interests":["chai","turf","study"],"bio":"Tea and football"}');
 perform public.pokam('create',plan);
 perform public.pokam('create',plan || '{"title":"Outside discovery radius","lat":10.4,"plan_type":"open"}');
 perform public.pokam('create',plan || '{"title":"Unlisted plan","visibility":"unlisted","plan_type":"open"}');
 perform set_config('request.jwt.claim.sub',guest::text,true);
 if jsonb_array_length(public.pokam('home')->'plans') <> 0 then
   raise exception 'Unauthenticated age state received plans';
 end if;
 perform public.pokam('attest_adult','{"birth_date":"1990-01-01"}');
 feed := public.pokam('home');
 if jsonb_array_length(feed->'plans') <> 1 or
    feed #>> '{plans,0,join_mode}' is distinct from 'approval' or
    feed #>> '{plans,0,host_bio}' is distinct from 'Tea and football' or
    feed #>> '{plans,0,estimated_cost}' is distinct from 'under_100' or
    feed #>> '{plans,0,exact_place}' is not null then
    raise exception 'Incorrect plan projection: %', feed->'plans';
 end if;
 args := jsonb_build_object('plan_id',feed #>> '{plans,0,id}');
 perform public.pokam('set_interest',args || '{"enabled":true}');
 perform public.pokam('set_interest',args || '{"enabled":true}');
 feed := public.pokam('home');
 if feed #>> '{plans,0,joined}' is distinct from '1' or
    feed #>> '{plans,0,interested}' is distinct from 'true' then
   raise exception 'Interest reserved a spot or did not persist';
 end if;
end $$;
reset role;
select pokam_private.enqueue_reminders();
select pokam_private.enqueue_reminders();
do $$ begin
  if (select count(*) from pokam_private.notifications
    where user_id = 'ada00000-0000-4000-8000-000000000042' and dedupe_key like 'interest30:%') <> 1 then
    raise exception 'Interested user reminder failed or was duplicated';
  end if;
end $$;
rollback;
