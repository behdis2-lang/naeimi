-- PROPOSAL ONLY — NOT A LIVE MIGRATION.
-- Growthino atomic checkout + multi-warehouse inventory reservation.
-- Depends on marketplace_foundation_v1, inventory_foundation_v1 and commerce_operations_v1.
-- Review and execute only in an isolated staging database after the baseline is reproducible.

begin;

create or replace function public.marketplace_reserve_cart(
  p_customer_id uuid,
  p_idempotency_key text,
  p_lines jsonb,
  p_shipping_address_snapshot jsonb,
  p_reservation_ttl_seconds integer default 900
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_order_id uuid;
  v_existing_order public.marketplace_orders%rowtype;
  v_line jsonb;
  v_listing_id uuid;
  v_quantity bigint;
  v_listing record;
  v_balance record;
  v_remaining bigint;
  v_take bigint;
  v_subtotal bigint := 0;
  v_line_total numeric;
  v_seller_order_id uuid;
  v_item_id uuid;
  v_reservation_key text;
  v_allocated bigint;
  v_result_items jsonb := '[]'::jsonb;
  v_seller_subtotals jsonb := '{}'::jsonb;
  v_seller_key text;
  v_seller_subtotal bigint;
  v_now timestamptz := clock_timestamp();
begin
  if p_customer_id is null then
    raise exception using errcode = '22023', message = 'customer_id_required';
  end if;
  if p_idempotency_key is null or length(btrim(p_idempotency_key)) < 16
     or length(p_idempotency_key) > 160 then
    raise exception using errcode = '22023', message = 'invalid_idempotency_key';
  end if;
  if p_lines is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) = 0
     or jsonb_array_length(p_lines) > 50 then
    raise exception using errcode = '22023', message = 'invalid_cart_lines';
  end if;
  if p_shipping_address_snapshot is null or jsonb_typeof(p_shipping_address_snapshot) <> 'object'
     or p_shipping_address_snapshot = '{}'::jsonb then
    raise exception using errcode = '22023', message = 'invalid_shipping_address';
  end if;
  if p_reservation_ttl_seconds is null or p_reservation_ttl_seconds < 300 or p_reservation_ttl_seconds > 1800 then
    raise exception using errcode = '22023', message = 'invalid_reservation_ttl';
  end if;

  -- Serialize retries for the same customer/key. The unique order key remains
  -- the durable idempotency constraint; this lock prevents duplicate work.
  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended(p_customer_id::text || ':' || p_idempotency_key, 0)
  );

  select * into v_existing_order
  from public.marketplace_orders o
  where o.customer_id = p_customer_id
    and o.idempotency_key = p_idempotency_key;

  if found then
    return jsonb_build_object(
      'order_id', v_existing_order.id,
      'order_number', v_existing_order.order_number,
      'status', v_existing_order.status,
      'total_irr', v_existing_order.total_irr,
      'expires_at', v_existing_order.expires_at,
      'idempotent_replay', true
    );
  end if;

  -- Reject malformed lines and duplicate listing IDs before taking stock.
  if exists (
    select 1
    from jsonb_array_elements(p_lines) as e(value)
    where jsonb_typeof(e.value) <> 'object'
       or coalesce(e.value->>'listing_id','') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
       or coalesce(e.value->>'quantity','') !~ '^[1-9][0-9]{0,8}$'
  ) then
    raise exception using errcode = '22023', message = 'malformed_cart_line';
  end if;

  if exists (
    select (x->>'listing_id')::uuid
    from jsonb_array_elements(p_lines) as e(value)
    group by (e.value->>'listing_id')::uuid
    having count(*) > 1
  ) then
    raise exception using errcode = '22023', message = 'duplicate_listing_in_cart';
  end if;

  -- Lock every currently active balance row for requested listings in a single,
  -- deterministic global order. All checkout transactions must use this order.
  perform b.id
  from public.marketplace_inventory_balances b
  join (
    select (e.value->>'listing_id')::uuid as listing_id
    from jsonb_array_elements(p_lines) as e(value)
  ) requested on requested.listing_id = b.listing_id
  join public.marketplace_warehouses w on w.id = b.warehouse_id and w.status = 'active'
  order by b.id
  for update of b;

  -- Lock listing/catalog rows in stable order so price/status cannot change mid-checkout.
  perform sl.id
  from public.marketplace_seller_listings sl
  join public.marketplace_sellers s on s.id = sl.seller_id
  join public.marketplace_product_variants v on v.id = sl.variant_id
  join public.marketplace_products p on p.id = v.product_id
  where sl.id in (
    select (e.value->>'listing_id')::uuid
    from jsonb_array_elements(p_lines) as e(value)
  )
  order by sl.id
  for share of sl, s, v, p;

  -- Validate every listing and aggregate availability before writing any order.
  for v_line in select value from jsonb_array_elements(p_lines)
  loop
    v_listing_id := (v_line->>'listing_id')::uuid;
    v_quantity := (v_line->>'quantity')::bigint;

    select sl.id, sl.seller_id, sl.variant_id, sl.price_irr,
           p.title, p.product_attributes, v.sku, v.option_values,
           s.status as seller_status, sl.status as listing_status,
           p.moderation_status, v.is_active
      into v_listing
    from public.marketplace_seller_listings sl
    join public.marketplace_sellers s on s.id = sl.seller_id
    join public.marketplace_product_variants v on v.id = sl.variant_id
    join public.marketplace_products p on p.id = v.product_id
    where sl.id = v_listing_id;

    if not found or v_listing.seller_status <> 'approved'
       or v_listing.listing_status <> 'active'
       or v_listing.moderation_status <> 'published'
       or v_listing.is_active is not true then
      raise exception using errcode = 'P0001', message = 'listing_unavailable';
    end if;

    select coalesce(sum(b.on_hand - b.reserved - b.unavailable),0)
      into v_allocated
    from public.marketplace_inventory_balances b
    join public.marketplace_warehouses w on w.id = b.warehouse_id
    where b.listing_id = v_listing_id
      and w.status = 'active'
      and b.on_hand - b.reserved - b.unavailable > 0;

    if v_allocated < v_quantity then
      raise exception using errcode = 'P0001', message = 'insufficient_stock';
    end if;

    v_line_total := v_listing.price_irr::numeric * v_quantity::numeric;
    if v_line_total > 9000000000000000 then
      raise exception using errcode = '22003', message = 'line_total_overflow';
    end if;
    v_subtotal := (v_subtotal::numeric + v_line_total)::bigint;
    if v_subtotal > 9000000000000000 then
      raise exception using errcode = '22003', message = 'cart_total_overflow';
    end if;

    v_seller_key := v_listing.seller_id::text;
    v_seller_subtotals := jsonb_set(
      v_seller_subtotals,
      array[v_seller_key],
      to_jsonb(coalesce((v_seller_subtotals->>v_seller_key)::bigint,0) + v_line_total),
      true
    );
  end loop;

  v_order_id := gen_random_uuid();

  insert into public.marketplace_orders (
    id, order_number, customer_id, status, currency, subtotal_irr,
    discount_irr, shipping_irr, total_irr, shipping_address_snapshot,
    pricing_snapshot, idempotency_key, expires_at
  ) values (
    v_order_id,
    'GR-' || upper(substr(replace(v_order_id::text,'-',''),1,12)),
    p_customer_id, 'pending_payment', 'IRR', v_subtotal,
    0, 0, v_subtotal, p_shipping_address_snapshot,
    jsonb_build_object('currency','IRR','subtotal_irr',v_subtotal,
      'discount_irr',0,'shipping_irr',0,'total_irr',v_subtotal,
      'pricing_source','database_listing_price'),
    p_idempotency_key, v_now + make_interval(secs => p_reservation_ttl_seconds)
  );

  -- One seller-order per seller, with server-computed subtotal.
  for v_seller_key, v_seller_subtotal in
    select key, value::text::bigint
    from jsonb_each_text(v_seller_subtotals)
    order by key
  loop
    insert into public.marketplace_seller_orders (
      order_id, seller_id, status, subtotal_irr, shipping_irr,
      commission_irr, seller_net_irr, commission_snapshot
    ) values (
      v_order_id, v_seller_key::uuid, 'pending_payment',
      v_seller_subtotal, 0, 0, 0,
      jsonb_build_object('commission_status','not_calculated')
    );
  end loop;

  -- Create item snapshots and allocate each line across active warehouses.
  for v_line in select value from jsonb_array_elements(p_lines)
  loop
    v_listing_id := (v_line->>'listing_id')::uuid;
    v_quantity := (v_line->>'quantity')::bigint;

    select sl.id, sl.seller_id, sl.variant_id, sl.price_irr,
           p.title, v.sku, v.option_values
      into v_listing
    from public.marketplace_seller_listings sl
    join public.marketplace_sellers s on s.id = sl.seller_id and s.status = 'approved'
    join public.marketplace_product_variants v on v.id = sl.variant_id and v.is_active
    join public.marketplace_products p on p.id = v.product_id and p.moderation_status = 'published'
    where sl.id = v_listing_id and sl.status = 'active';

    select so.id into v_seller_order_id
    from public.marketplace_seller_orders so
    where so.order_id = v_order_id and so.seller_id = v_listing.seller_id;

    insert into public.marketplace_order_items (
      order_id, seller_order_id, seller_id, listing_id, variant_id,
      product_title_snapshot, variant_snapshot, sku_snapshot,
      quantity, unit_price_irr, discount_irr, line_total_irr
    ) values (
      v_order_id, v_seller_order_id, v_listing.seller_id, v_listing.id,
      v_listing.variant_id, v_listing.title, v_listing.option_values,
      v_listing.sku, v_quantity, v_listing.price_irr, 0,
      v_listing.price_irr * v_quantity
    ) returning id into v_item_id;

    v_remaining := v_quantity;
    for v_balance in
      select b.id, b.warehouse_id, b.on_hand, b.reserved, b.unavailable
      from public.marketplace_inventory_balances b
      join public.marketplace_warehouses w on w.id = b.warehouse_id and w.status = 'active'
      where b.listing_id = v_listing_id
        and b.on_hand - b.reserved - b.unavailable > 0
      order by b.id
    loop
      exit when v_remaining = 0;
      v_take := least(v_remaining, v_balance.on_hand - v_balance.reserved - v_balance.unavailable);
      v_reservation_key := v_order_id::text || ':' || v_listing_id::text || ':' || v_balance.warehouse_id::text;

      update public.marketplace_inventory_balances
      set reserved = reserved + v_take, version = version + 1, updated_at = v_now
      where id = v_balance.id;

      insert into public.marketplace_inventory_reservations (
        listing_id, warehouse_id, customer_id, order_id, quantity,
        idempotency_key, status, expires_at
      ) values (
        v_listing_id, v_balance.warehouse_id, p_customer_id, v_order_id,
        v_take, v_reservation_key, 'active',
        v_now + make_interval(secs => p_reservation_ttl_seconds)
      );

      insert into public.marketplace_inventory_movements (
        listing_id, warehouse_id, movement_type, on_hand_delta,
        reserved_delta, unavailable_delta, reference_type, reference_id,
        reason, actor_user_id, idempotency_key
      ) values (
        v_listing_id, v_balance.warehouse_id, 'reserve', 0, v_take, 0,
        'order_item', v_item_id::text, 'checkout reservation',
        p_customer_id, v_reservation_key
      );

      v_remaining := v_remaining - v_take;
    end loop;

    if v_remaining <> 0 then
      raise exception using errcode = 'P0001', message = 'stock_allocation_failed';
    end if;

    v_result_items := v_result_items || jsonb_build_array(
      jsonb_build_object('order_item_id',v_item_id,'listing_id',v_listing_id,
        'quantity',v_quantity,'unit_price_irr',v_listing.price_irr)
    );
  end loop;

  insert into public.marketplace_audit_events (
    actor_user_id, action, entity_type, entity_id, result, reason,
    correlation_id, safe_metadata
  ) values (
    p_customer_id, 'checkout.reserve_cart', 'marketplace_order', v_order_id,
    'success', 'atomic all-or-nothing checkout reservation',
    p_idempotency_key,
    jsonb_build_object('line_count',jsonb_array_length(p_lines),
      'total_irr',v_subtotal,'reservation_ttl_seconds',p_reservation_ttl_seconds)
  );

  return jsonb_build_object(
    'order_id',v_order_id,
    'order_number','GR-' || upper(substr(replace(v_order_id::text,'-',''),1,12)),
    'status','pending_payment',
    'total_irr',v_subtotal,
    'expires_at',v_now + make_interval(secs => p_reservation_ttl_seconds),
    'items',v_result_items,
    'idempotent_replay',false
  );
