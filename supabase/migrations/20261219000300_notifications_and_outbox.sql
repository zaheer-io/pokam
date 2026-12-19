-- Phase 2 (P0): Durable notifications inbox, notification preferences,
-- multi-device token registry, deduplicated event outbox, and 30-min reminders.

create table if not exists pokam_private.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references pokam_private.profiles on delete cascade,
  event_type text not null check (event_type in (
    'join_request','join_approved','join_declined','invite',
    'plan_changed','plan_cancelled','member_removed','reminder_30m',
    'chat_message','feedback','nearby_plan'
  )),
  plan_id uuid references pokam_private.plans on delete cascade,
  title text not null check (length(title) between 1 and 120),
  body text not null check (length(body) between 1 and 240),
  dedupe_key text not null check (length(dedupe_key) between 1 and 200),
  read_at timestamptz,
  created_at timestamptz not null default now(),
  unique (user_id, dedupe_key)
);
create index if not exists pokam_notifications_user_time
  on pokam_private.notifications(user_id, created_at desc);
create index if not exists pokam_notifications_unread
  on pokam_private.notifications(user_id) where read_at is null;
alter table pokam_private.notifications enable row level security;

create table if not exists pokam_private.device_tokens (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references pokam_private.profiles on delete cascade,
  token text not null check (length(token) between 10 and 4096),
  platform text not null check (platform in ('android','ios','web')),
  updated_at timestamptz not null default now(),
  revoked_at timestamptz,
  unique (user_id, token)
);
create index if not exists pokam_device_tokens_active
  on pokam_private.device_tokens(user_id) where revoked_at is null;
alter table pokam_private.device_tokens enable row level security;

create table if not exists pokam_private.notification_prefs (
  user_id uuid primary key references pokam_private.profiles on delete cascade,
  join_updates boolean not null default true,
  invites boolean not null default true,
  reminders boolean not null default true,
  messages boolean not null default true,
  plan_changes boolean not null default true,
  nearby_opt_in boolean not null default false,
  quiet_start_hour int not null default 22 check (quiet_start_hour between 0 and 23),
  quiet_end_hour int not null default 7 check (quiet_end_hour between 0 and 23),
  updated_at timestamptz not null default now()
);
alter table pokam_private.notification_prefs enable row level security;

create table if not exists pokam_private.outbox_events (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references pokam_private.profiles on delete cascade,
  notification_id uuid references pokam_private.notifications on delete set null,
  event_type text not null,
  plan_id uuid references pokam_private.plans on delete cascade,
  title text not null,
  body text not null,
  dedupe_key text not null,
  status text not null default 'pending' check (status in ('pending','processing','sent','failed','skipped')),
  attempts int not null default 0,
  last_error text,
  created_at timestamptz not null default now(),
  processed_at timestamptz,
  unique (user_id, dedupe_key)
);
create index if not exists pokam_outbox_pending
  on pokam_private.outbox_events(created_at) where status = 'pending';
alter table pokam_private.outbox_events enable row level security;

create or replace function pokam_private.pref_allows(
  target_uid uuid,
  ev_type text
) returns boolean
language sql stable set search_path = '' as $$
  select coalesce((
    select case
      when ev_type in ('join_request','join_approved','join_declined') then p.join_updates
      when ev_type = 'invite' then p.invites
      when ev_type = 'reminder_30m' then p.reminders
      when ev_type = 'chat_message' then p.messages
      when ev_type in ('plan_changed','plan_cancelled','member_removed','feedback') then p.plan_changes
      when ev_type = 'nearby_plan' then p.nearby_opt_in
      else true
    end
    from pokam_private.notification_prefs p
    where p.user_id = target_uid
  ), ev_type <> 'nearby_plan');
$$;
revoke all on function pokam_private.pref_allows(uuid, text) from public, anon, authenticated;

create or replace function pokam_private.enqueue_notification(
  target_uid uuid,
  ev_type text,
  pid uuid,
  n_title text,
  n_body text,
  dkey text
) returns void
language plpgsql set search_path = '' as $$
declare
  nid uuid;
begin
  if target_uid is null or not exists (
    select 1 from pokam_private.profiles where id = target_uid and not banned
  ) then
    return;
  end if;
  if not pokam_private.pref_allows(target_uid, ev_type) then
    return;
  end if;

  insert into pokam_private.notifications(user_id, event_type, plan_id, title, body, dedupe_key)
    values (target_uid, ev_type, pid, left(n_title, 120), left(n_body, 240), left(dkey, 200))
    on conflict (user_id, dedupe_key) do nothing
    returning id into nid;

  if nid is not null then
    insert into pokam_private.outbox_events(user_id, notification_id, event_type, plan_id, title, body, dedupe_key)
      values (target_uid, nid, ev_type, pid, left(n_title, 120), left(n_body, 240), left(dkey, 200))
      on conflict (user_id, dedupe_key) do nothing;
  end if;
