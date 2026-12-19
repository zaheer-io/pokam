-- Phase 1 (P0): Complete plan lifecycle — edit/reschedule, member removal with reason,
-- material-change reconfirmation, duration/min participants, and overlap warning.

alter table pokam_private.plans
  add column if not exists duration_minutes int not null default 90
    check (duration_minutes between 15 and 720),
  add column if not exists min_participants int not null default 2
    check (min_participants between 2 and 8),
  add column if not exists material_change_at timestamptz,
  add column if not exists updated_at timestamptz not null default now();

alter table pokam_private.plans
  drop constraint if exists plans_min_le_max_spots;
alter table pokam_private.plans
  add constraint plans_min_le_max_spots check (min_participants <= max_spots);

alter table pokam_private.members
  drop constraint if exists members_status_check;
alter table pokam_private.members
  add constraint members_status_check
    check (status in ('requested','approved','rejected','withdrawn','removed'));

alter table pokam_private.members
  add column if not exists removed_reason text
    check (removed_reason is null or length(removed_reason) <= 200),
  add column if not exists reconfirmed_at timestamptz;

create function pokam_private.plan_status(p pokam_private.plans) returns text
language sql stable set search_path = '' as $$
  select case
    when p.cancelled_at is not null then 'cancelled'
    when p.hidden then 'hidden'
    when now() >= p.starts_at + make_interval(mins => p.duration_minutes) then 'completed'
    when now() >= p.starts_at then 'in_progress'
    else 'published'
  end;
$$;
revoke all on function pokam_private.plan_status(pokam_private.plans) from public, anon, authenticated;

create function pokam_private.has_overlap(
  uid uuid,
  start_at timestamptz,
  end_at timestamptz,
  exclude_pid uuid default null
) returns boolean
language sql stable set search_path = '' as $$
  select exists (
    select 1
    from pokam_private.plans p
    left join pokam_private.members m on m.plan_id = p.id and m.user_id = uid
    where not p.hidden
      and p.cancelled_at is null
      and (exclude_pid is null or p.id <> exclude_pid)
      and (p.host_id = uid or m.status = 'approved')
      and p.starts_at < end_at
      and (p.starts_at + make_interval(mins => p.duration_minutes)) > start_at
  );
$$;
revoke all on function pokam_private.has_overlap(uuid, timestamptz, timestamptz, uuid) from public, anon, authenticated;

create or replace function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  today date := (now() at time zone 'Asia/Kolkata')::date;
  stamp timestamptz := now();
  born date;
  pid uuid;
  target uuid;
  result jsonb;
  plan pokam_private.plans;
  profile pokam_private.profiles;
  account_created timestamptz;
  started timestamptz;
  dur int;
  min_p int;
  max_s int;
  new_title text;
  new_cat text;
  new_area text;
  new_place text;
  new_join_mode text;
  new_women boolean;
  hour_ist int;
  material boolean;
  reason_txt text;
  overlap boolean := false;
