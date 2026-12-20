-- Smart Availability Matching ("I'm Free Now" — pokam-imp.md §7.3).
-- Deterministic rules only: overlapping window, activity, language, budget,
-- approximate radius, capacity, eligibility, and blocks. No fake matches.

create table if not exists pokam_private.availability_prefs (
  user_id uuid primary key references pokam_private.profiles on delete cascade,
  duration_hours int not null default 2 check (duration_hours in (1, 2, 4)),
  activities text[] not null default array['chai','study','beach'],
  languages text[] not null default array['en','ml'],
  radius_km int not null default 5 check (radius_km between 1 and 50),
  max_cost text not null default '300_plus'
    check (max_cost in ('free','under_100','100_300','300_plus')),
  invite_opt_in boolean not null default true,
  expires_at timestamptz,
  updated_at timestamptz not null default now()
);
alter table pokam_private.availability_prefs enable row level security;

create or replace function pokam_private.cost_rank(cost text) returns int
language sql immutable set search_path = '' as $$
  select case cost
    when 'free' then 0
    when 'under_100' then 1
    when '100_300' then 2
    else 3
  end;
$$;
revoke all on function pokam_private.cost_rank(text) from public, anon, authenticated;

-- Layer smart availability wrapper cleanly over Phase 7 wrapper.
do $$
begin
  if to_regprocedure('pokam_private.pokam_v7(text,jsonb)') is null then
    alter function public.pokam(text,jsonb) rename to pokam_v7;
    alter function public.pokam_v7(text,jsonb) set schema pokam_private;
    revoke all on function pokam_private.pokam_v7(text,jsonb) from public, anon, authenticated;
  end if;
end;
$$;

create or replace function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  stamp timestamptz := now();
  profile pokam_private.profiles;
  ap pokam_private.availability_prefs;
  enabled boolean;
  dur_h int;
  acts text[];
  langs text[];
  rad_km int;
  m_cost text;
  opt_in boolean;
  exp timestamptz;
  origin extensions.geography;
  result jsonb;
