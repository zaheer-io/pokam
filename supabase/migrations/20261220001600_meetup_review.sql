-- Review rollout: consent gate, social profile, optional approval, and interest reminders.
alter table pokam_private.profiles add column if not exists adult_attested_at timestamptz;
alter table pokam_private.profiles add column if not exists bio text check (length(bio) <= 160);

create table pokam_private.plan_interests (
  plan_id uuid references pokam_private.plans(id) on delete cascade,
  user_id uuid references pokam_private.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (plan_id, user_id)
);
alter table pokam_private.plan_interests enable row level security;
revoke all on pokam_private.plan_interests from public, anon, authenticated;
create index pokam_plan_interests_user_idx on pokam_private.plan_interests (user_id);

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
      where candidate.id <> uid and candidate.adult_attested_at is not null and not candidate.banned and candidate.free_until > now()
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
              and member_profile.adult_attested_at is not null
              and not member_profile.banned and not pokam_private.blocked(uid, m.user_id)
          ) else '[]'::jsonb end
        ) item
        from pokam_private.plans p
        join pokam_private.profiles host on host.id = p.host_id
        left join pokam_private.members mine on mine.plan_id = p.id and mine.user_id = uid
        left join pokam_private.invites invite on invite.plan_id = p.id and invite.user_id = uid
        where not p.hidden and not host.banned and host.adult_attested_at is not null and not pokam_private.blocked(uid, p.host_id)
          and exists (select 1 from pokam_private.profiles where id = uid)
          and (
            (p.visibility = 'public' and p.starts_at between now() and now() + interval '48 hours' and
              extensions.st_dwithin(p.location, (select extensions.st_setsrid(extensions.st_makepoint(u.location_lng, u.location_lat), 4326)::extensions.geography from pokam_private.profiles u where u.id = uid), 25000))
            or (p.starts_at > now() and invite.user_id is not null)
            or (p.starts_at > now() and exists (select 1 from pokam_private.plan_interests i
              where i.plan_id = p.id and i.user_id = uid))
            or (p.starts_at > now() - interval '7 days' and (p.host_id = uid or mine.user_id is not null))
          )
        order by (p.host_id = uid or mine.user_id is not null) desc, p.starts_at
        limit 100
      ) feed
    )
  );
$$;


alter function pokam_private.enqueue_reminders() rename to enqueue_confirmed_reminders;
create function pokam_private.enqueue_reminders() returns void
language plpgsql set search_path = '' as $$
declare row record;
begin
  perform pokam_private.enqueue_confirmed_reminders();
  for row in
    select p.id, p.title, i.user_id from pokam_private.plan_interests i
    join pokam_private.plans p on p.id = i.plan_id
    join pokam_private.profiles host on host.id = p.host_id
    join pokam_private.profiles viewer on viewer.id = i.user_id
    where not p.hidden and p.cancelled_at is null and p.completed_at is null
      and not host.banned and not viewer.banned
      and host.adult_attested_at is not null and viewer.adult_attested_at is not null
      and (p.eligibility <> 'women_only' or viewer.gender = 'female')
      and p.eligibility <> 'youth_only'
      and p.starts_at > now() and p.starts_at <= now() + interval '30 minutes'
      and not pokam_private.blocked(i.user_id, p.host_id)
      and not exists (select 1 from pokam_private.members m where m.plan_id = p.id
        and m.user_id = i.user_id and m.status in ('approved','requested'))
  loop
    perform pokam_private.enqueue_notification(row.user_id, 'reminder_30m', row.id,
      'A plan you saved starts soon', left(row.title || ' starts within 30 minutes.', 240),
      'interest30:' || row.id::text || ':' || row.user_id::text);
  end loop;
end;
$$;
revoke all on function pokam_private.enqueue_reminders() from public, anon, authenticated;

alter function public.pokam(text,jsonb) rename to pokam_before_meetup_review;
alter function public.pokam_before_meetup_review(text,jsonb) set schema pokam_private;
revoke all on function pokam_private.pokam_before_meetup_review(text,jsonb) from public, anon, authenticated;

create or replace function public.pokam_can_watch_chat(pid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from pokam_private.plans p
    join pokam_private.profiles host on host.id = p.host_id
    join pokam_private.profiles viewer on viewer.id = auth.uid()
    where p.id = pid and not p.hidden and not host.banned and not viewer.banned
      and host.adult_attested_at is not null and viewer.adult_attested_at is not null
      and now() < p.starts_at + interval '24 hours'
      and not pokam_private.blocked(viewer.id, host.id)
      and (p.host_id = viewer.id or exists (
        select 1 from pokam_private.members m
          where m.plan_id = pid and m.user_id = viewer.id and m.status = 'approved'
      ))
  );
$$;

create function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  actor pokam_private.profiles;
  meetup pokam_private.plans;
  pid uuid := nullif(data->>'plan_id','')::uuid;
  born date;
  today date := (now() at time zone 'Asia/Kolkata')::date;
  result jsonb;
