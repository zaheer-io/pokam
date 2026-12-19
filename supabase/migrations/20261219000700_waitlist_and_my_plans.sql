-- Phase 6 (P1): Separate waitlist with time-limited offers, running-late signal,
-- and minimum-participant visibility (never bypassing host approval or venue privacy).

create table if not exists pokam_private.waitlist (
  plan_id uuid not null references pokam_private.plans on delete cascade,
  user_id uuid not null references pokam_private.profiles on delete cascade,
  status text not null default 'waiting'
    check (status in ('waiting','offered','promoted','expired','left')),
  created_at timestamptz not null default now(),
  offered_at timestamptz,
  offer_expires_at timestamptz,
  primary key (plan_id, user_id)
);
create index if not exists pokam_waitlist_plan_status
  on pokam_private.waitlist(plan_id, status, created_at);
alter table pokam_private.waitlist enable row level security;

create or replace function pokam_private.promote_waitlist(pid uuid) returns void
language plpgsql set search_path = '' as $$
declare
  plan pokam_private.plans;
  candidate uuid;
begin
  select * into plan from pokam_private.plans
    where id = pid and not hidden and cancelled_at is null and starts_at > now();
  if plan.id is null or pokam_private.joined(pid) >= plan.max_spots then
    return;
  end if;
  -- Do not send a second simultaneous offer for the same open slot unless expired.
  if exists (
    select 1 from pokam_private.waitlist
    where plan_id = pid and status = 'offered' and offer_expires_at > now()
  ) then
    return;
  end if;

  select w.user_id into candidate
  from pokam_private.waitlist w
  join pokam_private.profiles pr on pr.id = w.user_id
  where w.plan_id = pid
    and w.status = 'waiting'
    and not pr.banned
    and not pokam_private.blocked(plan.host_id, w.user_id)
    and (not plan.women_only or pr.gender = 'female')
    and not exists (
      select 1 from pokam_private.members m where m.plan_id = pid and m.user_id = w.user_id
    )
  order by w.created_at asc
  limit 1;

  if candidate is not null then
    update pokam_private.waitlist
      set status = 'offered', offered_at = now(), offer_expires_at = now() + interval '15 minutes'
      where plan_id = pid and user_id = candidate;
    perform pokam_private.enqueue_notification(
      candidate, 'plan_changed', pid,
      'A spot opened up',
      'A spot is open for ' || plan.title || '. Accept within 15 minutes.',
      'wl_offer:' || pid::text || ':' || candidate::text || ':' || floor(extract(epoch from now()) / 60)::bigint::text
    );
  end if;
end;
$$;
revoke all on function pokam_private.promote_waitlist(uuid) from public, anon, authenticated;

-- Extend cleanup job to expire unclaimed waitlist offers and promote next candidate.
create or replace function pokam_private.expire_ephemeral_data() returns void
language plpgsql set search_path = '' as $$
declare
  rec record;
begin
  perform pokam_private.enqueue_reminders();
  for rec in
    update pokam_private.waitlist
      set status = 'expired'
      where status = 'offered' and offer_expires_at <= now()
      returning plan_id
  loop
    perform pokam_private.promote_waitlist(rec.plan_id);
  end loop;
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

do $$
begin
  if to_regprocedure('pokam_private.pokam_v5(text,jsonb)') is null then
    alter function public.pokam(text,jsonb) rename to pokam_v5;
    alter function public.pokam_v5(text,jsonb) set schema pokam_private;
    revoke all on function pokam_private.pokam_v5(text,jsonb) from public, anon, authenticated;
  end if;
end;
$$;

create or replace function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  pid uuid := nullif(data->>'plan_id', '')::uuid;
  plan pokam_private.plans;
  profile pokam_private.profiles;
  wl pokam_private.waitlist;
  new_status text;
  result jsonb;