end;
$function$;

-- No browser role can execute this privileged function. The Edge Function must
-- validate the caller JWT, derive customer_id from that JWT (never request JSON),
-- validate address fields, and invoke this RPC using server-side service_role.
revoke all on function public.marketplace_reserve_cart(uuid,text,jsonb,jsonb,integer)
  from public, anon, authenticated;
grant execute on function public.marketplace_reserve_cart(uuid,text,jsonb,jsonb,integer)
  to service_role;

commit;

-- PRE-APPLY / TEST GATES:
-- 1) Verify all dependency tables, columns, constraints and grants in staging.
-- 2) Add a dedicated database test role and verify anon/authenticated cannot execute.
-- 3) Concurrently test two buyers competing for the final units; no oversell.
-- 4) Retry same customer + idempotency key; exactly one order/reservation set.
-- 5) Inject a failure after the first reservation; the entire transaction must roll back.
-- 6) Test multi-warehouse split allocation, inactive warehouses and seller isolation.
-- 7) Prevent concurrent balance-row creation during checkout; warehouse balance provisioning must use the same listing-level lock protocol.
-- 8) Confirm commission and shipping calculation policies before charging customers.
-- 9) Payment verification and reservation commit/release are separate server-only RPCs.
-- 10) This proposal has not been executed against Supabase and must not be deployed as-is.