end;
$$;
revoke all on function pokam_private.enqueue_notification(uuid, text, uuid, text, text, text) from public, anon, authenticated;

create or replace function pokam_private.enqueue_reminders() returns void
language plpgsql set search_path = '' as $$
declare
  rec record;
begin
  for rec in
    select p.id as plan_id, p.title, p.host_id as user_id
    from pokam_private.plans p
    where not p.hidden and p.cancelled_at is null
      and p.starts_at > now()
      and p.starts_at <= now() + interval '30 minutes'
    union all
    select p.id as plan_id, p.title, m.user_id
    from pokam_private.plans p
    join pokam_private.members m on m.plan_id = p.id and m.status = 'approved'
    where not p.hidden and p.cancelled_at is null
      and p.starts_at > now()
      and p.starts_at <= now() + interval '30 minutes'
  loop
    perform pokam_private.enqueue_notification(
      rec.user_id,
      'reminder_30m',
      rec.plan_id,
      'Plan starting soon',
      left(rec.title || ' starts within 30 minutes.', 240),
      'reminder30:' || rec.plan_id::text || ':' || rec.user_id::text
    );
  end loop;
end;
$$;
revoke all on function pokam_private.enqueue_reminders() from public, anon, authenticated;

-- Extend existing ephemeral cleanup job to also enqueue 30-min reminders and prune old outbox rows.
create or replace function pokam_private.expire_ephemeral_data() returns void
language plpgsql set search_path = '' as $$
begin
  perform pokam_private.enqueue_reminders();
  delete from pokam_private.messages m using pokam_private.plans p
    where m.plan_id = p.id and p.starts_at <= now() - interval '24 hours';
  delete from pokam_private.invites i using pokam_private.plans p
    where i.plan_id = p.id and p.starts_at <= now();
  update pokam_private.profiles set free_until = null where free_until <= now();
  delete from pokam_private.outbox_events
    where status in ('sent','skipped') and processed_at < now() - interval '30 days';
end;
$$;
revoke all on function pokam_private.expire_ephemeral_data() from public, anon, authenticated;

-- Move the Phase 1 wrapper internally so Phase 2 layers cleanly without duplicating logic.
do $$
begin
  if to_regprocedure('pokam_private.pokam_v2(text,jsonb)') is null then
    alter function public.pokam(text,jsonb) rename to pokam_v2;
    alter function public.pokam_v2(text,jsonb) set schema pokam_private;
    revoke all on function pokam_private.pokam_v2(text,jsonb) from public, anon, authenticated;
  end if;
end;
$$;

create or replace function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  pid uuid := nullif(data->>'plan_id', '')::uuid;
  target uuid := nullif(data->>'user_id', '')::uuid;
  result jsonb;
  plan pokam_private.plans;
  recipient record;
  tok text;
  plat text;
  nid uuid;
  q_start int;
  q_end int;