begin
  if uid is null then raise exception 'Sign in first.'; end if;

  if action = 'save_profile' and (data->>'birth_year')::int = extract(year from today)::int - 18 then
    born := (data->>'eligibility_date')::date;
    if born is null or extract(year from born)::int <> (data->>'birth_year')::int
      or born > (today - interval '18 years')::date then
      raise exception 'You must have reached your eighteenth birthday.';
    end if;
  end if;

  if action in ('cancel','withdraw','edit_plan','remove_member','reconfirm') then
    perform pg_advisory_xact_lock(842316);
    select * into profile from pokam_private.profiles where id = uid;
    if profile.id is null or profile.banned then
      raise exception 'Account unavailable.';
    end if;
    pid := nullif(data->>'plan_id', '')::uuid;

    if action = 'cancel' then
      update pokam_private.plans
        set cancelled_at = coalesce(cancelled_at, stamp), hidden = true, updated_at = stamp
        where id = pid and host_id = uid
          and (cancelled_at is not null or (starts_at > stamp and not hidden));
      if not found then raise exception 'This action is unavailable.'; end if;
      return '{}';
    end if;

    if action = 'withdraw' then
      update pokam_private.members m set status = 'withdrawn'
        from pokam_private.plans p
        where m.plan_id = pid and m.user_id = uid and p.id = pid and p.starts_at > stamp
          and m.status in ('approved','requested','withdrawn');
      if not found then raise exception 'This action is unavailable.'; end if;
      return '{}';
    end if;

    select * into plan from pokam_private.plans
      where id = pid and not hidden and cancelled_at is null;
    if plan.id is null then raise exception 'This plan is unavailable.'; end if;

    if action = 'edit_plan' then
      if plan.host_id <> uid or plan.starts_at <= stamp then
        raise exception 'This plan can no longer be edited.';
      end if;
      new_title := coalesce(nullif(trim(data->>'title'), ''), plan.title);
      new_cat := coalesce(nullif(data->>'category', ''), plan.category);
      new_area := coalesce(nullif(trim(data->>'area_name'), ''), plan.area_name);
      new_place := coalesce(nullif(trim(data->>'exact_place'), ''), plan.exact_place);
      started := coalesce((data->>'starts_at')::timestamptz, plan.starts_at);
      dur := coalesce((data->>'duration_minutes')::int, plan.duration_minutes);
      max_s := coalesce((data->>'max_spots')::int, plan.max_spots);
      min_p := coalesce((data->>'min_participants')::int, least(plan.min_participants, max_s));
      new_join_mode := coalesce(nullif(data->>'join_mode', ''), plan.join_mode);
      new_women := coalesce((data->>'women_only')::boolean, plan.women_only);

      if started <= stamp or started > stamp + interval '48 hours' then
        raise exception 'Choose a start in the next 48 hours.';
      end if;
      if dur < 15 or dur > 720 then
        raise exception 'Choose a duration between 15 minutes and 12 hours.';
      end if;
      if max_s < 2 or max_s > 8 or max_s < pokam_private.joined(pid) then
        raise exception 'Group size cannot be smaller than current approved members.';
      end if;
      if min_p < 2 or min_p > max_s then
        raise exception 'Minimum participants must be between 2 and the group size.';
      end if;
      select created_at into account_created from auth.users where id = uid;
      hour_ist := extract(hour from started at time zone 'Asia/Kolkata');
      if (new_women or hour_ist >= 22 or hour_ist < 6)
        and (stamp - account_created < interval '7 days' or coalesce(profile.score, 100) < 60) then
        raise exception 'Women-only and late-night plans require a seven-day account and a reliable show-up score.';
      end if;

      material := (started <> plan.starts_at)
        or (new_area <> plan.area_name)
        or (new_place <> plan.exact_place)
        or (dur <> plan.duration_minutes);

      overlap := pokam_private.has_overlap(uid, started, started + make_interval(mins => dur), pid);

      update pokam_private.plans
        set title = new_title,
            category = new_cat,
            area_name = new_area,
            exact_place = new_place,
            starts_at = started,
            duration_minutes = dur,
            max_spots = max_s,
            min_participants = min_p,
            join_mode = new_join_mode,
            women_only = new_women,
            material_change_at = case
              when material and exists(select 1 from pokam_private.members where plan_id = pid and status = 'approved')
              then stamp else material_change_at end,
            updated_at = stamp
        where id = pid;

      if material then
        update pokam_private.members
          set reconfirmed_at = null
          where plan_id = pid and status = 'approved';
      end if;

      return jsonb_build_object(
        'material_change', material,
        'overlap_warning', overlap
      );
    end if;

    if action = 'remove_member' then
      target := nullif(data->>'user_id', '')::uuid;
      if plan.host_id <> uid or plan.starts_at <= stamp or target is null or target = uid then
        raise exception 'This action is unavailable.';
      end if;
      reason_txt := nullif(left(trim(coalesce(data->>'reason', '')), 200), '');
      update pokam_private.members
        set status = 'removed', removed_reason = reason_txt, reconfirmed_at = null
        where plan_id = pid and user_id = target and status in ('approved','requested');
      if not found then raise exception 'This member is unavailable.'; end if;
      delete from pokam_private.invites where plan_id = pid and user_id = target;
      return '{}';
    end if;

    if action = 'reconfirm' then
      if plan.starts_at <= stamp then
        raise exception 'This plan can no longer be reconfirmed.';
      end if;
      update pokam_private.members
        set reconfirmed_at = stamp
        where plan_id = pid and user_id = uid and status = 'approved';
      if not found then raise exception 'This action is unavailable.'; end if;
      return '{}';
    end if;
  end if;

  if action = 'create' then
    dur := coalesce((data->>'duration_minutes')::int, 90);
    max_s := (data->>'max_spots')::int;
    min_p := coalesce((data->>'min_participants')::int, 2);
    if dur < 15 or dur > 720 then
      raise exception 'Choose a duration between 15 minutes and 12 hours.';
    end if;
    if min_p < 2 or min_p > max_s then
      raise exception 'Minimum participants must be between 2 and the group size.';
    end if;
    started := (data->>'starts_at')::timestamptz;
    overlap := started is not null and pokam_private.has_overlap(uid, started, started + make_interval(mins => dur), null);
    result := pokam_private.pokam(action, data - 'eligibility_date' - 'duration_minutes' - 'min_participants');
    update pokam_private.plans
      set duration_minutes = dur, min_participants = min_p
      where id = (
        select id from pokam_private.plans
        where host_id = uid and starts_at = started and title = trim(data->>'title')
        order by created_at desc limit 1
      );
    return result || jsonb_build_object('overlap_warning', overlap);
  end if;

  if action = 'join' then
    pid := nullif(data->>'plan_id', '')::uuid;
    select * into plan from pokam_private.plans where id = pid and not hidden and cancelled_at is null;
    if plan.id is not null then
      overlap := pokam_private.has_overlap(uid, plan.starts_at, plan.starts_at + make_interval(mins => plan.duration_minutes), pid);
    end if;
    result := pokam_private.pokam(action, data - 'eligibility_date');
    return result || jsonb_build_object('overlap_warning', overlap);
  end if;

  result := pokam_private.pokam(action, data - 'eligibility_date');

  if action = 'home' then
    return result || jsonb_build_object(
      'lifecycle_enabled', true,
      'lifecycle_v2', true,
      'cancellations', (
        select coalesce(jsonb_agg(jsonb_build_object('id', c.id, 'title', c.title) order by c.cancelled_at desc), '[]')
        from (
          select p.id, p.title, p.cancelled_at from pokam_private.plans p
          where p.cancelled_at > now() - interval '7 days'
            and not pokam_private.blocked(uid, p.host_id)
            and (p.host_id = uid or exists (
              select 1 from pokam_private.members m
              where m.plan_id = p.id and m.user_id = uid and m.status in ('approved','requested')
            ))
          order by p.cancelled_at desc limit 50
        ) c
      ),
      'plans', (
        select coalesce(jsonb_agg(
          item || jsonb_build_object(
            'lifecycle_status', pokam_private.plan_status(p),
            'duration_minutes', p.duration_minutes,
            'min_participants', p.min_participants,
            'material_change_at', p.material_change_at,
            'needs_reconfirm', (
              p.host_id <> uid
              and mine.status = 'approved'
              and p.material_change_at is not null
              and (mine.reconfirmed_at is null or mine.reconfirmed_at < p.material_change_at)
              and p.starts_at > now()
            ),
            'removed_reason', case when mine.status = 'removed' then mine.removed_reason end
          ) order by elem.ord
        ), '[]')
        from jsonb_array_elements(coalesce(result->'plans', '[]')) with ordinality as elem(item, ord)
        join pokam_private.plans p on p.id = (elem.item->>'id')::uuid
        left join pokam_private.members mine on mine.plan_id = p.id and mine.user_id = uid
      )
    );
  end if;

  return result;
end;
$$;

revoke all on function public.pokam(text,jsonb) from public, anon, authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;
