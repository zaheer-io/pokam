-- Force new plans to be open (no host approval barrier) and always persist
-- plan coordinates on both create and edit_plan for accurate nearby distance.

alter table pokam_private.plans
  add column if not exists plan_type text not null default 'open';

do $$
begin
  if to_regprocedure('pokam_private.pokam_before_open_coords(text,jsonb)') is null then
    alter function public.pokam(text,jsonb) rename to pokam_before_open_coords;
    alter function pokam_before_open_coords(text,jsonb) set schema pokam_private;
    revoke all on function pokam_private.pokam_before_open_coords(text,jsonb) from public, anon, authenticated;
  end if;
end;
$$;

create or replace function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  res jsonb;
  lat float8;
  lng float8;
  pid uuid;
begin
  if uid is null then raise exception 'Sign in first.'; end if;

  if action = 'create' then
    data := data || jsonb_build_object(
      'join_mode', 'open',
      'plan_type', 'open'
    );
    res := pokam_private.pokam_before_open_coords(action, data);
    if (data->>'lat') is not null and (data->>'lng') is not null then
      lat := (data->>'lat')::float8;
      lng := (data->>'lng')::float8;
      pid := nullif(res->>'id', '')::uuid;
      if pid is not null and lat between -90 and 90 and lng between -180 and 180 then
        update pokam_private.plans
          set location = extensions.st_setsrid(extensions.st_makepoint(lng, lat), 4326)::extensions.geography,
              join_mode = 'open',
              plan_type = 'open'
          where id = pid and host_id = uid;
      end if;
    end if;
    return res;
  end if;

  if action = 'edit_plan' then
    res := pokam_private.pokam_before_open_coords(action, data);
    if (data->>'lat') is not null and (data->>'lng') is not null then
      lat := (data->>'lat')::float8;
      lng := (data->>'lng')::float8;
      pid := nullif(data->>'plan_id', '')::uuid;
      if pid is not null and lat between -90 and 90 and lng between -180 and 180 then
        update pokam_private.plans
          set location = extensions.st_setsrid(extensions.st_makepoint(lng, lat), 4326)::extensions.geography
          where id = pid and host_id = uid;
      end if;
    end if;
    return res;
  end if;

  return pokam_private.pokam_before_open_coords(action, data);
end;
$$;
revoke all on function public.pokam(text,jsonb) from public, anon, authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;
