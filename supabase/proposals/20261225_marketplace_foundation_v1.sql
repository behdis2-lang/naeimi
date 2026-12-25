-- PROPOSAL ONLY — NOT A LIVE MIGRATION.
-- Marketplace foundation v1: sellers, memberships, catalog, variants, offers.
-- Reviewed against the current educational schema on 2026-12-25.
-- All objects use marketplace_ prefixes to avoid collisions with existing tables.
-- Do not apply until baseline/migration tracking, backup, staging and approval.

begin;

create table if not exists public.marketplace_sellers (
  id uuid primary key default gen_random_uuid(),
  seller_type text not null check (seller_type in ('growthino_direct','partner')),
  display_name text not null,
  slug text not null unique,
  legal_name text,
  status text not null default 'pending_review'
    check (status in ('draft','pending_review','approved','rejected','suspended','closed')),
  support_email text,
  support_phone text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.marketplace_seller_members (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.marketplace_sellers(id) on delete restrict,
  user_id uuid not null references auth.users(id) on delete restrict,
  member_role text not null check (member_role in ('owner','manager','catalog','inventory','orders')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (seller_id,user_id)
);

create table if not exists public.marketplace_admin_roles (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete restrict,
  admin_role text not null check (admin_role in ('operations','catalog','warehouse','finance','support','superadmin')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  unique (user_id,admin_role)
);

create table if not exists public.marketplace_categories (
  id uuid primary key default gen_random_uuid(),
  parent_id uuid references public.marketplace_categories(id) on delete restrict,
  name text not null,
  slug text not null unique,
  description text,
  sort_order integer not null default 0,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.marketplace_brands (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.marketplace_products (
  id uuid primary key default gen_random_uuid(),
  category_id uuid references public.marketplace_categories(id) on delete restrict,
  brand_id uuid references public.marketplace_brands(id) on delete set null,
  title text not null,
  slug text not null unique,
  description text,
  product_attributes jsonb not null default '{}'::jsonb,
  moderation_status text not null default 'draft'
    check (moderation_status in ('draft','pending_review','published','rejected','archived')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.marketplace_product_variants (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.marketplace_products(id) on delete restrict,
  sku text not null unique,
  barcode text,
  variant_name text,
  option_values jsonb not null default '{}'::jsonb,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.marketplace_seller_listings (
  id uuid primary key default gen_random_uuid(),
  seller_id uuid not null references public.marketplace_sellers(id) on delete restrict,
  variant_id uuid not null references public.marketplace_product_variants(id) on delete restrict,
  seller_sku text,
  price_irr bigint not null check (price_irr > 0),
  compare_at_price_irr bigint check (compare_at_price_irr is null or compare_at_price_irr >= price_irr),
  status text not null default 'pending_review'
    check (status in ('draft','pending_review','active','paused','rejected','archived')),
  handling_days smallint not null default 2 check (handling_days between 0 and 60),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (seller_id,variant_id),
  unique (seller_id,seller_sku)
);

create index if not exists marketplace_seller_members_user_idx
  on public.marketplace_seller_members(user_id) where is_active;
create index if not exists marketplace_seller_members_seller_idx
  on public.marketplace_seller_members(seller_id) where is_active;
create index if not exists marketplace_products_category_status_idx
  on public.marketplace_products(category_id,moderation_status);
create index if not exists marketplace_variants_product_idx
  on public.marketplace_product_variants(product_id);
create index if not exists marketplace_listings_variant_status_idx
  on public.marketplace_seller_listings(variant_id,status);
create index if not exists marketplace_listings_seller_status_idx
  on public.marketplace_seller_listings(seller_id,status);

create or replace function public.marketplace_seller_has_any_role(
  p_seller_id uuid,
  p_roles text[]
) returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.marketplace_seller_members sm
    where sm.seller_id = p_seller_id
      and sm.user_id = (select auth.uid())
      and sm.is_active = true
      and sm.member_role = any(p_roles)
  );
$function$;

create or replace function public.marketplace_has_admin_role(
  p_roles text[] default array['superadmin']::text[]
) returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.marketplace_admin_roles ar
    where ar.user_id = (select auth.uid())
      and ar.is_active = true
      and (ar.admin_role = any(p_roles) or ar.admin_role = 'superadmin')
  );
$function$;

revoke all on function public.marketplace_seller_has_any_role(uuid,text[]) from public, anon;
revoke all on function public.marketplace_has_admin_role(text[]) from public, anon;
grant execute on function public.marketplace_seller_has_any_role(uuid,text[]) to authenticated, service_role;
grant execute on function public.marketplace_has_admin_role(text[]) to authenticated, service_role;

alter table public.marketplace_sellers enable row level security;
alter table public.marketplace_seller_members enable row level security;
alter table public.marketplace_admin_roles enable row level security;
alter table public.marketplace_categories enable row level security;
alter table public.marketplace_brands enable row level security;
alter table public.marketplace_products enable row level security;
alter table public.marketplace_product_variants enable row level security;
alter table public.marketplace_seller_listings enable row level security;

-- Explicit grants: migrations may be owned by different roles with different
-- default privileges. Start by removing inherited grants, then grant only
-- what each client role requires. RLS remains the row-level authorization layer.
revoke all on public.marketplace_sellers, public.marketplace_seller_members,
  public.marketplace_admin_roles, public.marketplace_categories,
  public.marketplace_brands, public.marketplace_products,
  public.marketplace_product_variants, public.marketplace_seller_listings
  from anon, authenticated;

grant select on public.marketplace_categories, public.marketplace_brands,
  public.marketplace_products, public.marketplace_product_variants,
  public.marketplace_seller_listings to anon, authenticated;

grant select on public.marketplace_sellers to authenticated;
-- Seller profile/status writes must use reviewed server-side operations.
grant select on public.marketplace_seller_members,
  public.marketplace_admin_roles to authenticated;

grant insert, update, delete on public.marketplace_categories,
  public.marketplace_brands, public.marketplace_products,
  public.marketplace_product_variants to authenticated;

grant insert, update, delete on public.marketplace_seller_listings to authenticated;

revoke all on public.marketplace_sellers,
  public.marketplace_seller_members, public.marketplace_admin_roles
  from anon;

-- Seller membership is self-readable; assignment is service/admin controlled.
create policy marketplace_seller_members_read_self
on public.marketplace_seller_members for select to authenticated
using (user_id = (select auth.uid()) or public.marketplace_has_admin_role(array['operations','superadmin']));

create policy marketplace_admin_roles_read_self
on public.marketplace_admin_roles for select to authenticated
using (user_id = (select auth.uid()) or public.marketplace_has_admin_role(array['superadmin']));

create policy marketplace_sellers_read_member
on public.marketplace_sellers for select to authenticated
using (
  public.marketplace_seller_has_any_role(id,array['owner','manager','catalog','inventory','orders'])
  or public.marketplace_has_admin_role(array['operations','support','finance','superadmin'])
);

create policy marketplace_categories_public_read
on public.marketplace_categories for select to anon,authenticated
using (is_active = true);

create policy marketplace_categories_admin_manage
on public.marketplace_categories for all to authenticated
using (public.marketplace_has_admin_role(array['catalog','operations','superadmin']))
with check (public.marketplace_has_admin_role(array['catalog','operations','superadmin']));

create policy marketplace_brands_public_read
on public.marketplace_brands for select to anon,authenticated
using (is_active = true);

create policy marketplace_brands_admin_manage
on public.marketplace_brands for all to authenticated
using (public.marketplace_has_admin_role(array['catalog','operations','superadmin']))
with check (public.marketplace_has_admin_role(array['catalog','operations','superadmin']));

create policy marketplace_products_public_read
on public.marketplace_products for select to anon,authenticated
using (moderation_status = 'published');

create policy marketplace_products_admin_manage
on public.marketplace_products for all to authenticated
using (public.marketplace_has_admin_role(array['catalog','operations','superadmin']))
with check (public.marketplace_has_admin_role(array['catalog','operations','superadmin']));

create policy marketplace_variants_public_read
on public.marketplace_product_variants for select to anon,authenticated
using (
  is_active = true
  and exists (
    select 1 from public.marketplace_products p
    where p.id = product_id and p.moderation_status = 'published'
  )
);

create policy marketplace_variants_admin_manage
on public.marketplace_product_variants for all to authenticated
using (public.marketplace_has_admin_role(array['catalog','operations','superadmin']))
with check (public.marketplace_has_admin_role(array['catalog','operations','superadmin']));

create or replace function public.marketplace_listing_is_public(
  p_seller_id uuid,
  p_variant_id uuid
) returns boolean
language sql stable security definer
set search_path = ''
as $function$
  select exists (
    select 1
    from public.marketplace_sellers s
    join public.marketplace_seller_listings sl
      on sl.seller_id = s.id
    join public.marketplace_product_variants v
      on v.id = sl.variant_id
    join public.marketplace_products p
      on p.id = v.product_id
    where s.id = p_seller_id
      and sl.variant_id = p_variant_id
      and sl.status = 'active'
      and s.status = 'approved'
      and v.is_active = true
      and p.moderation_status = 'published'
  );
$function$;

revoke all on function public.marketplace_listing_is_public(uuid,uuid)
  from public, anon, authenticated;
grant execute on function public.marketplace_listing_is_public(uuid,uuid)
  to anon, authenticated, service_role;

create policy marketplace_listings_public_read
on public.marketplace_seller_listings for select to anon,authenticated
using (
  public.marketplace_listing_is_public(seller_id,variant_id)
);

create policy marketplace_listings_seller_insert
on public.marketplace_seller_listings for insert to authenticated
with check (
  status in ('draft','pending_review','paused')
  and public.marketplace_seller_has_any_role(seller_id,array['owner','manager','catalog'])
);

create policy marketplace_listings_seller_update
on public.marketplace_seller_listings for update to authenticated
using (public.marketplace_seller_has_any_role(seller_id,array['owner','manager','catalog']))
with check (
  status in ('draft','pending_review','paused')
  and public.marketplace_seller_has_any_role(seller_id,array['owner','manager','catalog'])
);

create policy marketplace_listings_admin_manage
on public.marketplace_seller_listings for all to authenticated
using (public.marketplace_has_admin_role(array['catalog','operations','superadmin']))
with check (public.marketplace_has_admin_role(array['catalog','operations','superadmin']));

commit;

-- IMPORTANT DESIGN NOTES / PRE-APPLY GATES:
-- 1) This is a draft, not an approved migration; do not run in production.
-- 2) No changes are made to existing profiles, courses, orders, support_tickets,
--    lessons, enrollments, media_assets or Storage buckets.
-- 3) No seller self-registration path is included; seller creation and initial
--    owner membership must be a server-side transaction after review.
-- 4) The first release intentionally lets sellers list approved catalog
--    variants; seller-submitted new product creation needs a moderation workflow.
-- 5) Currency is stored in integer IRR (rials); UI displays Toman by dividing
--    by 10. This contract must be confirmed before any payment integration.
-- 6) Inventory, reservations, orders, payments, shipping and finance are NOT
--    included in this foundation proposal.
-- 7) Explicit table grants are included because default privileges differ by object owner.
-- 8) Public listing visibility uses a boolean SECURITY DEFINER helper so anon does not need SELECT on private seller records.
-- 9) Seller clients cannot change seller approval status or self-approve listings.
-- 10) Before applying: verify helper-function ownership/grants, policy syntax,
--    role matrix, RLS tests, baseline and rollback in an isolated staging DB.
