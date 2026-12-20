-- Ensure saved discovery columns exist (safe if 000800 was already applied).
alter table pokam_private.profiles
  add column if not exists location_lat float8,
  add column if not exists location_lng float8,
  add column if not exists locality text check (locality is null or length(locality) <= 80),
  add column if not exists state text check (state is null or length(state) <= 80),
  add column if not exists country text check (country is null or length(country) <= 80);

create or replace function pokam_private.home(uid uuid) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'location_discovery_enabled', true,
    'user_location', (
      select case when p.location_lat is not null and p.location_lng is not null then
        jsonb_build_object(
          'lat', p.location_lat,
          'lng', p.location_lng,
          'city', coalesce(p.city, ''),
          'locality', coalesce(p.locality, ''),
          'state', coalesce(p.state, ''),
          'country', coalesce(p.country, '')
        )
      end
      from pokam_private.profiles p where p.id = uid
    ),
    'profile', (select to_jsonb(p) - 'id' - 'banned' - 'free_until' from pokam_private.profiles p where id = uid),
    'contact', (select to_jsonb(c) - 'user_id' from pokam_private.contacts c where user_id = uid),
    'free_until', (select free_until from pokam_private.profiles where id = uid),
    'available', (select coalesce(jsonb_agg(to_jsonb(person)), '[]') from (
      select candidate.id, candidate.name from pokam_private.profiles candidate
      join pokam_private.profiles viewer on viewer.id = uid
      where candidate.id <> uid and not candidate.banned and candidate.free_until > now()
        and extensions.st_dwithin(
          extensions.st_setsrid(extensions.st_makepoint(candidate.location_lng, candidate.location_lat), 4326)::extensions.geography,
          extensions.st_setsrid(extensions.st_makepoint(viewer.location_lng, viewer.location_lat), 4326)::extensions.geography,
          10000)
        and not pokam_private.blocked(uid, candidate.id)
        and exists (select 1 from pokam_private.plans where host_id = uid and not hidden and starts_at > now())
      order by candidate.free_until desc limit 20
    ) person),
    'plans', (select coalesce(jsonb_agg(item order by starts_at), '[]')
      from (
        select p.starts_at, jsonb_build_object(
          'id', p.id, 'host_id', p.host_id, 'host_name', host.name, 'score', host.score,
          'title', p.title, 'category', p.category, 'area_name', p.area_name,
          'starts_at', p.starts_at, 'max_spots', p.max_spots, 'women_only', p.women_only,
          'join_mode', p.join_mode, 'joined', pokam_private.joined(p.id),
          'lat', extensions.st_y(p.location::extensions.geometry),
          'lng', extensions.st_x(p.location::extensions.geometry),
          'exact_place', case when p.host_id = uid or mine.status = 'approved' then p.exact_place end,
          'member_status', case when p.host_id = uid then 'host' else mine.status end,
          'invited', p.starts_at > now() and invite.user_id is not null and mine.user_id is null,
          'members', case when p.host_id = uid or mine.status = 'approved' then (
            select coalesce(jsonb_agg(jsonb_build_object('user_id', m.user_id,
              'name', member_profile.name, 'status', m.status)), '[]')
            from pokam_private.members m join pokam_private.profiles member_profile on member_profile.id = m.user_id
            where m.plan_id = p.id and (p.host_id = uid or m.status = 'approved')
              and not member_profile.banned and not pokam_private.blocked(uid, m.user_id)
          ) else '[]'::jsonb end
        ) item
        from pokam_private.plans p
        join pokam_private.profiles host on host.id = p.host_id
        left join pokam_private.members mine on mine.plan_id = p.id and mine.user_id = uid
        left join pokam_private.invites invite on invite.plan_id = p.id and invite.user_id = uid
        where not p.hidden and not host.banned and not pokam_private.blocked(uid, p.host_id)
          and exists (select 1 from pokam_private.profiles where id = uid)
          and (
            (p.starts_at between now() and now() + interval '48 hours' and
              extensions.st_dwithin(p.location, (select extensions.st_setsrid(extensions.st_makepoint(u.location_lng, u.location_lat), 4326)::extensions.geography from pokam_private.profiles u where u.id = uid), 10000))
            or (p.starts_at > now() and invite.user_id is not null)
            or (p.starts_at > now() - interval '7 days' and (p.host_id = uid or mine.user_id is not null))
          )
        order by (p.host_id = uid or mine.user_id is not null) desc, p.starts_at
        limit 100
      ) feed
    )
  );
$$;

-- Keep the existing RPC chain and enforce coarse coordinates for every client.
do $$
begin
  if to_regprocedure('pokam_private.pokam_before_location(text,jsonb)') is null then
    alter function public.pokam(text,jsonb) rename to pokam_before_location;
    alter function public.pokam_before_location(text,jsonb) set schema pokam_private;
    revoke all on function pokam_private.pokam_before_location(text,jsonb) from public, anon, authenticated;
  end if;
end;
$$;

create or replace function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  lat numeric;
  lng numeric;
begin
  if uid is null then raise exception 'Sign in first.'; end if;

  if action = 'save_location' then
    lat := (data->>'lat')::numeric;
    lng := (data->>'lng')::numeric;
    if lat is null or lng is null or lat not between -90 and 90 or lng not between -180 and 180 then
      raise exception 'Choose a valid location.';
    end if;
    if not exists (select 1 from pokam_private.profiles where id = uid and not banned) then
      raise exception 'Account unavailable.';
    end if;
    data := data || jsonb_build_object('lat', round(lat, 2), 'lng', round(lng, 2),
      'city', left(coalesce(data->>'city',''), 80));
  end if;

  if (action = 'availability_matches' or (action = 'set_availability' and data->>'enabled' = 'true')) and not exists (
    select 1 from pokam_private.profiles where id = uid and location_lat is not null and location_lng is not null
  ) then
    raise exception 'Choose a discovery area first.';
  end if;

  return pokam_private.pokam_before_location(action, data);
end;
$$;
revoke all on function public.pokam(text,jsonb) from public, anon, authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;
