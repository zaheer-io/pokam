-- Phase 4 (P0): Operational job health logging and moderator-only ops diagnostics.
-- Does NOT activate destructive scheduled deletions automatically; the owner enables
-- pg_cron once retention policies are approved.

create table if not exists pokam_private.job_runs (
  id uuid primary key default gen_random_uuid(),
  job_name text not null check (length(job_name) between 1 and 60),
  status text not null check (status in ('ok','error')),
  note text check (note is null or length(note) <= 200),
  ran_at timestamptz not null default now()
);
create index if not exists pokam_job_runs_name_time
  on pokam_private.job_runs(job_name, ran_at desc);
alter table pokam_private.job_runs enable row level security;

create or replace function pokam_private.run_scheduled_maintenance() returns void
language plpgsql set search_path = '' as $$
begin
  perform pokam_private.expire_ephemeral_data();
  insert into pokam_private.job_runs(job_name, status, note)
    values ('expire_ephemeral_data', 'ok', 'Reminders enqueued and expired records cleaned.');
  delete from pokam_private.job_runs where ran_at < now() - interval '30 days';
exception when others then
  insert into pokam_private.job_runs(job_name, status, note)
    values ('expire_ephemeral_data', 'error', left(sqlerrm, 200));
end;
$$;
revoke all on function pokam_private.run_scheduled_maintenance() from public, anon, authenticated;

-- Privacy-minimized operational health summary (moderators only; zero PII).
create or replace function public.pokam_ops_health() returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
begin
  if not exists (
    select 1 from pokam_private.moderators m
    join pokam_private.profiles p on p.id = m.user_id
    where m.user_id = uid and not p.banned
  ) then
    return jsonb_build_object('allowed', false);
  end if;

  return jsonb_build_object(
    'allowed', true,
    'outbox_pending', (select count(*)::int from pokam_private.outbox_events where status = 'pending'),
    'outbox_failed', (select count(*)::int from pokam_private.outbox_events where status = 'failed'),
    'high_severity_reports', (
      select count(*)::int from pokam_private.reports
      where status in ('pending','reviewing','appealed') and severity = 'high'
    ),
    'active_device_tokens', (
      select count(*)::int from pokam_private.device_tokens where revoked_at is null
    ),
    'last_maintenance', (
      select jsonb_build_object('status', j.status, 'ran_at', j.ran_at)
      from pokam_private.job_runs j
      where j.job_name = 'expire_ephemeral_data'
      order by j.ran_at desc limit 1
    )
  );
end;
$$;
revoke all on function public.pokam_ops_health() from public, anon, authenticated;
grant execute on function public.pokam_ops_health() to authenticated;

-- To enable maintenance every 10 minutes after retention sign-off, run manually in SQL Editor:
--   select cron.schedule(
--     'pokam-maintenance',
--     '*/10 * * * *',
--     'select pokam_private.run_scheduled_maintenance()'
--   );
