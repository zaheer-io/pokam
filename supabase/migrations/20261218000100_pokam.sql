create schema if not exists extensions;
create extension if not exists postgis with schema extensions;
create schema pokam_private;
revoke all on schema pokam_private from public, anon, authenticated;

create table pokam_private.profiles (
  id uuid primary key references auth.users on delete cascade,
  name text not null check (length(name) between 1 and 60),
  birth_year int not null check (birth_year >= 1900),
  gender text not null check (gender in ('female', 'male', 'other', 'unspecified')),
  city text not null check (length(city) between 1 and 80),
  interests text[] not null check (cardinality(interests) = 3),
  consent_at timestamptz not null default now(),
  score int check (score between 0 and 100),
  banned boolean not null default false,
  free_until timestamptz
);
create table pokam_private.plans (
  id uuid primary key default gen_random_uuid(),
  host_id uuid not null references pokam_private.profiles on delete cascade,
  title text not null check (length(title) between 1 and 80),
  category text not null check (category in ('chai','turf','study','ride','beach','indoor','festival','monsoon')),
  area_name text not null check (length(area_name) between 1 and 80),
  exact_place text not null check (length(exact_place) between 1 and 150),
  location extensions.geography(Point, 4326) not null,
  starts_at timestamptz not null,
  max_spots int not null check (max_spots between 2 and 8),
  join_mode text not null check (join_mode in ('open','approval')),
  women_only boolean not null default false,
  hidden boolean not null default false,
  created_at timestamptz not null default now()
);
create index pokam_plans_location on pokam_private.plans using gist(location);
create index pokam_plans_start on pokam_private.plans(starts_at);
create index pokam_plans_host_time on pokam_private.plans(host_id, created_at);

create table pokam_private.members (
  plan_id uuid references pokam_private.plans on delete cascade,
  user_id uuid references pokam_private.profiles on delete cascade,
  status text not null check (status in ('requested','approved','rejected')),
  created_at timestamptz not null default now(),
  primary key(plan_id, user_id)
);
create index pokam_members_user on pokam_private.members(user_id);
create table pokam_private.messages (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references pokam_private.plans on delete cascade,
  user_id uuid not null references pokam_private.profiles on delete cascade,
  text text not null check (length(text) between 1 and 500),
  created_at timestamptz not null default now()
);
create index pokam_messages_plan on pokam_private.messages(plan_id, created_at desc);
create index pokam_messages_author on pokam_private.messages(user_id, created_at);
create table pokam_private.reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references pokam_private.profiles on delete cascade,
  target_plan_id uuid references pokam_private.plans on delete cascade,
  target_user_id uuid references pokam_private.profiles on delete cascade,
  reason text not null check (length(reason) between 1 and 300),
  status text not null default 'pending' check (status in ('pending','reviewed')),
  created_at timestamptz not null default now(),
  check (num_nonnulls(target_plan_id, target_user_id) = 1),
  unique nulls not distinct (reporter_id, target_plan_id, target_user_id)
);
create table pokam_private.blocks (
  user_id uuid references pokam_private.profiles on delete cascade,
  blocked_user_id uuid references pokam_private.profiles on delete cascade,
  primary key(user_id, blocked_user_id),
  check (user_id <> blocked_user_id)
);
create table pokam_private.contacts (
  user_id uuid primary key references pokam_private.profiles on delete cascade,
  name text not null check (length(name) between 1 and 60),
  phone text not null check (phone ~ '^\+[1-9][0-9]{7,14}$')
);
create table pokam_private.attendance (
  plan_id uuid references pokam_private.plans on delete cascade,
  voter_id uuid references pokam_private.profiles on delete cascade,
  attendee_id uuid references pokam_private.profiles on delete cascade,
  came boolean not null,
  primary key(plan_id, voter_id, attendee_id),
  check (voter_id <> attendee_id)
);
create index pokam_attendance_person on pokam_private.attendance(attendee_id, plan_id);
create table pokam_private.ratings (
  plan_id uuid references pokam_private.plans on delete cascade,
  user_id uuid references pokam_private.profiles on delete cascade,
  rating int not null check (rating between 1 and 5),
  primary key(plan_id, user_id)
);

