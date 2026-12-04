-- Behavioural tests of migration 23 (service packages, job-card checklist, booking snapshot) on a REAL PostgreSQL. Prints PASS/FAIL lines.
\set ON_ERROR_STOP off
\pset tuples_only on
\pset format unaligned
create or replace function pg_temp.ck(label text, cond boolean) returns text language sql as $$ select case when coalesce(cond,false) then 'PASS ' else 'FAIL ' end || label $$;
create or replace function pg_temp.err(label text, stmt text, code text) returns text language plpgsql as $$
begin execute stmt; return 'FAIL ' || label || ' (no error)';
exception when others then return case when sqlerrm like '%' || code || '%' then 'PASS ' else 'FAIL ' end || label || case when sqlerrm like '%'||code||'%' then '' else ' (got: ' || sqlerrm || ')' end; end $$;

insert into auth.users (id,email,raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000a1','va@x.t','{"role":"vendor"}'),('00000000-0000-0000-0000-0000000000a2','vb@x.t','{"role":"vendor"}'),
 ('00000000-0000-0000-0000-0000000000c1','c1@x.t','{}'),('00000000-0000-0000-0000-0000000000c2','c2@x.t','{}');
insert into public.vendor_profiles (user_id,business_name,business_types,address_line1,city,state,postal_code,contact_phone,verification_status,pickup_available) values
 ('00000000-0000-0000-0000-0000000000a1','Alpha','{service_provider}','a','Pune','MH','411001','+919800000001','approved',true),
 ('00000000-0000-0000-0000-0000000000a2','Beta','{service_provider}','a','Pune','MH','411001','+919800000002','approved',false);
create table public.zz_fx as select (select id from public.vendor_profiles where business_name='Alpha') va, (select id from public.vendor_profiles where business_name='Beta') vb,
  (select id from public.service_categories where slug='general-servicing') cat;
\set c1 '00000000-0000-0000-0000-0000000000c1'
\set ua '00000000-0000-0000-0000-0000000000a1'
\set ub '00000000-0000-0000-0000-0000000000a2'

-- ===== checklist =====
select pg_temp.ck('the 28 job-card activities are seeded in order', (select count(*)=28 and min(id)=1 and max(id)=28 and bool_and(is_active) from public.service_activities));
select pg_temp.ck('first and last checklist items match the job card', (select name from public.service_activities where id=1)='Frame alignment check and visual damage inspection' and (select name from public.service_activities where id=28)='Bicycle Care advice');
select pg_temp.ck('RLS is on for the checklist', (select relrowsecurity from pg_class where oid='public.service_activities'::regclass));
set role anon;
select pg_temp.ck('anonymous visitors can read the checklist', (select count(*)=28 from public.service_activities));
select pg_temp.err('anonymous visitors cannot write the checklist', $$insert into public.service_activities (id,name) values (99,'x')$$, 'row-level security');      -- (production: no INSERT privilege at all, migration 21; the test stub grants more, RLS still refuses)
reset role;
select set_config('request.jwt.claim.sub', :'ua', false); set role authenticated;
select pg_temp.ck('a vendor can read the checklist', (select count(*)=28 from public.service_activities));
insert into public.service_activities (id,name) values (99,'Vendor injected');
update public.service_activities set name = 'hacked' where id = 1;
reset role;
select pg_temp.ck('a vendor cannot add or rename checklist items (RLS)', (select count(*)=0 from public.service_activities where id=99 or name='hacked'));

-- ===== existing services keep working =====
insert into public.vendor_services (id,vendor_id,service_category_id,name,price) select '30000000-0000-0000-0000-000000000009',va,cat,'Legacy puncture fix',120 from public.zz_fx;
select pg_temp.ck('a service created without the new columns is a custom service with no activities', (select service_template='custom' and included_activity_ids='{}' from public.vendor_services where id='30000000-0000-0000-0000-000000000009'));

-- ===== vendor_services: template + activities =====
insert into public.vendor_services (id,vendor_id,service_category_id,name,price,description,estimated_duration_minutes,service_template,included_activity_ids)
  select '30000000-0000-0000-0000-000000000001',va,cat,'Safety Service',500,'Safety check',60,'safety','{11,1,5,5}' from public.zz_fx;
select pg_temp.ck('activities are stored de-duplicated and sorted', (select included_activity_ids='{1,5,11}' from public.vendor_services where id='30000000-0000-0000-0000-000000000001'));
select pg_temp.err('an unknown activity id is refused by the database', $$insert into public.vendor_services (vendor_id,service_category_id,name,price,service_template,included_activity_ids) select va,cat,'X',1,'custom','{1,99}' from public.zz_fx$$, 'unknown or inactive');
update public.service_activities set is_active = false where id = 7;
select pg_temp.err('a retired activity cannot be newly selected', $$update public.vendor_services set included_activity_ids='{7}' where id='30000000-0000-0000-0000-000000000001'$$, 'unknown or inactive');
update public.service_activities set is_active = true where id = 7;
select pg_temp.err('an unknown package key is refused', $$insert into public.vendor_services (vendor_id,service_category_id,name,price,service_template) select va,cat,'Y',1,'premium' from public.zz_fx$$, 'vendor_services_template_valid');
select pg_temp.err('a dealer cannot have two Safety Services', $$insert into public.vendor_services (vendor_id,service_category_id,name,price,service_template) select va,cat,'Safety Two',1,'safety' from public.zz_fx$$, 'vendor_services_one_template_per_vendor');
insert into public.vendor_services (vendor_id,service_category_id,name,price,service_template) select vb,cat,'Safety Service',650,'safety' from public.zz_fx;
select pg_temp.ck('another dealer has its own Safety Service at its own price', (select count(*)=2 and count(distinct price)=2 from public.vendor_services where service_template='safety'));
insert into public.vendor_services (vendor_id,service_category_id,name,price,service_template) select va,cat,'Custom A',10,'custom' from public.zz_fx;
insert into public.vendor_services (vendor_id,service_category_id,name,price,service_template) select va,cat,'Custom B',20,'custom' from public.zz_fx;
select pg_temp.ck('any number of custom services is allowed', (select count(*)=3 from public.vendor_services where vendor_id=(select va from public.zz_fx) and service_template='custom'));
select pg_temp.ck('a dealer may offer only some packages (General/Overhaul absent for Alpha)', (select count(*)=0 from public.vendor_services where vendor_id=(select va from public.zz_fx) and service_template in ('general','overhaul')));

-- RLS: a vendor sets its own service through the Data API but cannot put unknown activities in
select set_config('request.jwt.claim.sub', :'ua', false); set role authenticated;
update public.vendor_services set included_activity_ids = '{2,3}' where id = '30000000-0000-0000-0000-000000000001';
select pg_temp.err('a vendor cannot select unknown activities even directly through the API', $$update public.vendor_services set included_activity_ids = '{500}' where id = '30000000-0000-0000-0000-000000000001'$$, 'unknown or inactive');
update public.vendor_services set price = 1 where vendor_id = (select vb from public.zz_fx);
reset role;
select pg_temp.ck('a vendor can change its own activities', (select included_activity_ids='{2,3}' from public.vendor_services where id='30000000-0000-0000-0000-000000000001'));
select pg_temp.ck('a vendor cannot change another dealer''s service price (RLS)', (select count(*)=0 from public.vendor_services where price=1));
update public.vendor_services set included_activity_ids = '{1,5,11}' where id = '30000000-0000-0000-0000-000000000001';

-- ===== booking snapshot =====
create or replace function pg_temp.pl(p_cust uuid, p_svc uuid, p_day date, p_start text) returns jsonb language sql as $$
 select jsonb_build_object('customer_id',p_cust,'service_id',p_svc,'issue_description','Brakes squeal and chain skips','preferred_date',p_day,'slot_start',p_start,'slot_end',(p_start::time + interval '1 hour')::text,'needs_pickup_dropoff',false) $$;
select public.create_service_booking(pg_temp.pl(:'c1', '30000000-0000-0000-0000-000000000001', current_date + 3, '10:00'));
select pg_temp.ck('booking snapshots name, description, package and price', (select service_name='Safety Service' and service_description='Safety check' and service_template='safety' and estimated_price=500 and estimated_duration_minutes=60 from public.service_bookings));
select pg_temp.ck('booking snapshots the included activities with their names, in checklist order', (select included_activities = '[{"id":1,"name":"Frame alignment check and visual damage inspection"},{"id":5,"name":"Tyre condition and pressure check"},{"id":11,"name":"Bolt Torque check"}]'::jsonb from public.service_bookings));
-- the dealer edits the live service and the platform renames a checklist item: the booking does not change
update public.vendor_services set name='Safety Plus', description='Changed', price=999, service_template='custom', included_activity_ids='{28}' where id='30000000-0000-0000-0000-000000000001';
update public.service_activities set name = 'Tyre check (renamed)' where id = 5;
select pg_temp.ck('later edits of the service or the checklist never change an existing booking', (select service_name='Safety Service' and service_description='Safety check' and service_template='safety' and estimated_price=500
   and included_activities->1->>'name'='Tyre condition and pressure check' and jsonb_array_length(included_activities)=3 from public.service_bookings));
select public.create_service_booking(pg_temp.pl(:'c1', '30000000-0000-0000-0000-000000000001', current_date + 4, '10:00'));
select pg_temp.ck('a NEW booking of the edited service gets the new snapshot', (select service_name='Safety Plus' and estimated_price=999 and service_template='custom' and included_activities='[{"id":28,"name":"Bicycle Care advice"}]'::jsonb from public.service_bookings order by created_at desc limit 1));
select public.create_service_booking(pg_temp.pl(:'c1', '30000000-0000-0000-0000-000000000009', current_date + 5, '10:00'));
select pg_temp.ck('a service with no activities snapshots an empty list (nothing invented)', (select included_activities='[]'::jsonb and service_template='custom' from public.service_bookings where service_name='Legacy puncture fix'));

-- ===== the snapshot is protected =====
select set_config('request.jwt.claim.sub', :'ua', false);
select pg_temp.err('a non-privileged session cannot rewrite the activity snapshot', $$update public.service_bookings set included_activities='[]' where service_name='Safety Service'$$, 'only vendor-managed');
select pg_temp.err('a non-privileged session cannot rewrite the service name', $$update public.service_bookings set service_name='Free' where service_name='Safety Service'$$, 'only vendor-managed');
select pg_temp.err('a non-privileged session cannot rewrite the description', $$update public.service_bookings set service_description='x' where service_name='Safety Service'$$, 'only vendor-managed');
select set_config('request.jwt.claim.sub', '', false);
select pg_temp.ck('the snapshot is untouched after the refused edits', (select included_activities->>0 is not null and service_name='Safety Service' from public.service_bookings where service_name='Safety Service'));
select pg_temp.ck('the backend (service role / SQL) path still moves bookings through the status machine', (select public.accept_service_booking((select id from public.service_bookings where service_name='Safety Service'), (select va from public.zz_fx), null, null, null, null, null) is not null));

-- ===== pre-existing bookings =====
select pg_temp.ck('INVARIANT every booking has a JSON array of activities', (select count(*)=0 from public.service_bookings where jsonb_typeof(included_activities) <> 'array'));
select set_config('request.jwt.claim.sub', :'c1', false); set role authenticated;
select pg_temp.ck('customer reads their own snapshot', (select count(*)=3 from public.service_bookings where jsonb_typeof(included_activities)='array'));
reset role;
select set_config('request.jwt.claim.sub', :'ub', false); set role authenticated;
select pg_temp.ck('another vendor sees none of these bookings', (select count(*)=0 from public.service_bookings));
reset role;
