-- PROPOSAL ONLY. DEPENDS ON marketplace foundation + inventory proposals.
-- No live schema has been changed. Apply only after baseline, staging and explicit approval.
begin;

create table if not exists public.marketplace_orders (
 id uuid primary key default gen_random_uuid(),
 order_number text not null unique,
 customer_id uuid not null references auth.users(id) on delete restrict,
 status text not null default 'pending_payment'
   check(status in ('pending_payment','paid','processing','partially_shipped','shipped','completed','cancelled','refund_pending','partially_refunded','refunded')),
 currency char(3) not null default 'IRR' check(currency='IRR'),
 subtotal_irr bigint not null check(subtotal_irr >= 0),
 discount_irr bigint not null default 0 check(discount_irr >= 0),
 shipping_irr bigint not null default 0 check(shipping_irr >= 0),
 total_irr bigint not null check(total_irr >= 0),
 shipping_address_snapshot jsonb not null,
 pricing_snapshot jsonb not null,
 idempotency_key text not null,
 expires_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 check(total_irr = subtotal_irr - discount_irr + shipping_irr),
 check(discount_irr <= subtotal_irr),
 unique(customer_id,idempotency_key)
);

create table if not exists public.marketplace_seller_orders (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.marketplace_orders(id) on delete restrict,
 seller_id uuid not null references public.marketplace_sellers(id) on delete restrict,
 status text not null default 'pending_payment'
   check(status in ('pending_payment','paid','accepted','processing','ready_to_ship','partially_shipped','shipped','completed','cancelled','return_pending','partially_refunded','refunded')),
 subtotal_irr bigint not null check(subtotal_irr >= 0),
 shipping_irr bigint not null default 0 check(shipping_irr >= 0),
 commission_irr bigint not null default 0 check(commission_irr >= 0),
 seller_net_irr bigint not null default 0 check(seller_net_irr >= 0),
 commission_snapshot jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(order_id,seller_id)
);

create table if not exists public.marketplace_order_items (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.marketplace_orders(id) on delete restrict,
 seller_order_id uuid not null references public.marketplace_seller_orders(id) on delete restrict,
 seller_id uuid not null references public.marketplace_sellers(id) on delete restrict,
 listing_id uuid not null references public.marketplace_seller_listings(id) on delete restrict,
 variant_id uuid not null references public.marketplace_product_variants(id) on delete restrict,
 product_title_snapshot text not null,
 variant_snapshot jsonb not null default '{}'::jsonb,
 sku_snapshot text not null,
 quantity bigint not null check(quantity > 0),
 unit_price_irr bigint not null check(unit_price_irr > 0),
 discount_irr bigint not null default 0 check(discount_irr >= 0),
 line_total_irr bigint not null check(line_total_irr >= 0),
 created_at timestamptz not null default now(),
 check(discount_irr <= unit_price_irr * quantity)
);

-- Integrity hardening: prevent an order item from pointing to a seller order
-- or listing that belongs to a different order/seller/variant.
-- Composite unique keys are intentional FK targets, even where an ID is
-- independently unique. Guarded for safe re-application of this proposal.
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'marketplace_seller_orders_id_order_seller_uq') then
    alter table public.marketplace_seller_orders
      add constraint marketplace_seller_orders_id_order_seller_uq
      unique (id, order_id, seller_id);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'marketplace_seller_listings_id_seller_variant_uq') then
    alter table public.marketplace_seller_listings
      add constraint marketplace_seller_listings_id_seller_variant_uq
      unique (id, seller_id, variant_id);
  end if;
  if not exists (select 1 from pg_constraint where conname = 'marketplace_order_items_seller_order_consistency_fk') then
    alter table public.marketplace_order_items
      add constraint marketplace_order_items_seller_order_consistency_fk
      foreign key (seller_order_id, order_id, seller_id)
      references public.marketplace_seller_orders (id, order_id, seller_id)
      on delete restrict;
  end if;
  if not exists (select 1 from pg_constraint where conname = 'marketplace_order_items_listing_consistency_fk') then
    alter table public.marketplace_order_items
      add constraint marketplace_order_items_listing_consistency_fk
      foreign key (listing_id, seller_id, variant_id)
      references public.marketplace_seller_listings (id, seller_id, variant_id)
      on delete restrict;
  end if;
end $$;

create table if not exists public.marketplace_payment_attempts (
 id uuid primary key default gen_random_uuid(),
 order_id uuid not null references public.marketplace_orders(id) on delete restrict,
 provider text not null,
 provider_reference text,
 amount_irr bigint not null check(amount_irr > 0),
 status text not null default 'initiated'
   check(status in ('initiated','pending','verified','failed','expired','refunded','verification_required')),
 idempotency_key text not null unique,
 verified_at timestamptz,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now(),
 unique(provider,provider_reference)
);

create table if not exists public.marketplace_payment_events (
 id uuid primary key default gen_random_uuid(),
 payment_attempt_id uuid not null references public.marketplace_payment_attempts(id) on delete restrict,
 provider_event_id text,
 event_type text not null,
 verification_status text not null check(verification_status in ('received','verified','rejected','duplicate','needs_review')),
 amount_irr bigint,
 safe_metadata jsonb not null default '{}'::jsonb,
 received_at timestamptz not null default now(),
 unique(provider_event_id)
);