create table pokam_private.invites (
  plan_id uuid references pokam_private.plans on delete cascade,
  user_id uuid references pokam_private.profiles on delete cascade,
  created_at timestamptz not null default now(),
  primary key(plan_id, user_id)
);
create index pokam_invites_recipient on pokam_private.invites(user_id);
alter table pokam_private.invites enable row level security;

alter table pokam_private.profiles enable row level security;
alter table pokam_private.plans enable row level security;
alter table pokam_private.members enable row level security;
alter table pokam_private.messages enable row level security;
alter table pokam_private.reports enable row level security;
alter table pokam_private.blocks enable row level security;
alter table pokam_private.contacts enable row level security;
alter table pokam_private.attendance enable row level security;
alter table pokam_private.ratings enable row level security;

create function pokam_private.blocked(a uuid, b uuid) returns boolean
language sql stable set search_path = '' as $$
  select exists (select 1 from pokam_private.blocks
    where (user_id = a and blocked_user_id = b) or (user_id = b and blocked_user_id = a));
$$;

create function pokam_private.joined(pid uuid) returns int
language sql stable set search_path = '' as $$
  select 1 + count(*)::int from pokam_private.members where plan_id = pid and status = 'approved';
$$;

create function pokam_private.home(uid uuid) returns jsonb
language sql stable set search_path = '' as $$
  select jsonb_build_object(
    'profile', (select to_jsonb(p) - 'id' - 'banned' - 'free_until' from pokam_private.profiles p where id = uid),
    'contact', (select to_jsonb(c) - 'user_id' from pokam_private.contacts c where user_id = uid),
    'free_until', (select free_until from pokam_private.profiles where id = uid),
    'available', (select coalesce(jsonb_agg(to_jsonb(person)), '[]') from (
      select id, name from pokam_private.profiles
      where id <> uid and not banned and free_until > now()
        and not pokam_private.blocked(uid, id)
        and exists (select 1 from pokam_private.plans where host_id = uid and not hidden and starts_at > now())
      order by free_until desc limit 20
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
              extensions.st_dwithin(p.location, extensions.st_setsrid(extensions.st_makepoint(76.3419, 10.0159), 4326)::extensions.geography, 10000))
            or (p.starts_at > now() and invite.user_id is not null)
            or (p.starts_at > now() - interval '7 days' and (p.host_id = uid or mine.user_id is not null))
          )
        order by (p.host_id = uid or mine.user_id is not null) desc, p.starts_at
        limit 100
      ) feed
    )
  );
$$;

-- Realtime publishes a plan change signal. Message bodies always go through chat authorization.
create table public.pokam_chat_updates (
  plan_id uuid primary key references pokam_private.plans on delete cascade,
  revision bigint not null default 1
);
alter table public.pokam_chat_updates enable row level security;
revoke all on public.pokam_chat_updates from public, anon, authenticated;
grant select on public.pokam_chat_updates to authenticated;

create function public.pokam_can_watch_chat(pid uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from pokam_private.plans p
    join pokam_private.profiles host on host.id = p.host_id
    join pokam_private.profiles viewer on viewer.id = auth.uid()
    where p.id = pid and not p.hidden and not host.banned and not viewer.banned
      and now() < p.starts_at + interval '24 hours'
      and not pokam_private.blocked(viewer.id, host.id)
      and (p.host_id = viewer.id or exists (
        select 1 from pokam_private.members m
        where m.plan_id = pid and m.user_id = viewer.id and m.status = 'approved'
      ))
  );
$$;
revoke all on function public.pokam_can_watch_chat(uuid) from public, anon, authenticated;
grant execute on function public.pokam_can_watch_chat(uuid) to authenticated;
create policy approved_chat_watchers on public.pokam_chat_updates
  for select to authenticated using (public.pokam_can_watch_chat(plan_id));

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.pokam_chat_updates;
  end if;
end;
$$;

create function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  profile pokam_private.profiles;
  plan pokam_private.plans;
  pid uuid := nullif(data->>'plan_id', '')::uuid;
  target uuid := nullif(data->>'user_id', '')::uuid;
  target_plan uuid := nullif(data->>'target_plan_id', '')::uuid;
  stamp timestamptz := now();
  started timestamptz;
  approved boolean;
  age_year int;
  choices text[];
  words text;
  check_item record;
  hour_ist int;
  account_created timestamptz;
