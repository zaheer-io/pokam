-- Phase 5 (P1): Richer plan details for activity-first discovery.
-- All columns are additive with safe defaults so older clients keep working.

alter table pokam_private.plans
  add column if not exists description text
    check (description is null or length(description) <= 400),
  add column if not exists estimated_cost text not null default 'free'
    check (estimated_cost in ('free','under_100','100_300','300_plus')),
  add column if not exists payment_arrangement text not null default 'own'
    check (payment_arrangement in ('own','split')),
  add column if not exists languages text[] not null default array['en','ml'],
  add column if not exists activity_level text not null default 'casual'
    check (activity_level in ('beginner','casual','active'));

do $$
begin
  if to_regprocedure('pokam_private.pokam_v4(text,jsonb)') is null then
    alter function public.pokam(text,jsonb) rename to pokam_v4;
    alter function public.pokam_v4(text,jsonb) set schema pokam_private;
    revoke all on function pokam_private.pokam_v4(text,jsonb) from public, anon, authenticated;
  end if;
end;
$$;

create or replace function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  pid uuid := nullif(data->>'plan_id', '')::uuid;
  result jsonb;
  p_desc text;
  p_cost text;
  p_pay text;
  p_langs text[];
  p_level text;
begin
  if uid is null then raise exception 'Sign in first.'; end if;

  if action in ('create','edit_plan') then
    p_desc := nullif(left(trim(coalesce(data->>'description', '')), 400), '');
    p_cost := coalesce(nullif(data->>'estimated_cost', ''), 'free');
    p_pay := coalesce(nullif(data->>'payment_arrangement', ''), 'own');
    p_level := coalesce(nullif(data->>'activity_level', ''), 'casual');
    if p_cost not in ('free','under_100','100_300','300_plus') then
      raise exception 'Choose a valid estimated cost.';
    end if;
    if p_pay not in ('own','split') then
      raise exception 'Choose a valid payment arrangement.';
    end if;
    if p_level not in ('beginner','casual','active') then
      raise exception 'Choose a valid activity level.';
    end if;
    if data ? 'languages' and jsonb_typeof(data->'languages') = 'array' then
      select coalesce(array_agg(distinct l), array['en','ml']) into p_langs
        from jsonb_array_elements_text(data->'languages') l
        where l in ('en','ml');
      if cardinality(p_langs) = 0 then p_langs := array['en','ml']; end if;
    else
      p_langs := array['en','ml'];
    end if;
  end if;

  result := pokam_private.pokam_v4(action, data - 'description' - 'estimated_cost' - 'payment_arrangement' - 'languages' - 'activity_level');

  if action = 'create' then
    update pokam_private.plans
      set description = p_desc,
          estimated_cost = p_cost,
          payment_arrangement = p_pay,
          languages = p_langs,
          activity_level = p_level
      where id = (
        select id from pokam_private.plans
        where host_id = uid and title = trim(data->>'title')
        order by created_at desc limit 1
      );
    return result;
  end if;

  if action = 'edit_plan' and pid is not null then
    update pokam_private.plans
      set description = case when data ? 'description' then p_desc else description end,
          estimated_cost = case when data ? 'estimated_cost' then p_cost else estimated_cost end,
          payment_arrangement = case when data ? 'payment_arrangement' then p_pay else payment_arrangement end,
          languages = case when data ? 'languages' then p_langs else languages end,
          activity_level = case when data ? 'activity_level' then p_level else activity_level end
      where id = pid and host_id = uid;
    return result;
  end if;

  if action = 'home' then
    return result || jsonb_build_object(
      'discovery_v2', true,
      'plans', (
        select coalesce(jsonb_agg(
          elem.item || jsonb_build_object(
            'description', p.description,
            'estimated_cost', p.estimated_cost,
            'payment_arrangement', p.payment_arrangement,
            'languages', to_jsonb(p.languages),
            'activity_level', p.activity_level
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