create table if not exists public.marketplace_shipments (
 id uuid primary key default gen_random_uuid(),
 seller_order_id uuid not null references public.marketplace_seller_orders(id) on delete restrict,
 warehouse_id uuid references public.marketplace_warehouses(id) on delete restrict,
 carrier text not null,
 tracking_code text,
 status text not null default 'draft'
   check(status in ('draft','ready_to_ship','handed_to_carrier','in_transit','out_for_delivery','delivered','delivery_failed','returned_to_sender','cancelled')),
 shipping_address_snapshot jsonb not null,
 shipping_cost_irr bigint not null default 0 check(shipping_cost_irr >= 0),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);

create table if not exists public.marketplace_shipment_events (
 id uuid primary key default gen_random_uuid(),
 shipment_id uuid not null references public.marketplace_shipments(id) on delete restrict,
 previous_status text,
 new_status text not null,
 reason text,
 actor_user_id uuid references auth.users(id) on delete restrict,
 event_metadata jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now()
);

create table if not exists public.marketplace_return_requests (
 id uuid primary key default gen_random_uuid(),
 order_item_id uuid not null references public.marketplace_order_items(id) on delete restrict,
 customer_id uuid not null references auth.users(id) on delete restrict,
 quantity bigint not null check(quantity > 0),
 reason_code text not null,
 description text,
 status text not null default 'requested'
   check(status in ('requested','under_review','approved','rejected','pickup_scheduled','in_transit','received','inspected','refund_pending','refunded','closed')),
 inspection_result text check(inspection_result is null or inspection_result in ('resellable','damaged','incomplete','repair','unsellable')),
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);

create table if not exists public.marketplace_refunds (
 id uuid primary key default gen_random_uuid(),
 payment_attempt_id uuid not null references public.marketplace_payment_attempts(id) on delete restrict,
 return_request_id uuid references public.marketplace_return_requests(id) on delete restrict,
 amount_irr bigint not null check(amount_irr > 0),
 status text not null default 'pending'
   check(status in ('pending','submitted','succeeded','failed','cancelled')),
 provider_reference text,
 idempotency_key text not null unique,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);

create table if not exists public.marketplace_audit_events (
 id uuid primary key default gen_random_uuid(),
 actor_user_id uuid references auth.users(id) on delete restrict,
 action text not null,
 entity_type text not null,
 entity_id uuid,
 result text not null check(result in ('success','rejected','failed')),
 reason text,
 correlation_id text,
 safe_metadata jsonb not null default '{}'::jsonb,
 created_at timestamptz not null default now()
);

create index if not exists marketplace_orders_customer_created_idx on public.marketplace_orders(customer_id,created_at desc);
create index if not exists marketplace_seller_orders_seller_created_idx on public.marketplace_seller_orders(seller_id,created_at desc);
create index if not exists marketplace_order_items_order_idx on public.marketplace_order_items(order_id);
create index if not exists marketplace_payment_attempts_order_idx on public.marketplace_payment_attempts(order_id,created_at desc);
create index if not exists marketplace_shipments_seller_order_idx on public.marketplace_shipments(seller_order_id);
create index if not exists marketplace_returns_customer_idx on public.marketplace_return_requests(customer_id,created_at desc);

alter table public.marketplace_orders enable row level security;
alter table public.marketplace_seller_orders enable row level security;
alter table public.marketplace_order_items enable row level security;
alter table public.marketplace_payment_attempts enable row level security;
alter table public.marketplace_payment_events enable row level security;
alter table public.marketplace_shipments enable row level security;
alter table public.marketplace_shipment_events enable row level security;
alter table public.marketplace_return_requests enable row level security;
alter table public.marketplace_refunds enable row level security;
alter table public.marketplace_audit_events enable row level security;

revoke all on public.marketplace_orders,public.marketplace_seller_orders,public.marketplace_order_items,
 public.marketplace_payment_attempts,public.marketplace_payment_events,public.marketplace_shipments,
 public.marketplace_shipment_events,public.marketplace_return_requests,public.marketplace_refunds,
 public.marketplace_audit_events from anon,authenticated;

-- Fail-closed baseline: no direct browser reads or writes on financial/order records.
-- Add narrowly scoped read RPCs only after role/ownership tests. Mutations stay server-side.
-- Never expose service_role. Edge Functions must validate the caller JWT, then enforce
-- customer ownership / seller membership / admin role before privileged DB operations.

do $$
begin
 if to_regclass('public.marketplace_inventory_reservations') is not null
    and not exists (select 1 from pg_constraint where conname='marketplace_inventory_reservations_order_fk') then
   alter table public.marketplace_inventory_reservations
     add constraint marketplace_inventory_reservations_order_fk
     foreign key(order_id) references public.marketplace_orders(id) on delete restrict;
 end if;
end $$;

commit;

-- IMPLEMENTATION GATES:
-- * all checkout lines and balances must be locked in stable order, all-or-nothing.
-- * order totals and item snapshots are server-computed from active approved listings.
-- * payment callbacks require provider-specific signature/token verification and
--   server-to-server verification before paid/stock commit.
-- * never store raw callback secrets/card data; store allowlisted metadata only.
-- * refund cap is the remaining captured amount; refund + restock are separate transactions.
-- * return quantities must be capped by purchased quantity less already accepted returns.
-- * shipment status transitions must be enforced by server state machine and event log.
-- * commissions are snapshots; payouts remain manual until compliance and provider review.
-- * do not add client policies until negative RLS tests pass for two sellers and two customers.