begin
  if uid is null then raise exception 'Sign in first.'; end if;

  if action = 'notifications' then
    return jsonb_build_object(
      'notifications', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', n.id,
          'event_type', n.event_type,
          'plan_id', n.plan_id,
          'title', n.title,
          'body', n.body,
          'read_at', n.read_at,
          'created_at', n.created_at
        ) order by n.created_at desc), '[]')
        from (
          select * from pokam_private.notifications
          where user_id = uid
          order by created_at desc limit 100
        ) n
      ),
      'unread_count', (
        select count(*)::int from pokam_private.notifications
        where user_id = uid and read_at is null
      ),
      'prefs', coalesce((
        select jsonb_build_object(
          'join_updates', p.join_updates,
          'invites', p.invites,
          'reminders', p.reminders,
          'messages', p.messages,
          'plan_changes', p.plan_changes,
          'nearby_opt_in', p.nearby_opt_in,
          'quiet_start_hour', p.quiet_start_hour,
          'quiet_end_hour', p.quiet_end_hour
        )
        from pokam_private.notification_prefs p where p.user_id = uid
      ), jsonb_build_object(
        'join_updates', true, 'invites', true, 'reminders', true,
        'messages', true, 'plan_changes', true, 'nearby_opt_in', false,
        'quiet_start_hour', 22, 'quiet_end_hour', 7
      ))
    );
  end if;

  if action = 'read_notification' then
    if data->>'all' = 'true' then
      update pokam_private.notifications set read_at = now()
        where user_id = uid and read_at is null;
    else
      nid := nullif(data->>'id', '')::uuid;
      update pokam_private.notifications set read_at = coalesce(read_at, now())
        where id = nid and user_id = uid;
    end if;
    return '{}';
  end if;

  if action = 'save_notification_prefs' then
    q_start := coalesce((data->>'quiet_start_hour')::int, 22);
    q_end := coalesce((data->>'quiet_end_hour')::int, 7);
    if q_start not between 0 and 23 or q_end not between 0 and 23 then
      raise exception 'Quiet hours must be between 0 and 23.';
    end if;
    insert into pokam_private.notification_prefs(
      user_id, join_updates, invites, reminders, messages, plan_changes, nearby_opt_in,
      quiet_start_hour, quiet_end_hour, updated_at
    ) values (
      uid,
      coalesce((data->>'join_updates')::boolean, true),
      coalesce((data->>'invites')::boolean, true),
      coalesce((data->>'reminders')::boolean, true),
      coalesce((data->>'messages')::boolean, true),
      coalesce((data->>'plan_changes')::boolean, true),
      coalesce((data->>'nearby_opt_in')::boolean, false),
      q_start, q_end, now()
    )
    on conflict (user_id) do update set
      join_updates = excluded.join_updates,
      invites = excluded.invites,
      reminders = excluded.reminders,
      messages = excluded.messages,
      plan_changes = excluded.plan_changes,
      nearby_opt_in = excluded.nearby_opt_in,
      quiet_start_hour = excluded.quiet_start_hour,
      quiet_end_hour = excluded.quiet_end_hour,
      updated_at = now();
    return '{}';
  end if;

  if action = 'register_device_token' then
    tok := trim(coalesce(data->>'token', ''));
    plat := coalesce(data->>'platform', 'android');
    if length(tok) < 10 or plat not in ('android','ios','web') then
      raise exception 'Invalid device token.';
    end if;
    insert into pokam_private.device_tokens(user_id, token, platform, updated_at, revoked_at)
      values (uid, tok, plat, now(), null)
      on conflict (user_id, token) do update set
        platform = excluded.platform, updated_at = now(), revoked_at = null;
    return '{}';
  end if;

  if action = 'revoke_device_token' then
    tok := trim(coalesce(data->>'token', ''));
    if tok = '' then
      update pokam_private.device_tokens set revoked_at = now()
        where user_id = uid and revoked_at is null;
    else
      update pokam_private.device_tokens set revoked_at = now()
        where user_id = uid and token = tok;
    end if;
    return '{}';
  end if;

  -- Execute core action via Phase 1 wrapper.
  result := pokam_private.pokam_v2(action, data);

  -- Enqueue lock-screen-safe notifications on committed state transitions.
  if pid is not null then
    select * into plan from pokam_private.plans where id = pid;
  end if;

  if action = 'join' and plan.id is not null then
    if exists (select 1 from pokam_private.members where plan_id = pid and user_id = uid and status = 'requested') then
      perform pokam_private.enqueue_notification(
        plan.host_id, 'join_request', pid,
        'New join request',
        'Someone wants to join ' || plan.title || '.',
        'join_req:' || pid::text || ':' || uid::text
      );
    end if;
  elsif action = 'decide' and plan.id is not null and target is not null then
    if data->>'approve' = 'true' then
      perform pokam_private.enqueue_notification(
        target, 'join_approved', pid,
        'Request approved',
        'You are in for ' || plan.title || '. Open Pokam for details.',
        'join_ok:' || pid::text || ':' || target::text
      );
    else
      perform pokam_private.enqueue_notification(
        target, 'join_declined', pid,
        'Request updated',
        'Your request for ' || plan.title || ' was declined.',
        'join_no:' || pid::text || ':' || target::text
      );
    end if;
  elsif action = 'invite' and plan.id is not null and target is not null then
    perform pokam_private.enqueue_notification(
      target, 'invite', pid,
      'You are invited',
      'A host invited you to ' || plan.title || '.',
      'invite:' || pid::text || ':' || target::text
    );
  elsif action = 'edit_plan' and plan.id is not null and coalesce((result->>'material_change')::boolean, false) then
    for recipient in
      select user_id from pokam_private.members where plan_id = pid and status = 'approved'
    loop
      perform pokam_private.enqueue_notification(
        recipient.user_id, 'plan_changed', pid,
        'Meetup details changed',
        'The host updated ' || plan.title || '. Please reconfirm.',
        'edit:' || pid::text || ':' || recipient.user_id::text || ':' || extract(epoch from plan.material_change_at)::bigint::text
      );
    end loop;
  elsif action = 'cancel' and plan.id is not null then
    for recipient in
      select user_id from pokam_private.members where plan_id = pid and status in ('approved','requested')
    loop
      perform pokam_private.enqueue_notification(
        recipient.user_id, 'plan_cancelled', pid,
        'Plan cancelled',
        plan.title || ' was cancelled by the host.',
        'cancel:' || pid::text || ':' || recipient.user_id::text
      );
    end loop;
  elsif action = 'remove_member' and plan.id is not null and target is not null then
    perform pokam_private.enqueue_notification(
      target, 'member_removed', pid,
      'Membership updated',
      'You were removed from ' || plan.title || '.',
      'remove:' || pid::text || ':' || target::text
    );
  elsif action = 'send' and plan.id is not null then
    -- Lock-screen safe: never include private chat message text in push payloads.
    for recipient in
      select distinct u.user_id from (
        select plan.host_id as user_id
        union all
        select m.user_id from pokam_private.members m where m.plan_id = pid and m.status = 'approved'
      ) u
      where u.user_id <> uid and not pokam_private.blocked(uid, u.user_id)
    loop
      perform pokam_private.enqueue_notification(
        recipient.user_id, 'chat_message', pid,
        'New plan message',
        'New message in ' || plan.title || '.',
        'msg:' || pid::text || ':' || recipient.user_id::text || ':' || floor(extract(epoch from now()) / 60)::bigint::text
      );
    end loop;
  end if;

  if action = 'home' then
    return result || jsonb_build_object(
      'notifications_enabled', true,
      'unread_notifications', (
        select count(*)::int from pokam_private.notifications
        where user_id = uid and read_at is null
      )
    );
  end if;

  return result;