begin
  if uid is null then raise exception 'Sign in first.'; end if;
  -- Serialize beta mutations to make limits, approvals and moderation atomic.
  if action not in ('home', 'chat') then perform pg_advisory_xact_lock(842316); end if;
  select * into profile from pokam_private.profiles where id = uid;
  if profile.banned then raise exception 'Account is suspended.'; end if;
  if action = 'home' then return pokam_private.home(uid); end if;

  if action = 'save_profile' then
    age_year := (data->>'birth_year')::int;
    if data->>'adult' is distinct from 'true' or age_year is null or age_year < 1900 or
       age_year > extract(year from stamp at time zone 'Asia/Kolkata')::int - 18 then
      raise exception 'Pokam is for adults aged 18 and older.';
    end if;
    select array_agg(distinct choice) into choices from jsonb_array_elements_text(data->'interests') choice;
    if cardinality(choices) is distinct from 3 or not choices <@ array['chai','turf','study','ride','beach','indoor','festival','monsoon'] then
      raise exception 'Choose exactly three interests.';
    end if;
    insert into pokam_private.profiles(id,name,birth_year,gender,city,interests)
      values (uid, trim(data->>'name'), age_year, data->>'gender', trim(data->>'city'), choices)
      on conflict(id) do update set name = excluded.name, birth_year = excluded.birth_year,
        gender = excluded.gender, city = excluded.city, interests = excluded.interests;
    return '{}';
  end if;

  if profile.id is null then raise exception 'Complete your profile first.'; end if;
  select created_at into account_created from auth.users where id = uid;
  if pid is not null then
    select p.* into plan from pokam_private.plans p join pokam_private.profiles host on host.id = p.host_id
      where p.id = pid and not p.hidden and not host.banned and not pokam_private.blocked(uid, p.host_id);
    if plan.id is null then raise exception 'This plan is unavailable.'; end if;
    approved := plan.host_id = uid or exists (select 1 from pokam_private.members
      where plan_id = pid and user_id = uid and status = 'approved');
  end if;

  case action
    when 'create' then
      started := (data->>'starts_at')::timestamptz;
      if started is null or started <= stamp or started > stamp + interval '48 hours' then
        raise exception 'Choose a start in the next 48 hours.';
      end if;
      if (select count(*) from pokam_private.plans where host_id = uid
        and (created_at at time zone 'Asia/Kolkata')::date = (stamp at time zone 'Asia/Kolkata')::date) >= 3 then
        raise exception 'You can post up to three plans per day.';
      end if;
      hour_ist := extract(hour from started at time zone 'Asia/Kolkata');
      if (data->>'women_only' = 'true' or hour_ist >= 22 or hour_ist < 6)
        and (stamp - account_created < interval '7 days' or coalesce(profile.score, 100) < 60) then
        raise exception 'Women-only and late-night plans require a seven-day account and a reliable show-up score.';
      end if;
      if (data->>'lat')::float8 not between -90 and 90 or (data->>'lng')::float8 not between -180 and 180 then
        raise exception 'Choose a valid area pin.';
      end if;
      insert into pokam_private.plans(host_id,title,category,area_name,exact_place,location,starts_at,max_spots,join_mode,women_only)
        values(uid, trim(data->>'title'),data->>'category',trim(data->>'area_name'),trim(data->>'exact_place'),
          extensions.st_setsrid(extensions.st_makepoint(round((data->>'lng')::numeric, 2)::float8,
          round((data->>'lat')::numeric, 2)::float8),4326)::extensions.geography,started,
          (data->>'max_spots')::int,data->>'join_mode',coalesce((data->>'women_only')::boolean,false));
    when 'invite' then
      if plan.id is null or plan.host_id <> uid or plan.starts_at <= stamp
        or pokam_private.joined(pid) >= plan.max_spots or pokam_private.blocked(uid,target)
        or exists (select 1 from pokam_private.members where plan_id = pid and user_id = target)
        or not exists (select 1 from pokam_private.profiles where id = target and not banned
          and free_until > stamp and (not plan.women_only or gender = 'female')) then
        raise exception 'This person is unavailable to invite.';
      end if;
      insert into pokam_private.invites(plan_id,user_id) values(pid,target) on conflict do nothing;
    when 'join' then
      if plan.id is null or plan.host_id = uid or plan.starts_at <= stamp or pokam_private.joined(pid) >= plan.max_spots then
        raise exception 'This plan can no longer be joined.';
      end if;
      if plan.women_only and profile.gender <> 'female' then raise exception 'This plan is women only.'; end if;
      if (select count(*) from pokam_private.members m join pokam_private.plans p on p.id = m.plan_id
        where m.user_id = uid and m.status in ('approved','requested') and p.starts_at > stamp and not p.hidden) >= 5 then
        raise exception 'You can have up to five active joins.';
      end if;
      if (select count(*) from pokam_private.members where user_id = uid and created_at > stamp - interval '1 minute') >= 5 then
        raise exception 'Wait a minute before joining another plan.';
      end if;
      insert into pokam_private.members(plan_id,user_id,status) values(pid,uid,
        case when (plan.join_mode = 'open' and coalesce(profile.score,100) >= 60)
          or exists (select 1 from pokam_private.invites where plan_id = pid and user_id = uid) then 'approved' else 'requested' end)
        on conflict do nothing;
    when 'decide' then
      if plan.id is null or plan.host_id <> uid or plan.starts_at <= stamp or pokam_private.blocked(uid,target) then
        raise exception 'This request is unavailable.';
      end if;
      if data->>'approve' = 'true' and (
        pokam_private.joined(pid) >= plan.max_spots or not exists (
          select 1 from pokam_private.profiles p where id = target and not banned and (not plan.women_only or gender = 'female')
        )
      ) then raise exception 'The request cannot be approved.'; end if;
      update pokam_private.members set status = case when data->>'approve' = 'true' then 'approved' else 'rejected' end
        where plan_id = pid and user_id = target and status = 'requested';
    when 'chat', 'send' then
      if not coalesce(approved,false) or stamp >= plan.starts_at + interval '24 hours' then
        raise exception 'This chat is unavailable.';
      end if;
      if action = 'chat' then
        return jsonb_build_object('messages', (
          select coalesce(jsonb_agg(to_jsonb(item) order by created_at), '[]') from (
            select m.id,m.user_id,m.text,m.created_at,p.name from pokam_private.messages m
            join pokam_private.profiles p on p.id = m.user_id
            where m.plan_id = pid and not p.banned and not pokam_private.blocked(uid,m.user_id)
            order by m.created_at desc limit 100
          ) item
        ));
      end if;
      words := trim(data->>'text');
      if words ~ '(\d[ .()-]*){10}' or words ~* '\m(fuck|bitch|asshole)\M' or
        (stamp - account_created < interval '7 days' and words ~* '(https?://|www\.)') then
        raise exception 'Remove phone numbers, abuse, or restricted links.';
      end if;
      if (select count(*) from pokam_private.messages where user_id = uid and created_at > stamp - interval '1 minute') >= 10 then
        raise exception 'You are sending messages too quickly.';
      end if;
      insert into pokam_private.messages(plan_id,user_id,text) values(pid,uid,words);
      insert into public.pokam_chat_updates as updates(plan_id) values(pid)
        on conflict(plan_id) do update set revision = updates.revision + 1;
    when 'availability' then
      update pokam_private.profiles set free_until = case when data->>'enabled' = 'true'
        then stamp + interval '2 hours' else null end where id = uid;
    when 'contact' then
      insert into pokam_private.contacts(user_id,name,phone) values(uid,trim(data->>'name'),trim(data->>'phone'))
        on conflict(user_id) do update set name = excluded.name, phone = excluded.phone;
    when 'block' then
      insert into pokam_private.blocks(user_id,blocked_user_id) values(uid,target) on conflict do nothing;
    when 'report' then
      if plan.id is null or (target_plan is not null and target_plan <> pid) or
        (target is not null and (target <> plan.host_id or target = uid)) then
        raise exception 'This report target is unavailable.';
      end if;
      insert into pokam_private.reports(reporter_id,target_plan_id,target_user_id,reason)
        values(uid,target_plan,target,trim(data->>'reason')) on conflict do nothing;
      if target_plan is not null and (select count(*) from pokam_private.reports
        where target_plan_id = target_plan and status = 'pending') >= 3 then
        update pokam_private.plans set hidden = true where id = target_plan;
      end if;
      if target is not null and (select count(*) from pokam_private.reports
        where target_user_id = target and status = 'pending') >= 5 then
        update pokam_private.profiles set banned = true where id = target;
      end if;
    when 'attendance' then
      if not coalesce(approved,false) or stamp < plan.starts_at or stamp > plan.starts_at + interval '7 days' then
        raise exception 'Attendance is unavailable.';
      end if;
      for check_item in select * from jsonb_each(coalesce(data->'checks','{}')) loop
        target := check_item.key::uuid;
        if target = uid or pokam_private.blocked(uid,target) or (target <> plan.host_id and
          not exists (select 1 from pokam_private.members where plan_id = pid and user_id = target and status = 'approved')) then
          raise exception 'This attendee is unavailable.';
        end if;
        insert into pokam_private.attendance(plan_id,voter_id,attendee_id,came)
          values(pid,uid,target,check_item.value::boolean)
          on conflict(plan_id,voter_id,attendee_id) do update set came = excluded.came;
        update pokam_private.profiles set score = (
          select round(avg(present::int) * 100)::int from (
            select avg(came::int) >= 0.5 as present from pokam_private.attendance
            where attendee_id = target group by plan_id
          ) by_plan
        ) where id = target;
      end loop;
      if data->>'rating' is not null then
        insert into pokam_private.ratings(plan_id,user_id,rating) values(pid,uid,(data->>'rating')::int)
          on conflict(plan_id,user_id) do update set rating = excluded.rating;
      end if;
    else raise exception 'Unknown Pokam action.';
  end case;
  return '{}';
