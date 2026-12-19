-- Phase 3 (P0): Trust, moderation & meetup safety hardening.
-- Supports member/message reports, severity-based triage, audit log, appeals,
-- and multiple trusted contacts per user (while preserving all Phase 0-2 behavior).

alter table pokam_private.reports
  add column if not exists target_message_id uuid references pokam_private.messages on delete set null,
  add column if not exists category text not null default 'other'
    check (category in ('harassment','safety','spam','impersonation','content','no_show','other')),
  add column if not exists severity text not null default 'low'
    check (severity in ('high','medium','low')),
  add column if not exists appeal_note text
    check (appeal_note is null or length(appeal_note) <= 300),
  add column if not exists resolution_note text
    check (resolution_note is null or length(resolution_note) <= 300),
  add column if not exists resolved_by uuid references pokam_private.profiles on delete set null,
  add column if not exists resolved_at timestamptz;

alter table pokam_private.reports
  drop constraint if exists reports_status_check;
alter table pokam_private.reports
  add constraint reports_status_check
    check (status in ('pending','reviewing','reviewed','actioned','dismissed','appealed'));

alter table pokam_private.reports
  drop constraint if exists reports_check;
alter table pokam_private.reports
  add constraint reports_target_one_check
    check (num_nonnulls(target_plan_id, target_user_id, target_message_id) = 1);

alter table pokam_private.reports
  drop constraint if exists reports_reporter_id_target_plan_id_target_user_id_key;
create unique index if not exists pokam_reports_dedupe
  on pokam_private.reports (
    reporter_id,
    coalesce(target_plan_id, '00000000-0000-0000-0000-000000000000'::uuid),
    coalesce(target_user_id, '00000000-0000-0000-0000-000000000000'::uuid),
    coalesce(target_message_id, '00000000-0000-0000-0000-000000000000'::uuid)
  );

create table if not exists pokam_private.moderation_actions (
  id uuid primary key default gen_random_uuid(),
  moderator_id uuid not null references pokam_private.profiles on delete cascade,
  target_type text not null check (target_type in ('plan','user','message','report')),
  target_id uuid not null,
  action text not null check (length(action) between 1 and 40),
  reason text check (reason is null or length(reason) <= 300),
  created_at timestamptz not null default now()
);
create index if not exists pokam_mod_actions_time
  on pokam_private.moderation_actions(created_at desc);
alter table pokam_private.moderation_actions enable row level security;

create table if not exists pokam_private.trusted_contacts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references pokam_private.profiles on delete cascade,
  name text not null check (length(name) between 1 and 60),
  phone text not null check (phone ~ '^\+[1-9][0-9]{7,14}$'),
  created_at timestamptz not null default now(),
  unique (user_id, phone)
);
create index if not exists pokam_trusted_contacts_user
  on pokam_private.trusted_contacts(user_id);
alter table pokam_private.trusted_contacts enable row level security;

-- Layer Phase 3 wrapper cleanly over Phase 2 wrapper.
do $$
begin
  if to_regprocedure('pokam_private.pokam_v3(text,jsonb)') is null then
    alter function public.pokam(text,jsonb) rename to pokam_v3;
    alter function public.pokam_v3(text,jsonb) set schema pokam_private;
    revoke all on function pokam_private.pokam_v3(text,jsonb) from public, anon, authenticated;
  end if;
end;
$$;

create or replace function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  pid uuid := nullif(data->>'plan_id', '')::uuid;
  target uuid := nullif(data->>'user_id', '')::uuid;
  msg_id uuid := nullif(data->>'message_id', '')::uuid;
  t_plan uuid := nullif(data->>'target_plan_id', '')::uuid;
  rid uuid := nullif(data->>'report_id', '')::uuid;
  cid uuid := nullif(data->>'contact_id', '')::uuid;
  cat text;
  sev text;
  reason_txt text;
  note_txt text;
  c_name text;
  c_phone text;
  plan pokam_private.plans;
  msg pokam_private.messages;
  result jsonb;
