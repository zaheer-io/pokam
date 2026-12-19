-- Phase 7: Open/Closed plans, separate visibility, flexible capacity & eligibility,
-- removal of 7-day late-night & 48h scheduling blocks, age-appropriate safety tiers,
-- saved user location, and creator complete_plan action.

-- 1. User profile: saved location & age-appropriate safety tier
alter table pokam_private.profiles
  add column if not exists is_minor boolean not null default false,
  add column if not exists parental_consent_at timestamptz,
  add column if not exists location_lat float8,
  add column if not exists location_lng float8,
  add column if not exists locality text check (locality is null or length(locality) <= 80),
  add column if not exists state text check (state is null or length(state) <= 80),
  add column if not exists country text check (country is null or length(country) <= 80);

-- 2. Plans: Open/Closed participation, separate visibility, unlimited/fixed capacity,
--    dynamic eligibility, additional instructions, and completion tracking.
alter table pokam_private.plans
  drop constraint if exists plans_max_spots_check,
  drop constraint if exists plans_min_le_max_spots;

alter table pokam_private.plans
  alter column max_spots drop not null;

alter table pokam_private.plans
  add column if not exists plan_type text not null default 'open'
    check (plan_type in ('open','closed')),
  add column if not exists visibility text not null default 'public'
    check (visibility in ('public','unlisted')),
  add column if not exists capacity_unlimited boolean not null default false,
  add column if not exists eligibility text not null default 'everyone'
    check (eligibility in ('everyone','women_only','adults_only','youth_only')),
  add column if not exists additional_instructions text
    check (additional_instructions is null or length(additional_instructions) <= 400),
  add column if not exists completed_at timestamptz;

-- Backfill existing plans so plan_type & eligibility match legacy join_mode & women_only.
update pokam_private.plans
  set plan_type = case when join_mode = 'approval' then 'closed' else 'open' end,
      eligibility = case when women_only then 'women_only' else 'everyone' end
  where plan_type = 'open' and (join_mode = 'approval' or women_only);

alter table pokam_private.plans
  add constraint plans_capacity_check check (
    capacity_unlimited or (max_spots is not null and max_spots between 2 and 500)
  );

-- Update plan_status helper to respect completed_at.
create or replace function pokam_private.plan_status(p pokam_private.plans) returns text
language sql stable set search_path = '' as $$
  select case
    when p.cancelled_at is not null then 'cancelled'
    when p.completed_at is not null then 'completed'
    when p.hidden then 'hidden'
    when now() >= p.starts_at + make_interval(mins => p.duration_minutes) then 'completed'
    when now() >= p.starts_at then 'in_progress'
    else 'published'
  end;
$$;
revoke all on function pokam_private.plan_status(pokam_private.plans) from public, anon, authenticated;

-- Layer Phase 7 wrapper over pokam_v5 so legacy actions keep working while
-- save_profile, create, edit_plan, join, decide, complete_plan, and save_location
-- enforce the new flexible urban-lifestyle & safety-tier rules directly.
do $$
begin
  if to_regprocedure('pokam_private.pokam_v6(text,jsonb)') is null then
    alter function public.pokam(text,jsonb) rename to pokam_v6;
    alter function public.pokam_v6(text,jsonb) set schema pokam_private;
    revoke all on function pokam_private.pokam_v6(text,jsonb) from public, anon, authenticated;
  end if;
end;
$$;

create or replace function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  today date := (now() at time zone 'Asia/Kolkata')::date;
  stamp timestamptz := now();
  profile pokam_private.profiles;
  plan pokam_private.plans;
  pid uuid := nullif(data->>'plan_id', '')::uuid;
  target uuid := nullif(data->>'user_id', '')::uuid;
  started timestamptz;
  dur int;
  unlimited boolean;
  max_s int;
  min_p int;
  p_type text;
  p_vis text;
  p_elig text;
  p_jmode text;
  p_women boolean;
  p_desc text;
  p_instr text;
  p_cost text;
  p_pay text;
  p_level text;
  p_langs text[];
  age_year int;
  born date;
  minor_flag boolean;
  choices text[];
  result jsonb;
  overlap boolean := false;
  material boolean := false;
  new_area text;
  new_place text;
  cur_joined int;
