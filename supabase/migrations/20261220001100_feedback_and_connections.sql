-- P2: Post-meetup feedback and private mutual "Meet again" connections (pokam-imp.md §8).
-- Unilateral choices are NEVER exposed; a connection exists only when both members agree.

create table if not exists pokam_private.plan_feedback (
  plan_id uuid not null references pokam_private.plans on delete cascade,
  user_id uuid not null references pokam_private.profiles on delete cascade,
  attended boolean not null default true,
  matched_description boolean,
  felt_comfortable boolean,
  would_join_again boolean,
  had_safety_issue boolean not null default false,
  created_at timestamptz not null default now(),
  primary key (plan_id, user_id)
);
alter table pokam_private.plan_feedback enable row level security;

create table if not exists pokam_private.meet_again_choices (
  plan_id uuid not null references pokam_private.plans on delete cascade,
  from_user_id uuid not null references pokam_private.profiles on delete cascade,
  to_user_id uuid not null references pokam_private.profiles on delete cascade,
  created_at timestamptz not null default now(),
  primary key (plan_id, from_user_id, to_user_id),
  check (from_user_id <> to_user_id)
);
alter table pokam_private.meet_again_choices enable row level security;

create table if not exists pokam_private.connections (
  user_a uuid not null references pokam_private.profiles on delete cascade,
  user_b uuid not null references pokam_private.profiles on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_a, user_b),
  check (user_a < user_b)
);
create index if not exists pokam_connections_b on pokam_private.connections(user_b);
alter table pokam_private.connections enable row level security;

do $$
begin
  if to_regprocedure('pokam_private.pokam_v9(text,jsonb)') is null then
    alter function public.pokam(text,jsonb) rename to pokam_v9;
    alter function public.pokam_v9(text,jsonb) set schema pokam_private;
    revoke all on function pokam_private.pokam_v9(text,jsonb) from public, anon, authenticated;
  end if;
end;
$$;

create or replace function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  pid uuid := nullif(data->>'plan_id', '')::uuid;
  target uuid := nullif(data->>'user_id', '')::uuid;
  plan pokam_private.plans;
  pick_txt text;
  pick uuid;
  a uuid;
  b uuid;
  new_matches int := 0;
  result jsonb;
begin
  if uid is null then raise exception 'Sign in first.'; end if;

  if action = 'submit_feedback' then
    perform pg_advisory_xact_lock(842316);
    select * into plan from pokam_private.plans where id = pid and not hidden;
    if plan.id is null or (plan.host_id <> uid and not exists (
      select 1 from pokam_private.members
      where plan_id = pid and user_id = uid and status = 'approved'
    )) then
      raise exception 'Feedback is only available to confirmed participants.';
    end if;
    if now() < plan.starts_at then
      raise exception 'Feedback opens after the plan starts.';
    end if;

    insert into pokam_private.plan_feedback(
      plan_id, user_id, attended, matched_description, felt_comfortable, would_join_again, had_safety_issue
    ) values (
      pid, uid,
      coalesce((data->>'attended')::boolean, true),
      (data->>'matched_description')::boolean,
      (data->>'felt_comfortable')::boolean,
      (data->>'would_join_again')::boolean,
      coalesce((data->>'had_safety_issue')::boolean, false)
    )
    on conflict (plan_id, user_id) do update set
      attended = excluded.attended,
      matched_description = excluded.matched_description,
      felt_comfortable = excluded.felt_comfortable,
      would_join_again = excluded.would_join_again,
      had_safety_issue = excluded.had_safety_issue;

    if data ? 'meet_again_ids' and jsonb_typeof(data->'meet_again_ids') = 'array' then
      for pick_txt in select jsonb_array_elements_text(data->'meet_again_ids') loop
        pick := nullif(pick_txt, '')::uuid;
        if pick is null or pick = uid or pokam_private.blocked(uid, pick) then
          continue;
        end if;
        if pick <> plan.host_id and not exists (
          select 1 from pokam_private.members
          where plan_id = pid and user_id = pick and status = 'approved'
        ) then
          continue;
        end if;
        insert into pokam_private.meet_again_choices(plan_id, from_user_id, to_user_id)
          values (pid, uid, pick)
          on conflict do nothing;
        -- Create connection ONLY on mutual agreement.
        if exists (
          select 1 from pokam_private.meet_again_choices
          where plan_id = pid and from_user_id = pick and to_user_id = uid
        ) then
          a := least(uid, pick);
          b := greatest(uid, pick);
          insert into pokam_private.connections(user_a, user_b)
            values (a, b)
            on conflict do nothing;
          if found then new_matches := new_matches + 1; end if;
        end if;
      end loop;
    end if;

    return jsonb_build_object('new_matches', new_matches);
  end if;

  if action = 'connections' then
    return jsonb_build_object(
      'connections', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'user_id', p.id,
          'name', p.name,
          'city', p.city,
          'connected_at', c.created_at
        ) order by c.created_at desc), '[]')
        from pokam_private.connections c
        join pokam_private.profiles p on p.id = case when c.user_a = uid then c.user_b else c.user_a end
        where (c.user_a = uid or c.user_b = uid)
          and not p.banned
          and not pokam_private.blocked(uid, p.id)
      )
    );
  end if;

  if action = 'remove_connection' then
    if target is null or target = uid then
      raise exception 'Connection not found.';
    end if;
    a := least(uid, target);
    b := greatest(uid, target);
    delete from pokam_private.connections where user_a = a and user_b = b;
    delete from pokam_private.meet_again_choices
      where (from_user_id = uid and to_user_id = target)
         or (from_user_id = target and to_user_id = uid);
    return '{}';
  end if;

  result := pokam_private.pokam_v9(action, data);

  if action = 'home' then
    return result || jsonb_build_object(
      'connections_enabled', true,
      'connection_count', (
        select count(*)::int from pokam_private.connections c
        where c.user_a = uid or c.user_b = uid
      )
    );
  end if;

  return result;
end;
$$;
revoke all on function public.pokam(text,jsonb) from public, anon, authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;
