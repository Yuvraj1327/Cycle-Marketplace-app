-- Behavioural tests of migration 24 (product reviews). Prints PASS/FAIL lines.
\set ON_ERROR_STOP off
\pset tuples_only on
\pset format unaligned
create or replace function pg_temp.ck(label text, cond boolean) returns text language sql as $$ select case when coalesce(cond,false) then 'PASS ' else 'FAIL ' end || label $$;
create or replace function pg_temp.err(label text, stmt text, code text) returns text language plpgsql as $$
begin execute stmt; return 'FAIL ' || label || ' (no error)';
exception when others then return case when sqlerrm like '%' || code || '%' then 'PASS ' else 'FAIL ' end || label || case when sqlerrm like '%'||code||'%' then '' else ' (got: ' || sqlerrm || ')' end; end $$;

insert into auth.users (id,email,raw_user_meta_data) values
 ('00000000-0000-0000-0000-0000000000a1','va@x.t','{"role":"vendor"}'),
 ('00000000-0000-0000-0000-0000000000c1','c1@x.t','{}'),('00000000-0000-0000-0000-0000000000c2','c2@x.t','{}');
insert into public.vendor_profiles (user_id,business_name,business_types,address_line1,city,state,postal_code,contact_phone,verification_status) values
 ('00000000-0000-0000-0000-0000000000a1','Alpha','{bicycle_shop}','a','Pune','MH','411001','+919800000001','approved');
insert into public.products (id,vendor_id,category_id,product_type,name,condition,price,stock_quantity,approval_status)
 select '10000000-0000-0000-0000-000000000001',v.id,c.id,'new_cycle','Bike','new',1000,5,'approved' from public.vendor_profiles v, public.categories c where c.slug='new-cycles';
insert into public.products (id,vendor_id,category_id,product_type,name,condition,price,stock_quantity,approval_status)
 select '10000000-0000-0000-0000-000000000002',v.id,c.id,'new_cycle','Other','new',1000,5,'approved' from public.vendor_profiles v, public.categories c where c.slug='new-cycles';
\set c1 '00000000-0000-0000-0000-0000000000c1'
\set c2 '00000000-0000-0000-0000-0000000000c2'
\set p1 '10000000-0000-0000-0000-000000000001'
\set p2 '10000000-0000-0000-0000-000000000002'

