-- Fix #5 ("Unknown Pokam action" on save_location) and #4 (remove 18+ restriction).
-- Fully self-contained and safe to run even if earlier optional migrations were skipped.

alter table pokam_private.profiles
  add column if not exists is_minor boolean not null default false,
  add column if not exists parental_consent_at timestamptz,
  add column if not exists location_lat float8,
  add column if not exists location_lng float8,
  add column if not exists locality text check (locality is null or length(locality) <= 80),
  add column if not exists state text check (state is null or length(state) <= 80),
  add column if not exists country text check (country is null or length(country) <= 80);

alter table pokam_private.profiles
  alter column birth_year drop not null;

do $$
begin
  if to_regprocedure('pokam_private.pokam_before_open_access(text,jsonb)') is null then
    alter function public.pokam(text,jsonb) rename to pokam_before_open_access;
    alter function public.pokam_before_open_access(text,jsonb) set schema pokam_private;
    revoke all on function pokam_private.pokam_before_open_access(text,jsonb) from public, anon, authenticated;
  end if;
end;
$$;

create or replace function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  p_name text;
  p_city text;
  p_gender text;
  p_year int;
  choices text[];
  lat numeric;
  lng numeric;
  result jsonb;
  saved_loc jsonb;
begin
  if uid is null then raise exception 'Sign in first.'; end if;

  if action = 'home' then
    result := pokam_private.pokam_before_open_access(action, data);
    select case when p.location_lat is not null and p.location_lng is not null then
      jsonb_build_object(
        'lat', p.location_lat,
        'lng', p.location_lng,
        'city', coalesce(p.city, ''),
        'locality', coalesce(p.locality, ''),
        'state', coalesce(p.state, ''),
        'country', coalesce(p.country, '')
      )
    end into saved_loc
    from pokam_private.profiles p
    where p.id = uid;
    if saved_loc is not null then
      result := jsonb_set(result, '{user_location}', saved_loc, true);
    end if;
    return result;
  end if;

  if action = 'save_profile' then
    perform pg_advisory_xact_lock(842316);
    p_name := trim(coalesce(data->>'name', ''));
    p_city := trim(coalesce(data->>'city', ''));
    if p_name = '' or p_city = '' then
      raise exception 'Add your name and city.';
    end if;
    p_gender := coalesce(nullif(data->>'gender', ''), 'unspecified');
    if p_gender not in ('female','male','other','unspecified') then
      p_gender := 'unspecified';
    end if;
    p_year := nullif(data->>'birth_year', '')::int;
    if p_year is not null and (p_year < 1900 or p_year > extract(year from now())::int) then
      p_year := null;
    end if;

    select array_agg(distinct choice) into choices
      from jsonb_array_elements_text(coalesce(data->'interests', '[]'::jsonb)) choice;
    if cardinality(choices) is distinct from 3
      or not choices <@ array['chai','turf','study','ride','beach','indoor','festival','monsoon'] then
      raise exception 'Choose exactly three interests.';
    end if;

    insert into pokam_private.profiles(id, name, birth_year, gender, city, interests, is_minor)
      values (uid, left(p_name, 60), p_year, p_gender, left(p_city, 80), choices, false)
      on conflict (id) do update set
        name = excluded.name,
        birth_year = coalesce(excluded.birth_year, pokam_private.profiles.birth_year),
        gender = excluded.gender,
        city = excluded.city,
        interests = excluded.interests;
    return '{}';
  end if;

  if action = 'save_location' then
    perform pg_advisory_xact_lock(842316);
    lat := (data->>'lat')::numeric;
    lng := (data->>'lng')::numeric;
    if lat is null or lng is null or lat not between -90 and 90 or lng not between -180 and 180 then
      raise exception 'Choose a valid location.';
    end if;
    update pokam_private.profiles
      set location_lat = round(lat, 2)::float8,
          location_lng = round(lng, 2)::float8,
          city = coalesce(nullif(left(trim(coalesce(data->>'city', '')), 80), ''), city),
          locality = nullif(left(trim(coalesce(data->>'locality', '')), 80), ''),
          state = nullif(left(trim(coalesce(data->>'state', '')), 80), ''),
          country = nullif(left(trim(coalesce(data->>'country', '')), 80), '')
      where id = uid;
    if not found then
      raise exception 'Complete your profile first.';
    end if;
    return '{}';
  end if;

  return pokam_private.pokam_before_open_access(action, data);
end;
$$;
revoke all on function public.pokam(text,jsonb) from public, anon, authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;
