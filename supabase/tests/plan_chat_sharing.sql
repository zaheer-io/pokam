begin;
insert into auth.users(id,created_at) values
 ('ada00000-0000-4000-8000-000000000031', now()-interval '10 days'),
 ('ada00000-0000-4000-8000-000000000032', now()-interval '10 days');
insert into pokam_private.profiles(id,name,birth_year,gender,city,interests,location_lat,location_lng) values
 ('ada00000-0000-4000-8000-000000000031','Host',1990,'female','Kochi',array['chai','turf','study'],10.01,76.34),
 ('ada00000-0000-4000-8000-000000000032','Guest',1990,'female','Kochi',array['chai','turf','study'],10.01,76.34);
insert into pokam_private.plans(id,host_id,title,category,area_name,exact_place,additional_instructions,location,starts_at,max_spots,join_mode)
values ('ada00000-0000-4000-8000-000000000030','ada00000-0000-4000-8000-000000000031','Test chat','chai',
 'Kochi','Private spot','Private meetup instructions',
 extensions.st_setsrid(extensions.st_makepoint(76.341972,10.015903),4326)::extensions.geography,now()+interval '2 hours',4,'open');

set local role authenticated;
do $$
declare
 pid constant uuid := 'ada00000-0000-4000-8000-000000000030';
 host constant uuid := 'ada00000-0000-4000-8000-000000000031';
 guest constant uuid := 'ada00000-0000-4000-8000-000000000032';
 args jsonb := jsonb_build_object('plan_id',pid);
 feed jsonb;
 message jsonb;
begin
 perform set_config('request.jwt.claim.sub',guest::text,true);
 feed := public.pokam('home');
 if feed #>> '{plans,0,title}' <> 'Test chat'
   or feed #>> '{plans,0,additional_instructions}' is not null
   or feed #>> '{plans,0,exact_place}' is not null
   or (feed #>> '{plans,0,lat}')::numeric is distinct from 10.02 then
   raise exception 'Unexpected private detail projection: %', feed;
 end if;
 begin
   perform public.pokam('send_chat_pin',args || '{"lat":10.01234,"lng":76.34567}');
   raise exception 'Non-member shared a pin';
 exception when raise_exception then
   if sqlerrm <> 'This chat is unavailable.' then raise; end if;
 end;
 perform public.pokam('join',args);
 if public.pokam('home') #>> '{plans,0,additional_instructions}' is distinct from 'Private meetup instructions' then
   raise exception 'Joined member could not read private instructions';
 end if;
 perform public.pokam('send_chat_pin',args || '{"lat":10.01234,"lng":76.34567}');
 perform set_config('request.jwt.claim.sub',host::text,true);
 message := public.pokam('chat',args)->'messages'->0;
 if (message #>> '{pin,lat}')::numeric is distinct from 10.01
   or (message #>> '{pin,lng}')::numeric is distinct from 76.35 then
    raise exception 'Pin was missing or precise';
 end if;
 perform public.pokam('remove_chat_pin',args || jsonb_build_object('message_id',message->>'id'));
 if public.pokam('chat',args) #>> '{messages,0,pin,lat}' is null then
    raise exception 'Non-author removed pin';
 end if;
 perform set_config('request.jwt.claim.sub',guest::text,true);
 perform public.pokam('remove_chat_pin',args || jsonb_build_object('message_id',message->>'id'));
 if public.pokam('chat',args) #>> '{messages,0,pin,lat}' is not null then
   raise exception 'Author removal did not redact pin';
 end if;
 perform public.pokam('withdraw',args);
 begin
   perform public.pokam('chat',args);
   raise exception 'Withdrawn member read chat';
 exception when raise_exception then
   if sqlerrm = 'Withdrawn member read chat' then raise; end if;
 end;
end $$;
rollback;