-- one order per scenario: (id suffix, customer, order status, payment status, vendor-order status)
create or replace function pg_temp.mk(n int, cust uuid, ostatus text, pstatus text, vstatus text) returns uuid language plpgsql as $$
declare oid uuid := ('20000000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid; vid uuid := ('21000000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid;
        iid uuid := ('22000000-0000-0000-0000-0000000000' || lpad(n::text, 2, '0'))::uuid;
begin
  insert into public.orders (id, customer_id, status, payment_status, payment_method, delivery_address, subtotal, total_amount)
    values (oid, cust, ostatus::public.order_status, pstatus::public.payment_status, 'online', '{}'::jsonb, 1000, 1000);
  insert into public.vendor_orders (id, order_id, vendor_id, status, subtotal, total_amount)
    select vid, oid, id, vstatus::public.vendor_order_status, 1000, 1000 from public.vendor_profiles limit 1;
  insert into public.order_items (id, order_id, vendor_order_id, product_id, product_name, unit_price, quantity, line_total)
    values (iid, oid, vid, '10000000-0000-0000-0000-000000000001', 'Bike', 1000, 1, 1000);
  return iid;
end $$;
select pg_temp.mk(1, :'c1', 'completed', 'successful', 'delivered');   -- eligible
select pg_temp.mk(2, :'c1', 'confirmed', 'successful', 'out_for_delivery'); -- not delivered
select pg_temp.mk(3, :'c1', 'cancelled', 'successful', 'delivered');    -- cancelled order
select pg_temp.mk(4, :'c1', 'completed', 'pending', 'delivered');       -- payment not verified
select pg_temp.mk(5, :'c1', 'pending', 'pending', 'pending');           -- pending
select pg_temp.mk(6, :'c1', 'completed', 'refunded', 'delivered');      -- refunded
\set i1 '22000000-0000-0000-0000-000000000001'
\set i2 '22000000-0000-0000-0000-000000000002'
\set i3 '22000000-0000-0000-0000-000000000003'
\set i4 '22000000-0000-0000-0000-000000000004'
\set i5 '22000000-0000-0000-0000-000000000005'
\set i6 '22000000-0000-0000-0000-000000000006'


insert into public.product_reviews (product_id, customer_id, order_item_id, rating, body) values (:'p1', :'c1', :'i1', 5, 'Great bike');
select pg_temp.ck('review stored', (select count(*) = 1 and bool_and(rating = 5 and is_published and image_paths = '{}') from public.product_reviews));
select pg_temp.err('undelivered item is refused', format($f$insert into public.product_reviews (product_id, customer_id, order_item_id, rating, body) values (%L,%L,%L,4,'Not yet')$f$, :'p1', :'c1', :'i2'), 'review_not_eligible');
select pg_temp.err('cancelled order is refused', format($f$insert into public.product_reviews (product_id, customer_id, order_item_id, rating, body) values (%L,%L,%L,4,'Cancelled')$f$, :'p1', :'c1', :'i3'), 'review_not_eligible');
select pg_temp.err('unverified payment is refused', format($f$insert into public.product_reviews (product_id, customer_id, order_item_id, rating, body) values (%L,%L,%L,4,'Unpaid')$f$, :'p1', :'c1', :'i4'), 'review_not_eligible');
select pg_temp.err('pending order is refused', format($f$insert into public.product_reviews (product_id, customer_id, order_item_id, rating, body) values (%L,%L,%L,4,'Pending')$f$, :'p1', :'c1', :'i5'), 'review_not_eligible');
select pg_temp.err('refunded payment is refused', format($f$insert into public.product_reviews (product_id, customer_id, order_item_id, rating, body) values (%L,%L,%L,4,'Refunded')$f$, :'p1', :'c1', :'i6'), 'review_not_eligible');
select pg_temp.err('another customer cannot review my order item', format($f$insert into public.product_reviews (product_id, customer_id, order_item_id, rating, body) values (%L,%L,%L,4,'Not mine')$f$, :'p1', :'c2', :'i1'), 'review_not_eligible');
select pg_temp.err('review must name the product that was bought', format($f$insert into public.product_reviews (product_id, customer_id, order_item_id, rating, body) values (%L,%L,%L,4,'Wrong product')$f$, :'p2', :'c1', :'i1'), 'review_not_eligible');
select pg_temp.err('one review per customer and order item', format($f$insert into public.product_reviews (product_id, customer_id, order_item_id, rating, body) values (%L,%L,%L,3,'Again')$f$, :'p1', :'c1', :'i1'), 'product_reviews_one_per_item');
select pg_temp.err('rating above 5 is refused', format($f$update public.product_reviews set rating = 6$f$), 'product_reviews_rating_check');
select pg_temp.err('rating 0 is refused', format($f$update public.product_reviews set rating = 0$f$), 'product_reviews_rating_check');
select pg_temp.err('blank text is refused', format($f$update public.product_reviews set body = '   '$f$), 'product_reviews_body_check');
select pg_temp.err('more than two photos are refused', format($f$update public.product_reviews set image_paths = array['a','b','c']$f$), 'product_reviews_image_paths_check');
select pg_temp.err('product cannot be changed on edit', format($f$update public.product_reviews set product_id = %L$f$, :'p2'), 'review_immutable');
select pg_temp.err('customer cannot be changed on edit', format($f$update public.product_reviews set customer_id = %L$f$, :'c2'), 'review_immutable');
update public.product_reviews set rating = 4, body = 'Edited text', edited_at = now();
select pg_temp.ck('edit keeps the single review and bumps updated_at', (select count(*) = 1 and rating = 4 and updated_at >= created_at from public.product_reviews group by rating, updated_at, created_at));

-- stats come from the real rows
select pg_temp.mk(7, :'c2', 'completed', 'successful', 'delivered');
insert into public.product_reviews (product_id, customer_id, order_item_id, rating, body) values (:'p1', :'c2', '22000000-0000-0000-0000-000000000007', 2, 'Meh bike');
select pg_temp.ck('stats: count, average and distribution', (select review_count = 2 and average_rating = 3.00 and rating_4 = 1 and rating_2 = 1 and rating_5 = 0 from public.product_review_stats(:'p1')));
select pg_temp.ck('stats for a product without reviews are zero', (select review_count = 0 and average_rating = 0 from public.product_review_stats(:'p2')));
update public.product_reviews set is_published = false where customer_id = :'c2';
select pg_temp.ck('unpublished reviews are not counted', (select review_count = 1 and average_rating = 4.00 from public.product_review_stats(:'p1')));

-- RLS / privileges
select pg_temp.ck('anon cannot call the stats function', not has_function_privilege('anon', 'public.product_review_stats(uuid)', 'execute'));
select pg_temp.ck('authenticated cannot call the stats function', not has_function_privilege('authenticated', 'public.product_review_stats(uuid)', 'execute'));
select pg_temp.ck('API roles cannot insert, update or delete reviews', not has_table_privilege('anon', 'public.product_reviews', 'insert') and not has_table_privilege('authenticated', 'public.product_reviews', 'insert')
  and not has_table_privilege('authenticated', 'public.product_reviews', 'update') and not has_table_privilege('authenticated', 'public.product_reviews', 'delete'));
set role anon;
select pg_temp.ck('anon sees published reviews of public products only', (select count(*) = 1 from public.product_reviews));
reset role;
select set_config('request.jwt.claim.sub', :'c2', false);
set role authenticated;
select pg_temp.ck('an author also sees their own unpublished review', (select count(*) = 2 from public.product_reviews));
reset role;
select pg_temp.ck('review-images bucket is public, 5 MB, images only', (select public and file_size_limit = 5242880 and allowed_mime_types = array['image/jpeg','image/png','image/webp'] from storage.buckets where id = 'review-images'));
