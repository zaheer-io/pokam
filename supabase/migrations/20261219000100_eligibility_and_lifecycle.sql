-- Preserve the existing implementation behind a single authenticated entry point.
alter function public.pokam(text,jsonb) set schema pokam_private;
revoke all on function pokam_private.pokam(text,jsonb) from public, anon, authenticated;

alter table pokam_private.members drop constraint members_status_check;
alter table pokam_private.members add check (status in ('requested','approved','rejected','withdrawn'));
alter table pokam_private.plans add column cancelled_at timestamptz;
-- Cancelled plans stay inaccessible through every existing hidden-plan check.
alter table pokam_private.plans add check (cancelled_at is null or hidden);

create function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  today date := (now() at time zone 'Asia/Kolkata')::date;
  born date;
  pid uuid;
  result jsonb;
begin
  if uid is null then raise exception 'Sign in first.'; end if;
  if action = 'save_profile' and (data->>'birth_year')::int = extract(year from today)::int - 18 then
    born := (data->>'eligibility_date')::date;
    if born is null or extract(year from born)::int <> (data->>'birth_year')::int
      or born > (today - interval '18 years')::date then
      raise exception 'You must have reached your eighteenth birthday.';
    end if;
  end if;
  if action in ('cancel','withdraw') then
    perform pg_advisory_xact_lock(842316);
    if not exists(select 1 from pokam_private.profiles where id=uid and not banned) then
      raise exception 'Account unavailable.';
    end if;
    pid := (data->>'plan_id')::uuid;
    if action = 'cancel' then
      update pokam_private.plans set cancelled_at=coalesce(cancelled_at,now()), hidden=true
        where id=pid and host_id=uid and (cancelled_at is not null or (starts_at>now() and not hidden));
    else
      update pokam_private.members m set status='withdrawn' from pokam_private.plans p
        where m.plan_id=pid and m.user_id=uid and p.id=pid and p.starts_at>now()
          and m.status in ('approved','requested','withdrawn');
    end if;
    if not found then raise exception 'This action is unavailable.'; end if;
    return '{}';
  end if;
  result := pokam_private.pokam(action,data - 'eligibility_date');
  if action = 'home' then
    return result || jsonb_build_object('lifecycle_enabled',true,'cancellations',(
      select coalesce(jsonb_agg(jsonb_build_object('id',c.id,'title',c.title) order by c.cancelled_at desc),'[]')
      from (select p.id,p.title,p.cancelled_at from pokam_private.plans p
        where p.cancelled_at > now()-interval '7 days' and
          not pokam_private.blocked(uid,p.host_id) and (p.host_id=uid or exists(
            select 1 from pokam_private.members m where m.plan_id=p.id and m.user_id=uid
            and m.status in ('approved','requested')))
        order by p.cancelled_at desc limit 50) c));
  end if;
  return result;
end;
$$;
revoke all on function public.pokam(text,jsonb) from public,anon,authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;
