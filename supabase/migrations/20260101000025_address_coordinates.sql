-- 25: optional GPS coordinates on saved addresses + an immutable order delivery snapshot.
--
--  * user_addresses.latitude / longitude: set only when the customer used "Use Current Location" on the Add Address screen and chose to share it.
--    Both or neither; valid ranges enforced here. Coordinates are copied into orders.delivery_address at checkout (a snapshot).
--  * orders.delivery_address can never be changed after the order exists, whoever (or whatever) tries: later address edits must not move an order.

alter table public.user_addresses
  add column latitude  numeric(9,6),
  add column longitude numeric(9,6),
  add constraint user_addresses_coordinates_valid check (
    (latitude is null and longitude is null)
    or (latitude is not null and longitude is not null
       and latitude between -90 and 90 and longitude between -180 and 180)
  );

create or replace function public.orders_keep_delivery_address()
returns trigger language plpgsql set search_path = ''
as $$
begin
  if new.delivery_address is distinct from old.delivery_address then
    raise exception 'CM:address_snapshot_immutable:the delivery address of an order cannot be changed' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
create trigger orders_delivery_address_immutable before update on public.orders
  for each row execute function public.orders_keep_delivery_address();
