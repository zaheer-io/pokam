-- Isolated database only. The fixture and all mutations roll back.
begin;
insert into auth.users(id,created_at) values
 ('ada00000-0000-4000-8000-000000000001',now()-interval '10 days'),
 ('ada00000-0000-4000-8000-000000000002',now()-interval '10 days');
set local role authenticated;
do $$
declare
 host constant uuid := 'ada00000-0000-4000-8000-000000000001';
 guest constant uuid := 'ada00000-0000-4000-8000-000000000002';
 today date := (now() at time zone 'Asia/Kolkata')::date;
 dob date := (today - interval '18 years')::date;
 profile jsonb := jsonb_build_object('name','Test','gender','female','city','Kochi',
   'birth_year',extract(year from dob)::int,'adult',true,'interests',jsonb_build_array('chai','study','turf'));
 pid uuid;
 args jsonb;
 home jsonb;
begin
 perform set_config('request.jwt.claim.sub',host::text,true);
 begin
   perform public.pokam('save_profile',profile);
   raise exception 'missing birthday accepted';
 exception when raise_exception then
   if sqlerrm <> 'You must have reached your eighteenth birthday.' then raise; end if;
 end;
 perform public.pokam('save_profile',profile || jsonb_build_object('eligibility_date',dob));
 perform public.pokam('create',jsonb_build_object('title','Lifecycle fixture','category','chai',
   'area_name','Kakkanad','exact_place','Fixture venue','lat',10.0159,'lng',76.3419,
   'starts_at',now()+interval '1 day','max_spots',2,'join_mode','open','women_only',false));
 select (p->>'id')::uuid into strict pid from jsonb_array_elements(public.pokam('home')->'plans') p
   where p->>'title'='Lifecycle fixture';
 args := jsonb_build_object('plan_id',pid);
 perform set_config('request.jwt.claim.sub',guest::text,true);
 perform public.pokam('save_profile',profile || jsonb_build_object('birth_year',1990));
 perform public.pokam('join',args);
 begin
   perform public.pokam('cancel',args);
   raise exception 'guest cancelled plan';
 exception when raise_exception then
   if sqlerrm <> 'This action is unavailable.' then raise; end if;
 end;
 perform public.pokam('withdraw',args);
 perform public.pokam('withdraw',args);
 if not exists(select 1 from jsonb_array_elements(public.pokam('home')->'plans') p where
    p->>'id'=pid::text and p->>'member_status'='withdrawn' and p->>'exact_place' is null and p->>'joined'='1') then
   raise exception 'withdrawal did not release membership'; end if;
 perform set_config('request.jwt.claim.sub',host::text,true);
  perform public.pokam('cancel',args);
  perform public.pokam('cancel',args);
  home := public.pokam('home');
  if exists(select 1 from jsonb_array_elements(home->'plans') p where p->>'id'=pid::text) or
    not exists(select 1 from jsonb_array_elements(home->'cancellations') p where p->>'id'=pid::text) then
    raise exception 'incorrect cancellation projection'; end if;

  -- Phase 1: edit_plan, material change reconfirm, remove_member, overlap_warning.
  perform set_config('request.jwt.claim.sub',host::text,true);
  perform public.pokam('create',jsonb_build_object('title','Phase 1 edit fixture','category','chai',
    'area_name','Kakkanad','exact_place','Old venue','lat',10.0159,'lng',76.3419,
    'starts_at',now()+interval '6 hours','duration_minutes',60,'max_spots',3,'min_participants',2,
    'join_mode','open','women_only',false));
  select (p->>'id')::uuid into strict pid from jsonb_array_elements(public.pokam('home')->'plans') p
    where p->>'title'='Phase 1 edit fixture';
  args := jsonb_build_object('plan_id',pid);
  perform set_config('request.jwt.claim.sub',guest::text,true);
  perform public.pokam('join',args);
  perform set_config('request.jwt.claim.sub',host::text,true);
  -- Edit cannot reduce max_spots below joined count (2).
  begin
    perform public.pokam('edit_plan',args || jsonb_build_object('max_spots',1));
    raise exception 'capacity floor bypassed';
  exception when raise_exception then null;
  end;
  -- Material venue change triggers reconfirmation requirement for approved guest.
  if (public.pokam('edit_plan',args || jsonb_build_object('exact_place','New public venue'))->>'material_change')::boolean is not true then
    raise exception 'material_change not reported'; end if;
  perform set_config('request.jwt.claim.sub',guest::text,true);
  if not exists(select 1 from jsonb_array_elements(public.pokam('home')->'plans') p
    where p->>'id'=pid::text and (p->>'needs_reconfirm')::boolean = true) then
    raise exception 'needs_reconfirm missing after material change'; end if;
  perform public.pokam('reconfirm',args);
  if not exists(select 1 from jsonb_array_elements(public.pokam('home')->'plans') p
    where p->>'id'=pid::text and (p->>'needs_reconfirm')::boolean = false) then
    raise exception 'reconfirm did not clear needs_reconfirm'; end if;
  -- Host removes member with reason -> releases seat and revokes exact_place.
  perform set_config('request.jwt.claim.sub',host::text,true);
  perform public.pokam('remove_member',args || jsonb_build_object('user_id',guest,'reason','Venue capacity changed'));
  perform set_config('request.jwt.claim.sub',guest::text,true);
  if not exists(select 1 from jsonb_array_elements(public.pokam('home')->'plans') p
    where p->>'id'=pid::text and p->>'member_status'='removed' and p->>'exact_place' is null and p->>'joined'='1') then
    raise exception 'remove_member did not release seat or redact venue'; end if;
end $$;
reset role;
do $$ begin
 if has_function_privilege('authenticated','pokam_private.pokam(text,jsonb)','execute') then
   raise exception 'unrestricted legacy entry point'; end if;
end $$;
rollback;