begin
  if uid is null then raise exception 'Sign in first.'; end if;

  if action = 'set_availability' then
    perform pg_advisory_xact_lock(842316);
    select * into profile from pokam_private.profiles where id = uid;
    if profile.id is null or profile.banned then
      raise exception 'Account unavailable.';
    end if;
    enabled := coalesce((data->>'enabled')::boolean, false);
    dur_h := coalesce((data->>'duration_hours')::int, 2);
    if dur_h not in (1, 2, 4) then
      raise exception 'Choose 1, 2, or 4 hours.';
    end if;
    rad_km := coalesce((data->>'radius_km')::int, 5);
    if rad_km < 1 or rad_km > 50 then
      raise exception 'Choose a travel radius between 1 and 50 km.';
    end if;
    m_cost := coalesce(nullif(data->>'max_cost', ''), '300_plus');
    if m_cost not in ('free','under_100','100_300','300_plus') then
      raise exception 'Choose a valid budget.';
    end if;
    opt_in := coalesce((data->>'invite_opt_in')::boolean, true);

    if data ? 'activities' and jsonb_typeof(data->'activities') = 'array' then
      select coalesce(array_agg(distinct a), array['chai','study','beach']) into acts
        from jsonb_array_elements_text(data->'activities') a
        where a in ('chai','turf','study','ride','beach','indoor','festival','monsoon');
      if cardinality(acts) = 0 then acts := array['chai','study','beach']; end if;
    else
      acts := array['chai','study','beach'];
    end if;

    if data ? 'languages' and jsonb_typeof(data->'languages') = 'array' then
      select coalesce(array_agg(distinct l), array['en','ml']) into langs
        from jsonb_array_elements_text(data->'languages') l
        where l in ('en','ml');
      if cardinality(langs) = 0 then langs := array['en','ml']; end if;
    else
      langs := array['en','ml'];
    end if;

    exp := case when enabled then stamp + make_interval(hours => dur_h) else null end;

    insert into pokam_private.availability_prefs(
      user_id, duration_hours, activities, languages, radius_km, max_cost, invite_opt_in, expires_at, updated_at
    ) values (
      uid, dur_h, acts, langs, rad_km, m_cost, opt_in, exp, stamp
    )
    on conflict (user_id) do update set
      duration_hours = excluded.duration_hours,
      activities = excluded.activities,
      languages = excluded.languages,
      radius_km = excluded.radius_km,
      max_cost = excluded.max_cost,
      invite_opt_in = excluded.invite_opt_in,
      expires_at = excluded.expires_at,
      updated_at = stamp;

    -- Keep legacy profiles.free_until in sync (only when opted in to invites).
    update pokam_private.profiles
      set free_until = case when enabled and opt_in then exp else null end
      where id = uid;

    return jsonb_build_object('expires_at', exp, 'enabled', enabled);
  end if;

  if action = 'availability_matches' then
    select * into profile from pokam_private.profiles where id = uid;
    if profile.id is null or profile.banned then
      raise exception 'Account unavailable.';
    end if;
    select * into ap from pokam_private.availability_prefs where user_id = uid;
    origin := extensions.st_setsrid(
      extensions.st_makepoint(coalesce(profile.location_lng, 76.3419), coalesce(profile.location_lat, 10.0159)),
      4326
    )::extensions.geography;

    return jsonb_build_object(
      'matches', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', p.id,
          'title', p.title,
          'category', p.category,
          'area_name', p.area_name,
          'starts_at', p.starts_at,
          'plan_type', p.plan_type,
          'estimated_cost', p.estimated_cost,
          'capacity_unlimited', p.capacity_unlimited,
          'max_spots', p.max_spots,
          'joined', pokam_private.joined(p.id),
          'distance_km', round((extensions.st_distance(p.location, origin) / 1000.0)::numeric, 1)
        ) order by p.starts_at asc, extensions.st_distance(p.location, origin) asc), '[]')
        from pokam_private.plans p
        join pokam_private.profiles host on host.id = p.host_id
        where not p.hidden
          and p.cancelled_at is null
          and p.completed_at is null
          and not host.banned
          and p.host_id <> uid
          and not pokam_private.blocked(uid, p.host_id)
          and p.visibility = 'public'
          and p.starts_at > stamp
          and p.starts_at <= coalesce(ap.expires_at, stamp + interval '4 hours')
          and (p.capacity_unlimited or pokam_private.joined(p.id) < p.max_spots)
          and (p.eligibility = 'everyone'
            or (p.eligibility = 'women_only' and profile.gender = 'female')
            or (p.eligibility = 'adults_only' and not profile.is_minor)
            or (p.eligibility = 'youth_only' and profile.is_minor))
          and not exists (
            select 1 from pokam_private.members m where m.plan_id = p.id and m.user_id = uid
          )
          and (ap.user_id is null or p.category = any(ap.activities))
          and (ap.user_id is null or p.languages && ap.languages)
          and (ap.user_id is null or pokam_private.cost_rank(p.estimated_cost) <= pokam_private.cost_rank(ap.max_cost))
          and extensions.st_dwithin(p.location, origin, coalesce(ap.radius_km, 5) * 1000.0)
        limit 20
      )
    );
  end if;

  result := pokam_private.pokam_v7(action, data);

  if action = 'home' then
    return result || jsonb_build_object(
      'smart_availability_enabled', true,
      'availability', (
        select case when a.user_id is not null then jsonb_build_object(
          'duration_hours', a.duration_hours,
          'activities', to_jsonb(a.activities),
          'languages', to_jsonb(a.languages),
          'radius_km', a.radius_km,
          'max_cost', a.max_cost,
          'invite_opt_in', a.invite_opt_in,
          'expires_at', a.expires_at
        ) end
        from pokam_private.availability_prefs a where a.user_id = uid
      )
    );
  end if;

  return result;
end;
$$;
revoke all on function public.pokam(text,jsonb) from public, anon, authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;
