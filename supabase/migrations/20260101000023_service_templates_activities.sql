-- 23: dealer-configurable service packages (Safety / General / Overhaul / Custom) and the job-card activity checklist.
--  * service_activities: the 28-item maintenance checklist of the workshop job card (reference data, same for every dealer).
--  * vendor_services (REUSED, not duplicated): + service_template (which package it is) and included_activity_ids (the activities THIS dealer includes).
--    Nothing is pre-assigned: price, description, duration and activities are all chosen by the dealer. A dealer may offer any subset of packages
--    (at most one per package) plus any number of custom services.
--  * service_bookings: + snapshot of description, package and included activities, taken when the booking is created (like name/price already are),
--    so later edits by the dealer never change booking history. Existing bookings keep working: the new columns default to empty.
--  * create_service_booking / guard_service_booking replaced to write / protect the snapshot.

-- ---------------------------------------------------------------------------------------------------------------- checklist
create table public.service_activities (
  id         smallint primary key check (id between 1 and 500),
  name       text not null unique check (length(btrim(name)) > 0),
  sort_order integer not null default 0,
  is_active  boolean not null default true,
  created_at timestamptz not null default now()
);

insert into public.service_activities (id, name, sort_order) values
  (1,  'Frame alignment check and visual damage inspection', 1),
  (2,  'Bottom Bracket check and adjustment', 2),
  (3,  'Check and adjust wedge nut / stem bolt', 3),
  (4,  'Wheel truing and spoke tension', 4),
  (5,  'Tyre condition and pressure check', 5),
  (6,  'Axle & Quick Release check', 6),
  (7,  'Hub Bearing check and adjustment', 7),
  (8,  'Chain Set removal and clean', 8),
  (9,  'Bike cleaning', 9),
  (10, 'Lubrication of drive train and pivot points', 10),
  (11, 'Bolt Torque check', 11),
  (12, 'Road test ride', 12),
  (13, 'Suspension advisory (where applicable)', 13),
  (14, 'Full workshop report including future advice', 14),
  (15, 'Headset stripped, cleaned and greased', 15),
  (16, 'BB removed, cleaned, re-greased and torqued', 16),
  (17, 'Chain and Cassette - removed, degreased and torqued', 17),
  (18, 'Hub stripped, cleaned and greased', 18),
  (19, 'Removal and re-grease of seat-post / quill stem', 19),
  (20, 'Pedal removed, thread cleaned, re-greased and torqued', 20),
  (21, 'Brakes and Gear - Inner Cable (free replacement)', 21),
  (22, 'All Cables lubricated', 22),
  (23, 'Adjustment for better cycling comfort', 23),
  (24, 'Frame and Fork polish', 24),
  (25, 'Hydraulic Brake Fluid changed (where applicable)', 25),
  (26, 'All bolts cleaned, greased and torqued', 26),
  (27, 'Any Frame Facing required', 27),
  (28, 'Bicycle Care advice', 28)
on conflict (id) do nothing;

alter table public.service_activities enable row level security;
create policy service_activities_public_select on public.service_activities for select to anon, authenticated
  using (is_active or public.is_admin());
create policy service_activities_admin_write on public.service_activities for all to authenticated
  using (public.is_admin()) with check (public.is_admin());
grant select on public.service_activities to anon, authenticated;       -- new tables are never granted automatically (see migration 21)

-- ---------------------------------------------------------------------------------------------------------------- vendor_services
alter table public.vendor_services
  add column service_template        text not null default 'custom',
  add column included_activity_ids   smallint[] not null default '{}',
  add constraint vendor_services_template_valid check (service_template in ('safety', 'general', 'overhaul', 'custom'));

-- a dealer offers each of the three standard packages at most once; custom services are unlimited
create unique index vendor_services_one_template_per_vendor on public.vendor_services (vendor_id, service_template) where service_template <> 'custom';

