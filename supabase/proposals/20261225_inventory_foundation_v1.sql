-- PROPOSAL ONLY. DO NOT RUN ON THE LIVE PROJECT.
-- Growthino inventory foundation draft. Requires independent review and staging tests.
begin;

create table if not exists public.marketplace_warehouses (
 id uuid primary key default gen_random_uuid(),
 seller_id uuid references public.marketplace_sellers(id) on delete restrict,
 code text not null unique,
 name text not null,
 status text not null default 'active' check(status in ('active','inactive')),
 created_at timestamptz not null default now()
);

create table if not exists public.marketplace_inventory_balances (
 id uuid primary key default gen_random_uuid(),
 listing_id uuid not null references public.marketplace_seller_listings(id) on delete restrict,
 warehouse_id uuid not null references public.marketplace_warehouses(id) on delete restrict,
 on_hand bigint not null default 0 check(on_hand >= 0),
 reserved bigint not null default 0 check(reserved >= 0),
 unavailable bigint not null default 0 check(unavailable >= 0),
 low_stock_threshold bigint not null default 3 check(low_stock_threshold >= 0),
 version bigint not null default 1,
 updated_at timestamptz not null default now(),
 unique(listing_id,warehouse_id),
 check(reserved + unavailable <= on_hand)
);

create table if not exists public.marketplace_inventory_reservations (
 id uuid primary key default gen_random_uuid(),
 listing_id uuid not null references public.marketplace_seller_listings(id) on delete restrict,
 warehouse_id uuid not null references public.marketplace_warehouses(id) on delete restrict,
 customer_id uuid not null references auth.users(id) on delete restrict,
 order_id uuid,
 quantity bigint not null check(quantity > 0),
 idempotency_key text not null unique,
 status text not null default 'active' check(status in ('active','committed','released','expired')),
 expires_at timestamptz not null,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);

create table if not exists public.marketplace_inventory_movements (
 id uuid primary key default gen_random_uuid(),
 listing_id uuid not null references public.marketplace_seller_listings(id) on delete restrict,
 warehouse_id uuid not null references public.marketplace_warehouses(id) on delete restrict,
 movement_type text not null check(movement_type in ('receive','reserve','release','sale','adjustment','damage','return_quarantine','restock','transfer_out','transfer_in')),
 on_hand_delta bigint not null default 0,
 reserved_delta bigint not null default 0,
 unavailable_delta bigint not null default 0,
 reference_type text,
 reference_id text,
 reason text not null,
 actor_user_id uuid references auth.users(id) on delete restrict,
 idempotency_key text unique,
 created_at timestamptz not null default now()
);

create index if not exists marketplace_inventory_listing_idx on public.marketplace_inventory_balances(listing_id);
create index if not exists marketplace_inventory_warehouse_idx on public.marketplace_inventory_balances(warehouse_id);
create index if not exists marketplace_reservations_expiry_idx on public.marketplace_inventory_reservations(expires_at) where status='active';
create index if not exists marketplace_movements_listing_time_idx on public.marketplace_inventory_movements(listing_id,created_at desc);

alter table public.marketplace_warehouses enable row level security;
alter table public.marketplace_inventory_balances enable row level security;
alter table public.marketplace_inventory_reservations enable row level security;
alter table public.marketplace_inventory_movements enable row level security;

revoke all on public.marketplace_warehouses,public.marketplace_inventory_balances,
 public.marketplace_inventory_reservations,public.marketplace_inventory_movements from anon,authenticated;

-- Deliberately no direct client write grants. Public availability should be exposed
-- by a narrowly scoped server function returning only available and stock_state.
-- Exact seller/admin read policies and RPCs are a separate security-reviewed migration;
-- do not enable client reads until ownership checks have been tested with two sellers.

commit;

-- Required server-side transaction contracts (not implemented by this DDL draft):
-- reserve_cart(all lines, customer, idempotency key): lock all balances in stable ID order;
-- validate all quantities; all-or-nothing reservation; create reservation rows; increment reserved.
-- release_reservation(id): lock balance; only active rows can release; idempotent.
-- commit_paid_reservation(id, verified_payment_reference): verify payment server-side;
-- only active reservation can commit; decrement on_hand and reserved exactly once.
-- adjust_inventory(...): reason required, role/warehouse ownership checked, append-only movement.
-- receive_stock(...): authorized warehouse receipt and append-only movement.
-- expire_reservations(): service-role-only bounded batch; release only expired active rows.
-- transfer_stock(...): dispatch then receive; linked paired movements; no negative available.
-- All RPCs must use fixed search_path, least privilege, auth checks, stable lock ordering,
-- idempotency keys and explicit audit fields. No SECURITY DEFINER function is granted
-- until owner, search_path, execute grants and RLS bypass implications are reviewed.