begin
  if uid is null then raise exception 'Sign in first.'; end if;

  if action = 'report_safety' then
    perform pg_advisory_xact_lock(842316);
    if not exists (select 1 from pokam_private.profiles where id = uid and not banned) then
      raise exception 'Account unavailable.';
    end if;
    cat := coalesce(nullif(data->>'category', ''), 'other');
    if cat not in ('harassment','safety','spam','impersonation','content','no_show','other') then
      raise exception 'Choose a valid report category.';
    end if;
    sev := case
      when cat = 'safety' then 'high'
      when cat in ('harassment','impersonation') then 'medium'
      else 'low'
    end;
    reason_txt := left(trim(coalesce(data->>'reason', cat)), 300);
    if reason_txt = '' then reason_txt := cat; end if;

    if msg_id is not null then
      select * into msg from pokam_private.messages where id = msg_id;
      if msg.id is null or msg.user_id = uid then
        raise exception 'This message cannot be reported.';
      end if;
      select * into plan from pokam_private.plans where id = msg.plan_id;
      if plan.id is null or (plan.host_id <> uid and not exists (
        select 1 from pokam_private.members m
        where m.plan_id = plan.id and m.user_id = uid and m.status = 'approved'
      )) then
        raise exception 'This message is unavailable.';
      end if;
      insert into pokam_private.reports(reporter_id, target_message_id, category, severity, reason)
        values (uid, msg_id, cat, sev, reason_txt)
        on conflict do nothing;
      if not found then raise exception 'You already submitted this report.'; end if;
      return jsonb_build_object('severity', sev);
    end if;

    if t_plan is not null then
      select * into plan from pokam_private.plans where id = t_plan;
      if plan.id is null then raise exception 'This plan is unavailable.'; end if;
      insert into pokam_private.reports(reporter_id, target_plan_id, category, severity, reason)
        values (uid, t_plan, cat, sev, reason_txt)
        on conflict do nothing;
      if not found then raise exception 'You already submitted this report.'; end if;
      return jsonb_build_object('severity', sev);
    end if;

    if target is not null and target <> uid then
      if pid is not null then
        select * into plan from pokam_private.plans where id = pid;
        if plan.id is null or (target <> plan.host_id and not exists (
          select 1 from pokam_private.members m where m.plan_id = pid and m.user_id = target
        )) then
          raise exception 'This member cannot be reported.';
        end if;
      end if;
      insert into pokam_private.reports(reporter_id, target_user_id, category, severity, reason)
        values (uid, target, cat, sev, reason_txt)
        on conflict do nothing;
      if not found then raise exception 'You already submitted this report.'; end if;
      return jsonb_build_object('severity', sev);
    end if;

    raise exception 'Choose a valid report target.';
  end if;

  if action = 'my_reports' then
    return jsonb_build_object(
      'reports', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', r.id,
          'category', r.category,
          'severity', r.severity,
          'status', r.status,
          'appeal_note', r.appeal_note,
          'resolution_note', r.resolution_note,
          'created_at', r.created_at
        ) order by r.created_at desc), '[]')
        from (
          select * from pokam_private.reports
          where reporter_id = uid
          order by created_at desc limit 50
        ) r
      )
    );
  end if;

  if action = 'appeal_report' then
    note_txt := left(trim(coalesce(data->>'note', '')), 300);
    if note_txt = '' then raise exception 'Add a short note for your appeal.'; end if;
    update pokam_private.reports
      set appeal_note = note_txt, status = 'appealed'
      where id = rid and reporter_id = uid and status in ('reviewed','actioned','dismissed');
    if not found then raise exception 'This report cannot be appealed.'; end if;
    return '{}';
  end if;

  if action = 'trusted_contacts' then
    return jsonb_build_object(
      'contacts', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', c.id, 'name', c.name, 'phone', c.phone
        ) order by c.created_at), '[]')
        from pokam_private.trusted_contacts c where c.user_id = uid
      )
    );
  end if;

  if action = 'add_trusted_contact' then
    c_name := trim(coalesce(data->>'name', ''));
    c_phone := trim(coalesce(data->>'phone', ''));
    if c_name = '' or c_phone !~ '^\+[1-9][0-9]{7,14}$' then
      raise exception 'Enter a name and phone number with country code (e.g. +91...).';
    end if;
    if (select count(*) from pokam_private.trusted_contacts where user_id = uid) >= 5 then
      raise exception 'You can save up to five trusted contacts.';
    end if;
    insert into pokam_private.trusted_contacts(user_id, name, phone)
      values (uid, left(c_name, 60), c_phone)
      on conflict (user_id, phone) do update set name = excluded.name;
    return '{}';
  end if;

  if action = 'delete_trusted_contact' then
    delete from pokam_private.trusted_contacts where id = cid and user_id = uid;
    if not found then raise exception 'Contact not found.'; end if;
    return '{}';
  end if;

  result := pokam_private.pokam_v3(action, data);

  if action = 'home' then
    return result || jsonb_build_object(
      'safety_v2', true,
      'trusted_contacts', (
        select coalesce(jsonb_agg(jsonb_build_object(
          'id', c.id, 'name', c.name, 'phone', c.phone
        ) order by c.created_at), '[]')
        from pokam_private.trusted_contacts c where c.user_id = uid
      )
    );
  end if;

  return result;
