-- Store pins beside existing messages so reports and chat retention still apply.
create table pokam_private.chat_pins (
  message_id uuid primary key references pokam_private.messages(id) on delete cascade,
  lat numeric(4,2) not null check (lat between -90 and 90),
  lng numeric(5,2) not null check (lng between -180 and 180)
);
alter table pokam_private.chat_pins enable row level security;
revoke all on pokam_private.chat_pins from public, anon, authenticated;

-- Signal only the revision. Chat bodies and pins are obtained through the RPC.
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime')
     and not exists (select 1 from pg_publication_tables
       where pubname = 'supabase_realtime' and schemaname = 'public' and tablename = 'pokam_chat_updates') then
    alter publication supabase_realtime add table public.pokam_chat_updates;
  end if;
end $$;

alter function public.pokam(text,jsonb) rename to pokam_before_chat_sharing;
alter function public.pokam_before_chat_sharing(text,jsonb) set schema pokam_private;
revoke all on function pokam_private.pokam_before_chat_sharing(text,jsonb) from public, anon, authenticated;

create function public.pokam(action text, data jsonb default '{}') returns jsonb
language plpgsql security definer set search_path = '' as $$
declare
  uid uuid := auth.uid();
  pid uuid;
  mid uuid;
  latitude numeric;
  longitude numeric;
  payload jsonb;
begin
  if uid is null then raise exception 'Sign in first.'; end if;

  if action in ('send_chat_pin', 'remove_chat_pin') then
    perform pg_advisory_xact_lock(842316);
    pid := (data->>'plan_id')::uuid;
    if not public.pokam_can_watch_chat(pid) then
      raise exception 'This chat is unavailable.';
    end if;
    if action = 'send_chat_pin' then
      latitude := (data->>'lat')::numeric;
      longitude := (data->>'lng')::numeric;
      if latitude is null or longitude is null or
        latitude not between -90 and 90 or longitude not between -180 and 180 then
        raise exception 'Choose a valid location.';
      end if;
      if (select count(*) from pokam_private.messages
          where user_id = uid and created_at > now() - interval '1 minute') >= 10 then
        raise exception 'You are sending messages too quickly.';
      end if;
      insert into pokam_private.messages(plan_id, user_id, text)
        values(pid, uid, 'Shared an approximate location')
        returning id into mid;
      insert into pokam_private.chat_pins(message_id, lat, lng)
        values(mid, round(latitude, 2), round(longitude, 2));
    else
      mid := (data->>'message_id')::uuid;
      delete from pokam_private.chat_pins pin using pokam_private.messages m
        where pin.message_id = m.id and m.id = mid and m.plan_id = pid and m.user_id = uid;
      if not found then return '{}'; end if;
      update pokam_private.messages set text = 'Removed an approximate location' where id = mid;
    end if;
    insert into public.pokam_chat_updates as updates(plan_id) values(pid)
      on conflict(plan_id) do update set revision = updates.revision + 1;
    return '{}';
  end if;

  payload := pokam_private.pokam_before_chat_sharing(action, data);
  if action = 'chat' then
    return jsonb_set(payload || '{"chat_pins_enabled":true}', '{messages}', (
      select coalesce(jsonb_agg(
        case when pin.message_id is not null then
          item.value || jsonb_build_object('pin', jsonb_build_object('lat', pin.lat, 'lng', pin.lng))
        else item.value end order by item.ordinality), '[]')
      from jsonb_array_elements(coalesce(payload->'messages', '[]')) with ordinality as item
      left join pokam_private.chat_pins pin on pin.message_id = (item.value->>'id')::uuid
    ));
  end if;
  if action = 'home' then
    return jsonb_set(payload || '{"private_plan_notes":true}', '{plans}', (
      select coalesce(jsonb_agg(case when item.value->>'member_status' in ('host','approved')
        then item.value
        else (item.value - 'additional_instructions') || jsonb_build_object(
          'lat', round((item.value->>'lat')::numeric, 2),
          'lng', round((item.value->>'lng')::numeric, 2))
        end order by item.ordinality), '[]')
      from jsonb_array_elements(coalesce(payload->'plans', '[]')) with ordinality as item
    ));
  end if;
  return payload;
end;
$$;
revoke all on function public.pokam(text,jsonb) from public, anon, authenticated;
grant execute on function public.pokam(text,jsonb) to authenticated;
