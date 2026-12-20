-- Exercise this fixture on an isolated, fully migrated database.
begin;
insert into auth.users(id, created_at) values
 ('ada00000-0000-4000-8000-000000000021', now()-interval '10 days'),
 ('ada00000-0000-4000-8000-000000000022', now()-interval '10 days');
insert into pokam_private.profiles(id,name,birth_year,gender,city,interests) values
 ('ada00000-0000-4000-8000-000000000021','Guest',1990,'female','Bengaluru',array['chai','turf','study']),
 ('ada00000-0000-4000-8000-000000000022','Host',1990,'female','Bengaluru',array['chai','turf','study']);
insert into pokam_private.plans(host_id,title,category,area_name,exact_place,location,starts_at,max_spots,join_mode)
select 'ada00000-0000-4000-8000-000000000022', v.title, 'chai', 'Public area', 'Private venue',
  extensions.st_setsrid(extensions.st_makepoint(v.lng, v.lat),4326)::extensions.geography,
  now()+interval '2 hours', 4, 'open'
from (values ('Bengaluru plan',77.59,12.97),('Kochi plan',76.34,10.01)) v(title,lng,lat);

set local role authenticated;
do $$
declare
  feed jsonb;
begin
  perform set_config('request.jwt.claim.sub','ada00000-0000-4000-8000-000000000021',true);
  if jsonb_array_length(public.pokam('home')->'plans') <> 0 then
    raise exception 'Discovery must not use a default city';
  end if;
  perform public.pokam('save_location','{"lat":12.971612,"lng":77.594612,"city":"Bengaluru"}');
  feed := public.pokam('home');
  if (feed->'user_location'->>'lat')::numeric is distinct from 12.97 then
    raise exception 'Personal discovery coordinate was not rounded';
  end if;
  if jsonb_array_length(feed->'plans') <> 1 or feed #>> '{plans,0,title}' is distinct from 'Bengaluru plan'
      or feed #>> '{plans,0,exact_place}' is not null then
    raise exception 'Discovery did not select the saved area with venue redaction. %', feed->'plans';
  end if;
  perform public.pokam('save_location','{"lat":10.0159,"lng":76.3419,"city":"Kochi"}');
  feed := public.pokam('home');
  if jsonb_array_length(feed->'plans') <> 1 or feed #>> '{plans,0,title}' is distinct from 'Kochi plan' then
    raise exception 'Changing area did not update the feed';
  end if;
end $$;
rollback;