end;
$$;
revoke all on function public.pokam(text,jsonb) from public, anon, authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;

-- Enhanced moderation RPC with severity sorting, audit trail, and resolution notes.
create or replace function public.pokam_moderate_v2(
  action text default 'queue',
  target uuid default null,
  enabled boolean default true,
  note text default null
) returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  clean_note text := nullif(left(trim(coalesce(note, '')), 300), '');
begin
  if not exists (
    select 1 from pokam_private.moderators m
    join pokam_private.profiles p on p.id = m.user_id
    where m.user_id = uid and not p.banned
  ) then
    return jsonb_build_object('allowed', false);
  end if;

  if action = 'queue' then
    return jsonb_build_object(
      'allowed', true,
      'profiles', (select count(*) from pokam_private.profiles),
      'plans_today', (select count(*) from pokam_private.plans
        where (created_at at time zone 'Asia/Kolkata')::date = (now() at time zone 'Asia/Kolkata')::date),
      'report_count', (select count(*) from pokam_private.reports where status in ('pending','reviewing','appealed')),
      'reports', (
        select coalesce(jsonb_agg(to_jsonb(r)), '[]') from (
          select report.id, report.category, report.severity, report.status,
            report.reason, report.appeal_note, report.created_at,
            report.target_plan_id, report.target_user_id, report.target_message_id,
            plan.title, person.name, plan.hidden, person.banned
          from pokam_private.reports report
          left join pokam_private.plans plan on plan.id = report.target_plan_id
          left join pokam_private.profiles person on person.id = report.target_user_id
          where report.status in ('pending','reviewing','appealed')
          order by
            case report.severity when 'high' then 0 when 'medium' then 1 else 2 end,
            case report.status when 'appealed' then 0 when 'pending' then 1 else 2 end,
            report.created_at asc
          limit 100
        ) r
      ),
      'audit', (
        select coalesce(jsonb_agg(to_jsonb(a)), '[]') from (
          select ma.id, ma.target_type, ma.target_id, ma.action, ma.reason, ma.created_at
          from pokam_private.moderation_actions ma
          order by ma.created_at desc limit 50
        ) a
      )
    );
  end if;

  if action = 'user' then
    if target = uid then raise exception 'You cannot suspend your own account.'; end if;
    update pokam_private.profiles set banned = enabled where id = target;
    insert into pokam_private.moderation_actions(moderator_id, target_type, target_id, action, reason)
      values (uid, 'user', target, case when enabled then 'suspend' else 'restore' end, clean_note);
    if not enabled then
      update pokam_private.reports
        set status = 'reviewed', resolution_note = clean_note, resolved_by = uid, resolved_at = now()
        where target_user_id = target and status in ('pending','reviewing','appealed');
    end if;
    return '{}';
  end if;

  if action = 'plan' then
    update pokam_private.plans set hidden = enabled where id = target;
    insert into pokam_private.moderation_actions(moderator_id, target_type, target_id, action, reason)
      values (uid, 'plan', target, case when enabled then 'hide' else 'restore' end, clean_note);
    if not enabled then
      update pokam_private.reports
        set status = 'reviewed', resolution_note = clean_note, resolved_by = uid, resolved_at = now()
        where target_plan_id = target and status in ('pending','reviewing','appealed');
    end if;
    return '{}';
  end if;

  if action = 'review' then
    update pokam_private.reports
      set status = 'reviewed', resolution_note = clean_note, resolved_by = uid, resolved_at = now()
      where id = target;
    insert into pokam_private.moderation_actions(moderator_id, target_type, target_id, action, reason)
      values (uid, 'report', target, 'reviewed', clean_note);
    return '{}';
  end if;

  raise exception 'Unknown moderation action.';
end;
$$;
revoke all on function public.pokam_moderate_v2(text,uuid,boolean,text) from public, anon, authenticated;
grant execute on function public.pokam_moderate_v2(text,uuid,boolean,text) to authenticated;