begin
  if uid is null then raise exception 'Sign in first.'; end if;

  if action in ('join_waitlist','leave_waitlist','accept_waitlist_offer','running_late') then
    perform pg_advisory_xact_lock(842316);
    select * into profile from pokam_private.profiles where id = uid;
    if profile.id is null or profile.banned then
      raise exception 'Account unavailable.';
    end if;
    select * into plan from pokam_private.plans
      where id = pid and not hidden and cancelled_at is null and starts_at > now();
    if plan.id is null or pokam_private.blocked(uid, plan.host_id) then
      raise exception 'This plan is unavailable.';
    end if;

    if action = 'join_waitlist' then
      if plan.host_id = uid or exists (
        select 1 from pokam_private.members where plan_id = pid and user_id = uid
      ) then
        raise exception 'You are already part of this plan.';
      end if;
      if pokam_private.joined(pid) < plan.max_spots then
        raise exception 'This plan still has open spots — join it directly.';
      end if;
      if plan.women_only and profile.gender <> 'female' then
        raise exception 'This plan is women only.';
      end if;
      insert into pokam_private.waitlist(plan_id, user_id, status, created_at, offered_at, offer_expires_at)
        values (pid, uid, 'waiting', now(), null, null)
        on conflict (plan_id, user_id) do update
          set status = 'waiting', offered_at = null, offer_expires_at = null
          where pokam_private.waitlist.status in ('left','expired');
      return '{}';
    end if;

    if action = 'leave_waitlist' then
      update pokam_private.waitlist
        set status = 'left', offer_expires_at = null
        where plan_id = pid and user_id = uid and status in ('waiting','offered');
      if not found then return '{}'; end if;
      perform pokam_private.promote_waitlist(pid);
      return '{}';
    end if;

    if action = 'accept_waitlist_offer' then
      select * into wl from pokam_private.waitlist
        where plan_id = pid and user_id = uid and status = 'offered' and offer_expires_at > now();
      if wl.user_id is null then
        raise exception 'This waitlist offer has expired.';
      end if;
      if pokam_private.joined(pid) >= plan.max_spots then
        raise exception 'This spot has already been taken.';
      end if;
      if plan.women_only and profile.gender <> 'female' then
        raise exception 'This plan is women only.';
      end if;
      new_status := case
        when plan.join_mode = 'open' and coalesce(profile.score, 100) >= 60 then 'approved'
        else 'requested'
      end;
      insert into pokam_private.members(plan_id, user_id, status)
        values (pid, uid, new_status)
        on conflict do nothing;
      update pokam_private.waitlist set status = 'promoted', offer_expires_at = null
        where plan_id = pid and user_id = uid;
      return jsonb_build_object('member_status', new_status);
    end if;

    if action = 'running_late' then
      if plan.host_id <> uid and not exists (
        select 1 from pokam_private.members
        where plan_id = pid and user_id = uid and status = 'approved'
      ) then
        raise exception 'Only confirmed members can share a late update.';
      end if;
      insert into pokam_private.messages(plan_id, user_id, text)
        values (pid, uid, 'Heads up — I am running a little late.');
      insert into public.pokam_chat_updates as updates(plan_id) values (pid)
        on conflict (plan_id) do update set revision = updates.revision + 1;
      return '{}';
    end if;
  end if;

  result := pokam_private.pokam_v5(action, data);

  if action in ('withdraw','remove_member') and pid is not null then
    perform pokam_private.promote_waitlist(pid);
  end if;

  if action = 'home' then
    return result || jsonb_build_object(
      'waitlist_enabled', true,
      'plans', (
        select coalesce(jsonb_agg(
          elem.item || jsonb_build_object(
            'waitlist_status', w.status,
            'waitlist_offer_expires_at', case when w.status = 'offered' then w.offer_expires_at end,
            'waitlist_count', (
              select count(*)::int from pokam_private.waitlist wl2
              where wl2.plan_id = p.id and wl2.status in ('waiting','offered')
            ),
            'waitlist_position', case
              when w.status = 'waiting' then (
                select count(*)::int from pokam_private.waitlist wl3
                where wl3.plan_id = p.id and wl3.status = 'waiting' and wl3.created_at <= w.created_at
              )
            end,
            'below_min', (pokam_private.joined(p.id) < p.min_participants)
          ) order by elem.ord
        ), '[]')
        from jsonb_array_elements(coalesce(result->'plans', '[]')) with ordinality as elem(item, ord)
        join pokam_private.plans p on p.id = (elem.item->>'id')::uuid
        left join pokam_private.waitlist w on w.plan_id = p.id and w.user_id = uid
          and w.status in ('waiting','offered')
      )
    );
  end if;

  return result;
end;
$$;
revoke all on function public.pokam(text,jsonb) from public, anon, authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;