-- Dealers may write vendor_services directly through RLS, so the checklist selection is validated here, not only in the API:
-- every id must be an ACTIVE checklist item; duplicates are removed and the list is stored sorted.
create or replace function public.normalize_service_activities()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare bad smallint[];
begin
  new.included_activity_ids := coalesce(new.included_activity_ids, '{}');
  if tg_op = 'INSERT' or new.included_activity_ids is distinct from old.included_activity_ids then
    select coalesce(array_agg(x), '{}') into bad
      from unnest(new.included_activity_ids) u(x)
     where not exists (select 1 from public.service_activities a where a.id = u.x and a.is_active);
    if cardinality(bad) > 0 then
      raise exception 'unknown or inactive service activity: %', bad using errcode = '23514';
    end if;
    select coalesce(array_agg(distinct x order by x), '{}') into new.included_activity_ids from unnest(new.included_activity_ids) u(x);
  end if;
  return new;
end;
$$;
create trigger vendor_services_activities before insert or update on public.vendor_services
  for each row execute function public.normalize_service_activities();

-- ---------------------------------------------------------------------------------------------------------------- service_bookings snapshot
alter table public.service_bookings
  add column service_description text,                                   -- snapshot (null for bookings made before this migration)
  add column service_template    text,                                   -- snapshot: safety | general | overhaul | custom (null for older bookings)
  add column included_activities jsonb not null default '[]'::jsonb;     -- snapshot: [{"id": 1, "name": "..."}], taken from the checklist when booked

-- ---------------------------------------------------------------------------------------------------------------- create (price + snapshot read HERE)
create or replace function public.create_service_booking(p jsonb)
returns jsonb language plpgsql security definer set search_path = ''
as $$
declare
  v_customer uuid := (p ->> 'customer_id')::uuid;
  v_needs boolean := coalesce((p ->> 'needs_pickup_dropoff')::boolean, false);
  v_acts jsonb;
  vs public.vendor_services; vp public.vendor_profiles; cat public.service_categories; b public.service_bookings;
begin
  perform public.cm_set_actor(v_customer, 'customer', null);
  if not exists (select 1 from public.profiles where id = v_customer and role = 'customer' and status = 'active') then
    raise exception 'CM:account_inactive:' using errcode = 'P0001';
  end if;
  select * into vs from public.vendor_services where id = (p ->> 'service_id')::uuid for share;
  if not found or not vs.is_active or not vs.is_available then raise exception 'CM:service_unavailable:' using errcode = 'P0001'; end if;
  if not public.vendor_is_approved(vs.vendor_id) then raise exception 'CM:vendor_unavailable:' using errcode = 'P0001'; end if;
  select * into cat from public.service_categories where id = vs.service_category_id;
  if not cat.is_active then raise exception 'CM:service_unavailable:' using errcode = 'P0001'; end if;
  select * into vp from public.vendor_profiles where id = vs.vendor_id;
  if v_needs and not vp.pickup_available then raise exception 'CM:pickup_not_offered:' using errcode = 'P0001'; end if;

  -- the included activities as they are named today (a later rename of the checklist or an edit of the service never touches this booking)
  select coalesce(jsonb_agg(jsonb_build_object('id', a.id, 'name', a.name) order by a.sort_order, a.id), '[]'::jsonb) into v_acts
    from public.service_activities a where a.id = any (vs.included_activity_ids);

  begin
    insert into public.service_bookings (customer_id, vendor_id, vendor_service_id, service_name, service_category_id, vendor_name, cycle_brand, cycle_model, cycle_details,
                                         issue_description, preferred_date, preferred_slot_start, preferred_slot_end, needs_pickup_dropoff, estimated_price, estimated_duration_minutes,
                                         service_description, service_template, included_activities)
    values (v_customer, vs.vendor_id, vs.id, vs.name, vs.service_category_id, vp.business_name, nullif(p ->> 'cycle_brand', ''), nullif(p ->> 'cycle_model', ''),
            nullif(p ->> 'cycle_details', ''), p ->> 'issue_description', (p ->> 'preferred_date')::date, (p ->> 'slot_start')::time, (p ->> 'slot_end')::time,
            v_needs, vs.price, vs.estimated_duration_minutes,           -- the price is read HERE from the database, never from the request
            vs.description, vs.service_template, v_acts)
    returning * into b;
  exception when unique_violation then
    raise exception 'CM:duplicate_booking:' using errcode = 'P0001';
  end;

  if v_needs then
    insert into public.pickup_dropoff_requests (booking_id, pickup_address_id, pickup_address, dropoff_address_id, dropoff_address, pickup_charge, dropoff_charge, customer_instructions)
    values (b.id, nullif(p ->> 'pickup_address_id', '')::uuid, p -> 'pickup_address', nullif(p ->> 'dropoff_address_id', '')::uuid, p -> 'dropoff_address',
            coalesce((p ->> 'pickup_charge')::numeric, 0), coalesce((p ->> 'dropoff_charge')::numeric, 0), nullif(p ->> 'customer_instructions', ''));
  end if;

  perform public.cm_notify_once(v_customer, 'service_booking', 'Booking received', 'Your booking ' || b.booking_number || ' for ' || b.service_name || ' was sent to ' || vp.business_name || '.', 'service_booking', b.id, 'booking:' || b.id || ':created');
  perform public.cm_notify_once(vp.user_id, 'service_booking', 'New service booking', 'New booking ' || b.booking_number || ' (' || b.service_name || ') is waiting for your response.', 'service_booking', b.id, 'booking:' || b.id || ':created');
  perform public.cm_notify_admins_once('service_booking', 'New service request', 'Booking ' || b.booking_number || ' was created with ' || vp.business_name || '.', 'service_booking', b.id, 'booking:' || b.id || ':created');
  return jsonb_build_object('booking_id', b.id, 'booking_number', b.booking_number);