begin
  if uid is null then raise exception 'Sign in first.'; end if;

  -- Age-appropriate profile setup (removes blanket 18+ block; applies safety tiers).
  if action = 'save_profile' then
    perform pg_advisory_xact_lock(842316);
    age_year := (data->>'birth_year')::int;
    if age_year is null or age_year < 1900 or age_year > extract(year from today)::int - 13 then
      raise exception 'Enter a valid birth year (minimum age 13).';
    end if;
    minor_flag := age_year > extract(year from today)::int - 18;
    if age_year = extract(year from today)::int - 18 then
      born := nullif(data->>'eligibility_date', '')::date;
      if born is not null and extract(year from born)::int = age_year then
        minor_flag := born > (today - interval '18 years')::date;
      end if;
    end if;
    if minor_flag and data->>'parental_consent' is distinct from 'true' then
      raise exception 'Parental or guardian consent is required for users under 18.';
    end if;
    select array_agg(distinct choice) into choices from jsonb_array_elements_text(data->'interests') choice;
    if cardinality(choices) is distinct from 3 or not choices <@ array['chai','turf','study','ride','beach','indoor','festival','monsoon'] then
      raise exception 'Choose exactly three interests.';
    end if;
    insert into pokam_private.profiles(
      id, name, birth_year, gender, city, interests, is_minor, parental_consent_at
    ) values (
      uid, trim(data->>'name'), age_year, data->>'gender', trim(data->>'city'), choices,
      minor_flag, case when minor_flag then stamp else null end
    )
    on conflict (id) do update set
      name = excluded.name,
      birth_year = excluded.birth_year,
      gender = excluded.gender,
      city = excluded.city,
      interests = excluded.interests,
      is_minor = excluded.is_minor,
      parental_consent_at = coalesce(pokam_private.profiles.parental_consent_at, excluded.parental_consent_at);
    return jsonb_build_object('is_minor', minor_flag);
  end if;

  if action = 'save_location' then
    perform pg_advisory_xact_lock(842316);
    if (data->>'lat')::float8 not between -90 and 90 or (data->>'lng')::float8 not between -180 and 180 then
      raise exception 'Choose a valid location.';
    end if;
    update pokam_private.profiles
      set location_lat = (data->>'lat')::float8,
          location_lng = (data->>'lng')::float8,
          city = coalesce(nullif(trim(data->>'city'), ''), city),
          locality = nullif(left(trim(coalesce(data->>'locality', '')), 80), ''),
          state = nullif(left(trim(coalesce(data->>'state', '')), 80), ''),
          country = nullif(left(trim(coalesce(data->>'country', '')), 80), '')
      where id = uid;
    if not found then raise exception 'Complete your profile first.'; end if;
    return '{}';
  end if;

  if action in ('create','edit_plan','join','decide','complete_plan') then
    perform pg_advisory_xact_lock(842316);
    select * into profile from pokam_private.profiles where id = uid;
    if profile.id is null or profile.banned then
      raise exception 'Account unavailable.';
    end if;

    if action = 'create' then
      started := (data->>'starts_at')::timestamptz;
      if started is null or started <= stamp then
        raise exception 'Choose a start time in the future.';
      end if;
      dur := coalesce((data->>'duration_minutes')::int, 90);
      if dur < 15 or dur > 720 then
        raise exception 'Choose a duration between 15 minutes and 12 hours.';
      end if;
      p_type := coalesce(nullif(data->>'plan_type', ''), case when data->>'join_mode' = 'approval' then 'closed' else 'open' end);
      if p_type not in ('open','closed') then raise exception 'Choose Open or Closed plan.'; end if;
      p_jmode := case when p_type = 'closed' then 'approval' else 'open' end;
      p_vis := coalesce(nullif(data->>'visibility', ''), 'public');
      if p_vis not in ('public','unlisted') then raise exception 'Choose a valid visibility.'; end if;
      p_elig := coalesce(nullif(data->>'eligibility', ''), case when data->>'women_only' = 'true' then 'women_only' else 'everyone' end);
      if p_elig not in ('everyone','women_only','adults_only','youth_only') then
        raise exception 'Choose a valid eligibility.';
      end if;
      p_women := (p_elig = 'women_only');
      if profile.is_minor and p_elig = 'adults_only' then
        raise exception 'Minors cannot host adults-only plans.';
      end if;
      if not profile.is_minor and p_elig = 'youth_only' then
        raise exception 'Adults cannot host youth-only plans.';
      end if;
      unlimited := coalesce((data->>'capacity_unlimited')::boolean, false);
      max_s := case when unlimited then null else coalesce((data->>'max_spots')::int, 4) end;
      if not unlimited and (max_s < 2 or max_s > 500) then
        raise exception 'Participant capacity must be between 2 and 500.';
      end if;
      min_p := coalesce((data->>'min_participants')::int, 2);
      if not unlimited and min_p > max_s then min_p := max_s; end if;
      if (data->>'lat')::float8 not between -90 and 90 or (data->>'lng')::float8 not between -180 and 180 then
        raise exception 'Choose a valid area pin.';
      end if;
      p_desc := nullif(left(trim(coalesce(data->>'description', '')), 400), '');
      p_instr := nullif(left(trim(coalesce(data->>'additional_instructions', '')), 400), '');
      p_cost := coalesce(nullif(data->>'estimated_cost', ''), 'free');
      p_pay := coalesce(nullif(data->>'payment_arrangement', ''), 'own');
      p_level := coalesce(nullif(data->>'activity_level', ''), 'casual');
      if data ? 'languages' and jsonb_typeof(data->'languages') = 'array' then
        select coalesce(array_agg(distinct l), array['en','ml']) into p_langs
          from jsonb_array_elements_text(data->'languages') l where l in ('en','ml');
        if cardinality(p_langs) = 0 then p_langs := array['en','ml']; end if;
      else
        p_langs := array['en','ml'];
      end if;

      -- No 7-day account restriction for late-night or spontaneous plans.
      overlap := pokam_private.has_overlap(uid, started, started + make_interval(mins => dur), null);
      insert into pokam_private.plans(
        host_id, title, description, category, area_name, exact_place, location,
        starts_at, duration_minutes, max_spots, min_participants, capacity_unlimited,
        join_mode, plan_type, visibility, women_only, eligibility,
        additional_instructions, estimated_cost, payment_arrangement, languages, activity_level
      ) values (
        uid, trim(data->>'title'), p_desc, data->>'category',
        trim(data->>'area_name'), trim(data->>'exact_place'),
        extensions.st_setsrid(extensions.st_makepoint((data->>'lng')::float8, (data->>'lat')::float8), 4326)::extensions.geography,
        started, dur, max_s, min_p, unlimited,
        p_jmode, p_type, p_vis, p_women, p_elig,
        p_instr, p_cost, p_pay, p_langs, p_level
      ) returning id into pid;
      return jsonb_build_object('plan_id', pid, 'overlap_warning', overlap);
    end if;

    select * into plan from pokam_private.plans
      where id = pid and not hidden and cancelled_at is null;
    if plan.id is null or pokam_private.blocked(uid, plan.host_id) then
      raise exception 'This plan is unavailable.';
    end if;

    if action = 'complete_plan' then
      if plan.host_id <> uid then raise exception 'Only the host can complete this plan.'; end if;
      update pokam_private.plans
        set completed_at = coalesce(completed_at, stamp), updated_at = stamp
        where id = pid;
      return '{}';
    end if;

    if action = 'edit_plan' then
      if plan.host_id <> uid or plan.completed_at is not null then
        raise exception 'This plan can no longer be edited.';
      end if;
      started := coalesce((data->>'starts_at')::timestamptz, plan.starts_at);
      if started <= stamp then raise exception 'Choose a start time in the future.'; end if;
      dur := coalesce((data->>'duration_minutes')::int, plan.duration_minutes);
      p_type := coalesce(nullif(data->>'plan_type', ''), case when data ? 'join_mode' then case when data->>'join_mode' = 'approval' then 'closed' else 'open' end else plan.plan_type end);
      p_jmode := case when p_type = 'closed' then 'approval' else 'open' end;
      p_vis := coalesce(nullif(data->>'visibility', ''), plan.visibility);
      p_elig := coalesce(nullif(data->>'eligibility', ''), case when data ? 'women_only' then case when data->>'women_only' = 'true' then 'women_only' else 'everyone' end else plan.eligibility end);
      p_women := (p_elig = 'women_only');
      unlimited := coalesce((data->>'capacity_unlimited')::boolean, plan.capacity_unlimited);
      cur_joined := pokam_private.joined(pid);
      max_s := case when unlimited then null else coalesce((data->>'max_spots')::int, plan.max_spots, greatest(cur_joined, 2)) end;
      if not unlimited and (max_s < 2 or max_s > 500 or max_s < cur_joined) then
        raise exception 'Capacity cannot be smaller than current confirmed participants.';
      end if;
      new_area := coalesce(nullif(trim(data->>'area_name'), ''), plan.area_name);
      new_place := coalesce(nullif(trim(data->>'exact_place'), ''), plan.exact_place);
      material := (started <> plan.starts_at) or (new_area <> plan.area_name)
        or (new_place <> plan.exact_place) or (dur <> plan.duration_minutes);
      overlap := pokam_private.has_overlap(uid, started, started + make_interval(mins => dur), pid);

      update pokam_private.plans
        set title = coalesce(nullif(trim(data->>'title'), ''), title),
            description = case when data ? 'description' then nullif(left(trim(coalesce(data->>'description', '')), 400), '') else description end,
            category = coalesce(nullif(data->>'category', ''), category),
            area_name = new_area,
            exact_place = new_place,
            starts_at = started,
            duration_minutes = dur,
            max_spots = max_s,
            capacity_unlimited = unlimited,
            join_mode = p_jmode,
            plan_type = p_type,
            visibility = p_vis,
            women_only = p_women,
            eligibility = p_elig,
            additional_instructions = case when data ? 'additional_instructions' then nullif(left(trim(coalesce(data->>'additional_instructions', '')), 400), '') else additional_instructions end,
            estimated_cost = coalesce(nullif(data->>'estimated_cost', ''), estimated_cost),
            payment_arrangement = coalesce(nullif(data->>'payment_arrangement', ''), payment_arrangement),
            activity_level = coalesce(nullif(data->>'activity_level', ''), activity_level),
            material_change_at = case
              when material and exists(select 1 from pokam_private.members where plan_id = pid and status = 'approved')
              then stamp else material_change_at end,
            updated_at = stamp
        where id = pid;
      if material then
        update pokam_private.members set reconfirmed_at = null
          where plan_id = pid and status = 'approved';
      end if;
      return jsonb_build_object('material_change', material, 'overlap_warning', overlap);
    end if;

    if action = 'join' then
      if plan.host_id = uid or plan.completed_at is not null or plan.starts_at <= stamp then
        raise exception 'This plan can no longer be joined.';
      end if;
      if not plan.capacity_unlimited and pokam_private.joined(pid) >= plan.max_spots then
        raise exception 'This plan is full.';
      end if;
      if plan.eligibility = 'women_only' and profile.gender <> 'female' then
        raise exception 'This plan is women only.';
      end if;
      if plan.eligibility = 'adults_only' and profile.is_minor then
        raise exception 'This plan is restricted to adults.';
      end if;
      if plan.eligibility = 'youth_only' and not profile.is_minor then
        raise exception 'This plan is restricted to youth participants.';
      end if;
      if exists (select 1 from pokam_private.members where plan_id = pid and user_id = uid) then
        raise exception 'You already have a membership or request for this plan.';
      end if;
      overlap := pokam_private.has_overlap(uid, plan.starts_at, plan.starts_at + make_interval(mins => plan.duration_minutes), pid);
      insert into pokam_private.members(plan_id, user_id, status)
        values (pid, uid, case
          when plan.plan_type = 'open' or exists (select 1 from pokam_private.invites where plan_id = pid and user_id = uid)
          then 'approved' else 'requested' end)
        on conflict do nothing;
      if plan.plan_type = 'closed' then
        perform pokam_private.enqueue_notification(
          plan.host_id, 'join_request', pid,
          'New join request',
          'Someone requested to join ' || plan.title || '.',
          'join_req:' || pid::text || ':' || uid::text
        );
      end if;
      return jsonb_build_object('overlap_warning', overlap);
    end if;

    if action = 'decide' then
      if plan.host_id <> uid or plan.completed_at is not null or target is null or pokam_private.blocked(uid, target) then
        raise exception 'This request is unavailable.';
      end if;
      if data->>'approve' = 'true' and not plan.capacity_unlimited and pokam_private.joined(pid) >= plan.max_spots then
        raise exception 'This plan is full.';
      end if;
      update pokam_private.members
        set status = case when data->>'approve' = 'true' then 'approved' else 'rejected' end
        where plan_id = pid and user_id = target and status = 'requested';
      if not found then raise exception 'This request is unavailable.'; end if;
      perform pokam_private.enqueue_notification(
        target,
        case when data->>'approve' = 'true' then 'join_approved' else 'join_declined' end,
        pid,
        case when data->>'approve' = 'true' then 'Request approved' else 'Request updated' end,
        case when data->>'approve' = 'true'
          then 'You are in for ' || plan.title || '. Open Pokam for details.'
          else 'Your request for ' || plan.title || ' was declined.' end,
        'decide:' || pid::text || ':' || target::text
      );
      return '{}';
    end if;
  end if;

  result := pokam_private.pokam_v6(action, data);

  if action = 'home' then
    return result || jsonb_build_object(
      'flexible_plans', true,
      'user_location', (
        select case when p.location_lat is not null then jsonb_build_object(
          'lat', p.location_lat, 'lng', p.location_lng,
          'city', p.city, 'locality', p.locality, 'state', p.state, 'country', p.country
        ) end
        from pokam_private.profiles p where p.id = uid
      ),
      'plans', (
        select coalesce(jsonb_agg(
          elem.item || jsonb_build_object(
            'plan_type', p.plan_type,
            'visibility', p.visibility,
            'capacity_unlimited', p.capacity_unlimited,
            'eligibility', p.eligibility,
            'additional_instructions', p.additional_instructions,
            'completed_at', p.completed_at,
            'lifecycle_status', pokam_private.plan_status(p)
          ) order by elem.ord
        ), '[]')
        from jsonb_array_elements(coalesce(result->'plans', '[]')) with ordinality as elem(item, ord)
        join pokam_private.plans p on p.id = (elem.item->>'id')::uuid
      )
    );
  end if;

  return result;
end;
$$;
revoke all on function public.pokam(text,jsonb) from public, anon, authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;
