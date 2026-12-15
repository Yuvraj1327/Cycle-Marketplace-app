-- Behavioural tests of migration 25 (address coordinates + immutable delivery snapshot). Prints PASS/FAIL lines.
\set ON_ERROR_STOP off
\pset tuples_only on
\pset format unaligned
create or replace function pg_temp.ck(label text, cond boolean) returns text language sql as $$ select case when coalesce(cond,false) then 'PASS ' else 'FAIL ' end || label $$;
create or replace function pg_temp.err(label text, stmt text, code text) returns text language plpgsql as $$
begin execute stmt; return 'FAIL ' || label || ' (no error)';
exception when others then return case when sqlerrm like '%' || code || '%' then 'PASS ' else 'FAIL ' end || label || case when sqlerrm like '%'||code||'%' then '' else ' (got: ' || sqlerrm || ')' end; end $$;

insert into auth.users (id,email,raw_user_meta_data) values ('00000000-0000-0000-0000-0000000000c1','c1@x.t','{}');
\set c1 '00000000-0000-0000-0000-0000000000c1'

insert into public.user_addresses (user_id, recipient_name, phone, address_line1, city, state, postal_code) values (:'c1','Asha','+919800000001','12 MG Road','Pune','Maharashtra','411001');
select pg_temp.ck('address without coordinates is valid', (select latitude is null and longitude is null from public.user_addresses));
update public.user_addresses set latitude = 18.520430, longitude = 73.856744;
select pg_temp.ck('coordinates stored with 6 decimals', (select latitude = 18.520430 and longitude = 73.856744 from public.user_addresses));
select pg_temp.err('latitude alone is refused', $$update public.user_addresses set latitude = 10, longitude = null$$, 'user_addresses_coordinates_valid');
select pg_temp.err('longitude alone is refused', $$update public.user_addresses set latitude = null, longitude = 10$$, 'user_addresses_coordinates_valid');
select pg_temp.err('latitude above 90 is refused', $$update public.user_addresses set latitude = 90.5, longitude = 10$$, 'user_addresses_coordinates_valid');
select pg_temp.err('latitude below -90 is refused', $$update public.user_addresses set latitude = -91, longitude = 10$$, 'user_addresses_coordinates_valid');
select pg_temp.err('longitude above 180 is refused', $$update public.user_addresses set latitude = 10, longitude = 180.5$$, 'user_addresses_coordinates_valid');
select pg_temp.err('longitude below -180 is refused', $$update public.user_addresses set latitude = 10, longitude = -181$$, 'user_addresses_coordinates_valid');
update public.user_addresses set latitude = null, longitude = null;
select pg_temp.ck('both coordinates can be cleared together', (select latitude is null and longitude is null from public.user_addresses));
update public.user_addresses set latitude = 90, longitude = -180;
select pg_temp.ck('boundary values are accepted', (select latitude = 90 and longitude = -180 from public.user_addresses));

insert into public.orders (id, customer_id, status, payment_status, payment_method, delivery_address, subtotal, total_amount)
  values ('20000000-0000-0000-0000-000000000001', :'c1', 'pending', 'pending', 'cod', '{"city":"Pune","latitude":18.52}'::jsonb, 1000, 1000);
select pg_temp.err('order delivery address cannot be rewritten', $$update public.orders set delivery_address = '{"city":"Delhi"}'::jsonb$$, 'address_snapshot_immutable');
select pg_temp.err('coordinates cannot be stripped from an order', $$update public.orders set delivery_address = '{"city":"Pune"}'::jsonb$$, 'address_snapshot_immutable');
select pg_temp.ck('snapshot unchanged after refused updates', (select delivery_address = '{"city":"Pune","latitude":18.52}'::jsonb from public.orders));
update public.orders set status = 'confirmed';
select pg_temp.ck('other order columns are still updatable', (select status = 'confirmed' from public.orders));
update public.orders set delivery_address = delivery_address;
select pg_temp.ck('rewriting the same snapshot is a no-op', (select delivery_address = '{"city":"Pune","latitude":18.52}'::jsonb from public.orders));
delete from public.user_addresses;
select pg_temp.ck('deleting a saved address leaves the order snapshot intact', (select delivery_address ->> 'city' = 'Pune' from public.orders));