end;
$$;

revoke all on function public.pokam(text,jsonb) from public, anon, authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;

create table pokam_private.moderators (
  user_id uuid primary key references pokam_private.profiles on delete cascade
);
alter table pokam_private.moderators enable row level security;

create function public.pokam_moderate(action text default 'queue', target uuid default null, enabled boolean default true)
returns jsonb language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if not exists (select 1 from pokam_private.moderators m
    join pokam_private.profiles p on p.id = m.user_id where m.user_id = uid and not p.banned) then
    return jsonb_build_object('allowed', false);
  end if;
  case action
    when 'queue' then return jsonb_build_object(
      'allowed', true,
      'profiles', (select count(*) from pokam_private.profiles),
      'plans_today', (select count(*) from pokam_private.plans
        where (created_at at time zone 'Asia/Kolkata')::date = (now() at time zone 'Asia/Kolkata')::date),
      'report_count', (select count(*) from pokam_private.reports where status = 'pending'),
      'reports', (select coalesce(jsonb_agg(to_jsonb(r) order by created_at desc), '[]') from (
        select report.id, report.reason, report.created_at, report.target_plan_id, report.target_user_id,
          plan.title, person.name, plan.hidden, person.banned
        from pokam_private.reports report
        left join pokam_private.plans plan on plan.id = report.target_plan_id
        left join pokam_private.profiles person on person.id = report.target_user_id
        where report.status = 'pending' order by report.created_at desc limit 100
      ) r)
    );
    when 'user' then
      if target = uid then raise exception 'You cannot suspend your own account.'; end if;
      update pokam_private.profiles set banned = enabled where id = target;
      if not enabled then
        update pokam_private.reports set status = 'reviewed' where target_user_id = target;
      end if;
    when 'plan' then
      update pokam_private.plans set hidden = enabled where id = target;
      if not enabled then
        update pokam_private.reports set status = 'reviewed' where target_plan_id = target;
      end if;
    when 'review' then
      update pokam_private.reports set status = 'reviewed' where id = target;
    else raise exception 'Unknown moderation action.';
  end case;
  return '{}';
end;
$$;
revoke all on function public.pokam_moderate(text,uuid,boolean) from public, anon, authenticated;
grant execute on function public.pokam_moderate(text,uuid,boolean) to authenticated;

create function pokam_private.expire_ephemeral_data() returns void
language plpgsql set search_path = '' as $$
begin
  delete from pokam_private.messages m using pokam_private.plans p
    where m.plan_id = p.id and p.starts_at <= now() - interval '24 hours';
  delete from pokam_private.invites i using pokam_private.plans p
    where i.plan_id = p.id and p.starts_at <= now();
  update pokam_private.profiles set free_until = null where free_until <= now();
end;
$$;
revoke all on function pokam_private.expire_ephemeral_data() from public, anon, authenticated;