end;
$$;
revoke all on function public.pokam(text,jsonb) from public, anon, authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;

-- Service-role-only dispatcher helpers for supabase/functions/notify.
create or replace function public.pokam_claim_outbox(batch_size int default 50)
returns table (
  id uuid, user_id uuid, event_type text, plan_id uuid, title text, body text,
  tokens jsonb, quiet_start_hour int, quiet_end_hour int
)
language sql security definer set search_path = '' as $$
  with claimed as (
    update pokam_private.outbox_events o
      set status = 'processing', attempts = o.attempts + 1
    where o.id in (
      select e.id from pokam_private.outbox_events e
      where e.status = 'pending' and e.attempts < 5
      order by e.created_at
      limit greatest(1, least(batch_size, 100))
      for update skip locked
    )
    returning o.*
  )
  select c.id, c.user_id, c.event_type, c.plan_id, c.title, c.body,
    coalesce((
      select jsonb_agg(jsonb_build_object('token', t.token, 'platform', t.platform))
      from pokam_private.device_tokens t
      where t.user_id = c.user_id and t.revoked_at is null
    ), '[]'::jsonb) as tokens,
    coalesce(np.quiet_start_hour, 22) as quiet_start_hour,
    coalesce(np.quiet_end_hour, 7) as quiet_end_hour
  from claimed c
  left join pokam_private.notification_prefs np on np.user_id = c.user_id;
$$;
revoke all on function public.pokam_claim_outbox(int) from public, anon, authenticated;
grant execute on function public.pokam_claim_outbox(int) to service_role;

create or replace function public.pokam_complete_outbox(
  event_id uuid,
  new_status text,
  err_text text default null
) returns void
language sql security definer set search_path = '' as $$
  update pokam_private.outbox_events
    set status = case when new_status in ('sent','failed','skipped','pending') then new_status else 'failed' end,
        last_error = left(err_text, 300),
        processed_at = now()
  where id = event_id;
$$;
revoke all on function public.pokam_complete_outbox(uuid, text, text) from public, anon, authenticated;
grant execute on function public.pokam_complete_outbox(uuid, text, text) to service_role;

create or replace function public.pokam_revoke_invalid_token(bad_token text) returns void
language sql security definer set search_path = '' as $$
  update pokam_private.device_tokens set revoked_at = now()
    where token = bad_token and revoked_at is null;
$$;
revoke all on function public.pokam_revoke_invalid_token(text) from public, anon, authenticated;
grant execute on function public.pokam_revoke_invalid_token(text) to service_role;
