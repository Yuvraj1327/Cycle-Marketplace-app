-- 24: product ratings & reviews.
--
--  * product_reviews: one review per (customer, order item). Only a customer whose order item was DELIVERED, in a non-cancelled order whose
--    payment is verified (payment_status = 'successful'), can review it. The rule is enforced by a trigger, so it holds no matter which
--    code path inserts the row. Reviews are written by the backend (service role) only; the API roles can only READ published reviews.
--  * review-images bucket: PUBLIC read (reviews are public), customers upload into their own folder  <customer_id>/<order_item_id>/<file>.
--    5 MB, jpeg/png/webp. The backend re-validates every registered path and file.
--  * product_review_stats(): average + count + 1..5 distribution computed from the actual rows (service role, called by the backend).

create table public.product_reviews (
  id            uuid primary key default gen_random_uuid(),
  product_id    uuid not null references public.products (id) on delete cascade,
  customer_id   uuid not null references public.profiles (id) on delete cascade,
  order_item_id uuid not null references public.order_items (id) on delete cascade,
  rating        smallint not null check (rating between 1 and 5),
  body          text not null check (char_length(btrim(body)) between 3 and 2000),
  image_paths   text[] not null default '{}' check (cardinality(image_paths) <= 2),
  is_published  boolean not null default true,      -- room for moderation; unpublished reviews are visible to their author only
  created_at    timestamptz not null default now(),
  updated_at    timestamptz not null default now(),
  edited_at     timestamptz,
  constraint product_reviews_one_per_item unique (customer_id, order_item_id)
);
create index product_reviews_product_idx on public.product_reviews (product_id, created_at desc) where is_published;
create index product_reviews_customer_idx on public.product_reviews (customer_id);
create index product_reviews_order_item_idx on public.product_reviews (order_item_id);
create trigger product_reviews_set_updated_at before update on public.product_reviews
  for each row execute function public.set_updated_at();

-- eligibility + immutability, enforced in the database
create or replace function public.validate_product_review()
returns trigger language plpgsql set search_path = ''
as $$
declare
  v record;
begin
  if tg_op = 'UPDATE' then
    if new.product_id <> old.product_id or new.customer_id <> old.customer_id or new.order_item_id <> old.order_item_id then
      raise exception 'CM:review_immutable:product, customer and order item cannot change' using errcode = 'P0001';
    end if;
    return new;
  end if;

  select oi.product_id, o.customer_id, o.status as order_status, o.payment_status, vo.status as vendor_status
    into v
    from public.order_items oi
    join public.orders o on o.id = oi.order_id
    join public.vendor_orders vo on vo.id = oi.vendor_order_id
   where oi.id = new.order_item_id;

  if not found or v.customer_id is distinct from new.customer_id or v.product_id is distinct from new.product_id then
    raise exception 'CM:review_not_eligible:order item does not belong to this customer and product' using errcode = 'P0001';
  end if;
  if v.vendor_status <> 'delivered' or v.order_status = 'cancelled' or v.payment_status <> 'successful' then
    raise exception 'CM:review_not_eligible:the item must be delivered and paid' using errcode = 'P0001';
  end if;
  return new;
end;
$$;
create trigger product_reviews_validate before insert or update on public.product_reviews
  for each row execute function public.validate_product_review();

-- RLS: everyone reads published reviews of publicly visible products; the author also reads their own. No client write policies at all.
alter table public.product_reviews enable row level security;
create policy product_reviews_select on public.product_reviews for select to anon, authenticated
  using (
    (is_published and exists (select 1 from public.products p where p.id = product_id))   -- the subquery is itself subject to products RLS
    or customer_id = (select auth.uid())
    or public.is_admin()
  );
-- older Supabase projects auto-grant every privilege on new tables: take the write privileges away explicitly (RLS has no write policy either)
revoke insert, update, delete, truncate, references, trigger on public.product_reviews from anon, authenticated;
grant select on public.product_reviews to anon, authenticated;

-- rating summary from the real rows; backend (service role) only
create or replace function public.product_review_stats(p_product_id uuid)
returns table (review_count integer, average_rating numeric, rating_1 integer, rating_2 integer, rating_3 integer, rating_4 integer, rating_5 integer)
language sql stable set search_path = ''
as $$
  select count(*)::integer,
         coalesce(round(avg(r.rating)::numeric, 2), 0),
         (count(*) filter (where r.rating = 1))::integer, (count(*) filter (where r.rating = 2))::integer,
         (count(*) filter (where r.rating = 3))::integer, (count(*) filter (where r.rating = 4))::integer,
         (count(*) filter (where r.rating = 5))::integer
    from public.product_reviews r
   where r.product_id = p_product_id and r.is_published;
$$;
revoke execute on function public.product_review_stats(uuid) from public, anon, authenticated;
grant  execute on function public.product_review_stats(uuid) to service_role;

-- review photos
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('review-images', 'review-images', true, 5242880, array['image/jpeg','image/png','image/webp'])
on conflict (id) do nothing;

create policy review_images_public_read on storage.objects for select to anon, authenticated
  using (bucket_id = 'review-images');
create policy review_images_customer_write on storage.objects for all to authenticated
  using (bucket_id = 'review-images' and (storage.foldername(name))[1] = (select auth.uid())::text and public.current_user_role() = 'customer')
  with check (bucket_id = 'review-images' and (storage.foldername(name))[1] = (select auth.uid())::text and public.current_user_role() = 'customer');