end;
$$;

-- ---------------------------------------------------------------------------------------------------------------- guard: the snapshot is immutable
create or replace function public.guard_service_booking()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare admin_actor boolean := public.is_admin() or current_setting('app.actor_role', true) = 'admin';
begin
  if not public.is_privileged() then
    if new.customer_id <> old.customer_id or new.vendor_id <> old.vendor_id
       or new.booking_number <> old.booking_number or new.estimated_price <> old.estimated_price
       or new.vendor_service_id is distinct from old.vendor_service_id
       or new.issue_description <> old.issue_description
       or new.service_name <> old.service_name
       or new.service_description is distinct from old.service_description
       or new.service_template is distinct from old.service_template
       or new.included_activities is distinct from old.included_activities then
      raise exception 'only vendor-managed booking fields can be changed' using errcode = '42501';
    end if;
  end if;
  if new.status is distinct from old.status then
    if not (
      (old.status = 'pending'            and new.status in ('accepted', 'rejected', 'cancelled')) or
      (old.status = 'accepted'           and new.status in ('picked_up', 'cancelled')) or
      (old.status = 'accepted'           and new.status = 'in_service' and not new.needs_pickup_dropoff) or   -- customer brings the cycle in
      (old.status = 'picked_up'          and new.status = 'in_service') or
      (old.status = 'in_service'         and new.status = 'ready_for_delivery') or
      (old.status = 'ready_for_delivery' and new.status = 'completed') or
      (admin_actor and new.status = 'cancelled' and old.status in ('picked_up', 'in_service', 'ready_for_delivery'))
    ) then
      raise exception 'invalid booking status transition % -> %', old.status, new.status;
    end if;
    if new.status = 'accepted'  then new.accepted_at  := coalesce(new.accepted_at, now()); end if;
    if new.status = 'completed' then new.completed_at := coalesce(new.completed_at, now()); end if;
  end if;
  return new;
end;
$$;

-- keep the function privileges of migration 16 (create or replace preserves them, restated for clarity)
revoke execute on function public.create_service_booking(jsonb) from public, anon, authenticated;
grant execute on function public.create_service_booking(jsonb) to service_role;
