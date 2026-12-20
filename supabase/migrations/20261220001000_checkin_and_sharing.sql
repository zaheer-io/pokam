-- Verified Attendance Check-In & Shareable Plan Previews (pokam-imp.md §7.7–§7.8).
-- Short-lived plan-scoped codes prevent replay; public previews never expose
-- exact venues, phones, or private participant details.

create table if not exists pokam_private.checkin_codes (
  plan_id uuid primary key references pokam_private.plans on delete cascade,
  code text not null check (code ~ '^[0-9]{6}$'),
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
alter table pokam_private.checkin_codes enable row level security;

create table if not exists pokam_private.checkins (
  plan_id uuid not null references pokam_private.plans on delete cascade,
  user_id uuid not null references pokam_private.profiles on delete cascade,
  method text not null default 'code' check (method in ('code','manual')),
  verified_at timestamptz not null default now(),
  primary key (plan_id, user_id)
);
alter table pokam_private.checkins enable row level security;

create table if not exists pokam_private.attendance_disputes (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references pokam_private.plans on delete cascade,
  user_id uuid not null references pokam_private.profiles on delete cascade,
  note text not null check (length(note) between 1 and 300),
  status text not null default 'pending' check (status in ('pending','resolved')),
  created_at timestamptz not null default now()
);
alter table pokam_private.attendance_disputes enable row level security;

do $$
begin
  if to_regprocedure('pokam_private.pokam_v8(text,jsonb)') is null then
    alter function public.pokam(text,jsonb) rename to pokam_v8;
    alter function public.pokam_v8(text,jsonb) set schema pokam_private;
    revoke all on function pokam_private.pokam_v8(text,jsonb) from public, anon, authenticated;
  end if;
end;
$$;

create or replace function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  pid uuid := nullif(data->>'plan_id', '')::uuid;
  stamp timestamptz := now();
  plan pokam_private.plans;
  profile pokam_private.profiles;
  cc pokam_private.checkin_codes;
  new_code text;
  submitted text;
  note_txt text;
  result jsonb;
begin
  if uid is null then raise exception 'Sign in first.'; end if;

  if action = 'public_plan_preview' then
    select * into plan from pokam_private.plans where id = pid;
    if plan.id is null or plan.hidden then
      raise exception 'This plan is unavailable.';
    end if;
    return jsonb_build_object(
      'id', plan.id,
      'title', plan.title,
      'category', plan.category,
      'area_name', plan.area_name,
      'starts_at', plan.starts_at,
      'duration_minutes', plan.duration_minutes,
      'plan_type', plan.plan_type,
      'eligibility', plan.eligibility,
      'estimated_cost', plan.estimated_cost,
      'capacity_unlimited', plan.capacity_unlimited,
      'max_spots', plan.max_spots,
      'joined', pokam_private.joined(plan.id),
      'status', pokam_private.plan_status(plan)
    );
  end if;

  if action in ('generate_checkin_code','verify_checkin_code','dispute_attendance') then
    perform pg_advisory_xact_lock(842316);
    select * into profile from pokam_private.profiles where id = uid;
    if profile.id is null or profile.banned then
      raise exception 'Account unavailable.';
    end if;
    select * into plan from pokam_private.plans
      where id = pid and not hidden and cancelled_at is null;
    if plan.id is null then
      raise exception 'This plan is unavailable.';
    end if;

    if action = 'generate_checkin_code' then
      if plan.host_id <> uid then
        raise exception 'Only the host can generate a check-in code.';
      end if;
      if stamp < plan.starts_at - interval '30 minutes'
        or stamp > plan.starts_at + make_interval(mins => plan.duration_minutes + 120) then
        raise exception 'Check-in codes are available from 30 minutes before start until 2 hours after end.';
      end if;
      new_code := lpad((floor(random() * 900000)::int + 100000)::text, 6, '0');
      insert into pokam_private.checkin_codes(plan_id, code, expires_at, created_at)
        values (pid, new_code, stamp + interval '30 minutes', stamp)
        on conflict (plan_id) do update set
          code = excluded.code, expires_at = excluded.expires_at, created_at = stamp;
      return jsonb_build_object('code', new_code, 'expires_at', stamp + interval '30 minutes');
    end if;

    if action = 'verify_checkin_code' then
      if plan.host_id = uid or not exists (
        select 1 from pokam_private.members
        where plan_id = pid and user_id = uid and status = 'approved'
      ) then
        raise exception 'Only confirmed participants can check in.';
      end if;
      submitted := trim(coalesce(data->>'code', ''));
      select * into cc from pokam_private.checkin_codes
        where plan_id = pid and expires_at > stamp;
      if cc.plan_id is null or cc.code <> submitted then
        raise exception 'Invalid or expired check-in code.';
      end if;
      insert into pokam_private.checkins(plan_id, user_id, method, verified_at)
        values (pid, uid, 'code', stamp)
        on conflict (plan_id, user_id) do nothing;
      if not found then
        raise exception 'You have already checked in for this plan.';
      end if;
      return jsonb_build_object('verified', true);
    end if;

    if action = 'dispute_attendance' then
      if plan.host_id <> uid and not exists (
        select 1 from pokam_private.members
        where plan_id = pid and user_id = uid and status = 'approved'
      ) then
        raise exception 'Only participants can submit an attendance dispute.';
      end if;
      note_txt := left(trim(coalesce(data->>'note', '')), 300);
      if note_txt = '' then
        raise exception 'Add a short note explaining the issue.';
      end if;
      insert into pokam_private.attendance_disputes(plan_id, user_id, note)
        values (pid, uid, note_txt);
      return '{}';
    end if;
  end if;

  result := pokam_private.pokam_v8(action, data);

  if action = 'home' then
    return result || jsonb_build_object(
      'checkin_enabled', true,
      'plans', (
        select coalesce(jsonb_agg(
          elem.item || jsonb_build_object(
            'checked_in', exists (
              select 1 from pokam_private.checkins c
              where c.plan_id = p.id and c.user_id = uid
            ),
            'verified_checkins', (
              select count(*)::int from pokam_private.checkins c
              where c.plan_id = p.id
            )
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