begin
  if uid is null then raise exception 'Sign in first.'; end if;
  select * into actor from pokam_private.profiles where id = uid;

  if action = 'attest_adult' then
    if actor.id is null or actor.banned then raise exception 'Complete an eligible profile first.'; end if;
    born := (data->>'birth_date')::date;
    if born is null or born < date '1900-01-01' or born > (today - interval '18 years')::date then
      raise exception 'Pokam meetups are currently for people aged 18 and over.';
    end if;
    update pokam_private.profiles set adult_attested_at = coalesce(adult_attested_at, now()),
      birth_year = extract(year from born)::int, is_minor = false where id = uid;
    return '{}';
  end if;

  if action in ('create','edit_plan','join','decide','invite','join_waitlist','accept_waitlist_offer','reconfirm',
    'chat','send','send_chat_pin','running_late','generate_checkin_code','verify_checkin_code','submit_feedback',
    'availability','availability_matches','set_availability','set_interest')
    and not (action in ('availability','set_availability','set_interest') and coalesce(data->>'enabled','') = 'false') then
    if actor.adult_attested_at is null or actor.banned then raise exception 'Confirm your age to participate in meetups.'; end if;
    if pid is not null and not exists (
      select 1 from pokam_private.plans p join pokam_private.profiles host on host.id = p.host_id
        where p.id = pid and host.adult_attested_at is not null and not host.banned
    ) then raise exception 'This plan is unavailable.'; end if;
    if action in ('decide','invite') and not exists (
      select 1 from pokam_private.profiles p where p.id = (data->>'user_id')::uuid
        and p.adult_attested_at is not null and not p.banned
    ) then raise exception 'This member is unavailable.'; end if;
  end if;

  if action = 'save_profile' and actor.adult_attested_at is not null then
    data := data || jsonb_build_object('birth_year', actor.birth_year);
  end if;

  if action = 'set_interest' then
    if data->>'enabled' = 'false' then
      delete from pokam_private.plan_interests where plan_id = pid and user_id = uid;
      return jsonb_build_object('interested', false);
    end if;
    select * into meetup from pokam_private.plans where id = pid and not hidden
      and cancelled_at is null and completed_at is null and starts_at > now()
      and visibility = 'public' and eligibility <> 'youth_only'
      and not pokam_private.blocked(uid, host_id);
    if meetup.id is null or meetup.host_id = uid
      or (meetup.eligibility = 'women_only' and actor.gender <> 'female') then
      raise exception 'This plan cannot be saved.';
    end if;
    insert into pokam_private.plan_interests(plan_id,user_id) values(pid,uid) on conflict do nothing;
    return jsonb_build_object('interested', true);
  end if;

  -- The previous entry point forces every new plan open. Keep its validation for
  -- open plans and use the existing pre-open wrapper for explicit approval plans.
  if action = 'create' and data->>'plan_type' = 'closed' then
    result := pokam_private.pokam_before_open_coords(action, data);
  else
    result := pokam_private.pokam_before_meetup_review(action, data);
  end if;

  if action = 'save_profile' and data ? 'bio' then
    update pokam_private.profiles set bio = nullif(left(trim(data->>'bio'),160),'') where id = uid;
  end if;
  if action = 'availability_matches' then
    return result || jsonb_build_object('matches', (
      select coalesce(jsonb_agg(item.value order by item.ordinality), '[]')
      from jsonb_array_elements(coalesce(result->'matches','[]')) with ordinality as item
      join pokam_private.plans p on p.id = (item.value->>'id')::uuid
      join pokam_private.profiles host on host.id = p.host_id
      where host.adult_attested_at is not null
    ));
  end if;
  if action = 'home' then
    return result || jsonb_build_object(
      'adult_confirmation_required', actor.adult_attested_at is null,
      'optional_host_approval', true, 'meetup_review_enabled', true,
      'profile_stats', jsonb_build_object(
        'hosted', (select count(*) from pokam_private.plans where host_id = uid and cancelled_at is null),
        'attended', (select count(*) from pokam_private.checkins where user_id = uid)
      ),
      'plans', (
        select coalesce(jsonb_agg(item.value || jsonb_build_object(
          'interested', i.user_id is not null, 'host_bio', host.bio
        ) order by item.ordinality), '[]')
        from jsonb_array_elements(coalesce(result->'plans','[]')) with ordinality as item
        join pokam_private.plans p on p.id = (item.value->>'id')::uuid
        join pokam_private.profiles host on host.id = p.host_id
        left join pokam_private.plan_interests i on i.plan_id = p.id and i.user_id = uid
        where actor.adult_attested_at is not null and host.adult_attested_at is not null
      ));
  end if;
  return result;
end;
$$;
revoke all on function public.pokam(text,jsonb) from public, anon, authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;
