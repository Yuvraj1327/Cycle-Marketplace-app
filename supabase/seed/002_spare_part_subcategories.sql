-- Sub-categories of "Spare Parts" (the photo tiles in the customer app's product list). Run after 001_reference_categories.sql.
-- Safe to re-run: existing slugs are left alone. No products, prices or users.
insert into public.categories (parent_id, kind, name, slug, sort_order)
select p.id, 'spare_part', v.name, v.slug, v.sort_order
from public.categories p
cross join (values
  ('Brakes',             'brakes',             1),
  ('Gears & Drivetrain', 'gears-drivetrain',   2),
  ('Crankset',           'crankset',           3),
  ('Tyres',              'tyres',              4),
  ('Forks',              'forks',              5),
  ('Pedals',             'pedals',             6),
  ('Saddle',             'saddle',             7),
  ('Handlebar & Stem',   'handlebar-stem',     8)
) as v(name, slug, sort_order)
where p.slug = 'spare-parts'
on conflict (slug) do nothing;
