-- PROPOSAL ONLY — NOT A LIVE MIGRATION.
-- Growthino reservation expiry and verified-payment inventory commit.
-- Depends on the three foundation proposals and marketplace_reserve_cart().
-- The caller of confirm_verified_payment MUST have independently verified the
-- provider callback server-to-server (signature/token, merchant reference,
-- amount, currency and final success state) before invoking this RPC.
-- No payment gateway is connected by this proposal.

begin;

create or replace function public.marketplace_expire_reservations(
  p_batch_size integer default 50
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_order record;
  v_reservation record;
  v_balance record;
  v_orders integer := 0;
  v_reservations integer := 0;
  v_now timestamptz := clock_timestamp();
begin
  if p_batch_size is null or p_batch_size < 1 or p_batch_size > 200 then
    raise exception using errcode = '22023', message = 'invalid_batch_size';
  end if;

  -- Lock orders first, then reservations, then balances. Payment commit uses
  -- exactly the same order-lock sequence to avoid lock-order inversions.
  for v_order in
    select o.id
    from public.marketplace_orders o
    where o.status = 'pending_payment'
      and o.expires_at is not null
      and o.expires_at <= v_now
      -- Do not release stock while a gateway attempt may still settle or
      -- requires reconciliation. A trusted provider adapter must first mark
      -- initiated/pending attempts failed or expired after server-side lookup.
      -- verification_required is deliberately never auto-expired.
      and not exists (
        select 1
        from public.marketplace_payment_attempts pa
        where pa.order_id = o.id
          and pa.status in ('initiated','pending','verification_required')
      )
    order by o.expires_at, o.id
    for update skip locked
    limit p_batch_size
  loop
    -- Lock all reservations first, then all affected balance rows in a
    -- globally stable balance-ID order. This matches checkout, payment commit
    -- and customer cancellation, avoiding cross-order balance lock inversions.
    perform r.id
    from public.marketplace_inventory_reservations r
    where r.order_id = v_order.id and r.status = 'active'
    order by r.id
    for update;

    perform b.id
    from public.marketplace_inventory_balances b
    join public.marketplace_inventory_reservations r
      on r.listing_id = b.listing_id and r.warehouse_id = b.warehouse_id
    where r.order_id = v_order.id and r.status = 'active'
    order by b.id
    for update of b;

    for v_reservation in
      select r.id, r.listing_id, r.warehouse_id, r.quantity
      from public.marketplace_inventory_reservations r
      where r.order_id = v_order.id
        and r.status = 'active'
      order by r.id
    loop
      select b.id, b.on_hand, b.reserved, b.unavailable
        into v_balance
      from public.marketplace_inventory_balances b
      where b.listing_id = v_reservation.listing_id
        and b.warehouse_id = v_reservation.warehouse_id
      for update;

      if not found or v_balance.reserved < v_reservation.quantity then
        raise exception using errcode = 'P0001', message = 'reservation_balance_invariant_failed';
      end if;

      update public.marketplace_inventory_balances
      set reserved = reserved - v_reservation.quantity,
          version = version + 1,
          updated_at = v_now
      where id = v_balance.id;

      update public.marketplace_inventory_reservations
      set status = 'expired', updated_at = v_now
      where id = v_reservation.id and status = 'active';

      insert into public.marketplace_inventory_movements (
        listing_id, warehouse_id, movement_type, on_hand_delta,
        reserved_delta, unavailable_delta, reference_type, reference_id,
        reason, actor_user_id, idempotency_key
      ) values (
        v_reservation.listing_id, v_reservation.warehouse_id, 'release',
        0, -v_reservation.quantity, 0, 'reservation',
        v_reservation.id::text, 'checkout reservation expired', null,
        'expire:' || v_reservation.id::text
      )
      on conflict (idempotency_key) do nothing;

      v_reservations := v_reservations + 1;
    end loop;

    update public.marketplace_seller_orders
    set status = 'cancelled', updated_at = v_now
    where order_id = v_order.id and status = 'pending_payment';

    update public.marketplace_orders
    set status = 'cancelled', updated_at = v_now
    where id = v_order.id and status = 'pending_payment';

    insert into public.marketplace_audit_events (
      actor_user_id, action, entity_type, entity_id, result, reason,
      correlation_id, safe_metadata
    ) values (
      null, 'reservation.expire_order', 'marketplace_order', v_order.id,
      'success', 'checkout reservation TTL elapsed', v_order.id::text,
      jsonb_build_object('released_reservations_for_order',
        (select count(*) from public.marketplace_inventory_reservations
         where order_id = v_order.id and status = 'expired'))
    );

    v_orders := v_orders + 1;
  end loop;

  return jsonb_build_object(
    'orders_expired', v_orders,
    'reservations_expired_in_batch', v_reservations,
    'processed_at', v_now
  );
end;
$function$;

create or replace function public.marketplace_commit_verified_payment(
  p_order_id uuid,
  p_payment_attempt_id uuid,
  p_provider_reference text,
  p_verified_amount_irr bigint
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_order public.marketplace_orders%rowtype;
  v_payment public.marketplace_payment_attempts%rowtype;
  v_reservation record;
  v_balance record;
  v_active_count integer := 0;
  v_committed_count integer := 0;
  v_now timestamptz := clock_timestamp();
begin
  if p_order_id is null or p_payment_attempt_id is null
     or p_provider_reference is null or length(btrim(p_provider_reference)) = 0
     or p_verified_amount_irr is null or p_verified_amount_irr <= 0
     or length(p_provider_reference) > 200
     or p_provider_reference <> btrim(p_provider_reference)
     or p_provider_reference ~ '[[:cntrl:]]' then
    raise exception using errcode = '22023', message = 'invalid_verified_payment_input';
  end if;

  -- The provider verification occurs outside this function in a trusted
  -- Edge Function. This function accepts only the resulting verified facts.
  select * into v_order
  from public.marketplace_orders
  where id = p_order_id
  for update;

  if not found then
    raise exception using errcode = 'P0002', message = 'order_not_found';
  end if;

  select * into v_payment
  from public.marketplace_payment_attempts
  where id = p_payment_attempt_id and order_id = p_order_id
  for update;

  if not found then
    raise exception using errcode = 'P0002', message = 'payment_attempt_not_found';
  end if;

  if v_payment.provider_reference is not null
     and v_payment.provider_reference <> p_provider_reference then
    raise exception using errcode = 'P0001', message = 'provider_reference_mismatch';
  end if;

  -- A settled payment replay must be handled before mismatch handling.
  -- Never downgrade a previously verified attempt because of a later duplicate
  -- callback carrying altered amount data.
  if v_order.status = 'paid' then
    if v_payment.status = 'verified'
       and v_payment.provider_reference = p_provider_reference
       and v_payment.amount_irr = v_order.total_irr
       and p_verified_amount_irr = v_order.total_irr then
      return jsonb_build_object(
        'order_id', p_order_id, 'status', 'paid',
        'payment_attempt_id', p_payment_attempt_id,
        'idempotent_replay', true
      );
    end if;
    raise exception using errcode = 'P0001', message = 'order_already_settled';
  end if;

  if v_payment.amount_irr <> v_order.total_irr
     or p_verified_amount_irr <> v_order.total_irr then
    update public.marketplace_payment_attempts
    set status = 'verification_required', updated_at = v_now
    where id = p_payment_attempt_id;

    insert into public.marketplace_payment_events (
      payment_attempt_id, event_type, verification_status, amount_irr,
      safe_metadata
    ) values (
      p_payment_attempt_id, 'amount_mismatch', 'needs_review',
      p_verified_amount_irr,
      jsonb_build_object('order_id',p_order_id,
        'expected_amount_irr',v_order.total_irr)
    );

    return jsonb_build_object(
      'status','verification_required',
      'order_id',p_order_id,
      'payment_attempt_id',p_payment_attempt_id,
      'inventory_committed',false,
      'reason','payment_amount_mismatch'
    );
  end if;

  if v_order.status <> 'pending_payment'
     or v_order.expires_at is null or v_order.expires_at <= v_now
     or v_payment.status not in ('initiated','pending','verification_required') then
    raise exception using errcode = 'P0001', message = 'order_or_payment_not_committable';
  end if;

  -- Reservations are locked in ID order, then their balance rows in ID order.
  perform r.id
  from public.marketplace_inventory_reservations r
  where r.order_id = p_order_id and r.status = 'active'
  order by r.id
  for update;

  select count(*) into v_active_count
  from public.marketplace_inventory_reservations r
  where r.order_id = p_order_id and r.status = 'active';

  if v_active_count = 0 then
    raise exception using errcode = 'P0001', message = 'active_reservations_missing';
  end if;

  perform b.id
  from public.marketplace_inventory_balances b
  join public.marketplace_inventory_reservations r
    on r.listing_id = b.listing_id and r.warehouse_id = b.warehouse_id
  where r.order_id = p_order_id and r.status = 'active'
  order by b.id
  for update of b;

  for v_reservation in
    select r.id, r.listing_id, r.warehouse_id, r.quantity
    from public.marketplace_inventory_reservations r
    where r.order_id = p_order_id and r.status = 'active'
    order by r.id
  loop
    select b.id, b.on_hand, b.reserved, b.unavailable
      into v_balance
    from public.marketplace_inventory_balances b
    where b.listing_id = v_reservation.listing_id
      and b.warehouse_id = v_reservation.warehouse_id
    for update;

    if not found or v_balance.on_hand < v_reservation.quantity
       or v_balance.reserved < v_reservation.quantity
       or v_balance.on_hand - v_reservation.quantity < v_balance.unavailable then
      raise exception using errcode = 'P0001', message = 'reservation_balance_invariant_failed';
    end if;

    update public.marketplace_inventory_balances
    set on_hand = on_hand - v_reservation.quantity,
        reserved = reserved - v_reservation.quantity,
        version = version + 1,
        updated_at = v_now
    where id = v_balance.id;

    update public.marketplace_inventory_reservations
    set status = 'committed', updated_at = v_now
    where id = v_reservation.id and status = 'active';

    insert into public.marketplace_inventory_movements (
      listing_id, warehouse_id, movement_type, on_hand_delta,
      reserved_delta, unavailable_delta, reference_type, reference_id,
      reason, actor_user_id, idempotency_key
    ) values (
      v_reservation.listing_id, v_reservation.warehouse_id, 'sale',
      -v_reservation.quantity, -v_reservation.quantity, 0,
      'order', p_order_id::text, 'verified payment inventory commit',
      v_order.customer_id, 'commit:' || v_reservation.id::text
    )
    on conflict (idempotency_key) do nothing;

    v_committed_count := v_committed_count + 1;
  end loop;

  update public.marketplace_payment_attempts
  set status = 'verified',
      provider_reference = p_provider_reference,
      verified_at = v_now,
      updated_at = v_now
  where id = p_payment_attempt_id;

  update public.marketplace_orders
  set status = 'paid', updated_at = v_now
  where id = p_order_id and status = 'pending_payment';

  update public.marketplace_seller_orders
  set status = 'paid', updated_at = v_now
  where order_id = p_order_id and status = 'pending_payment';

  insert into public.marketplace_payment_events (
    payment_attempt_id, event_type, verification_status, amount_irr,
    safe_metadata
  ) values (
    p_payment_attempt_id, 'payment_verified', 'verified',
    p_verified_amount_irr,
    jsonb_build_object('order_id',p_order_id,
      'provider_reference_present',true)
  );

  insert into public.marketplace_audit_events (
    actor_user_id, action, entity_type, entity_id, result, reason,
    correlation_id, safe_metadata
  ) values (
    null, 'payment.commit_inventory', 'marketplace_order', p_order_id,
    'success', 'provider payment verified by trusted server before RPC',
    p_provider_reference,
    jsonb_build_object('payment_attempt_id',p_payment_attempt_id,
      'committed_reservations',v_committed_count,
      'amount_irr',p_verified_amount_irr)
  );

  return jsonb_build_object(
    'order_id',p_order_id,'status','paid',
    'payment_attempt_id',p_payment_attempt_id,
    'committed_reservations',v_committed_count,
    'idempotent_replay',false
  );
end;
$function$;

revoke all on function public.marketplace_expire_reservations(integer)
  from public, anon, authenticated;
revoke all on function public.marketplace_commit_verified_payment(uuid,uuid,text,bigint)
  from public, anon, authenticated;
grant execute on function public.marketplace_expire_reservations(integer)
  to service_role;
grant execute on function public.marketplace_commit_verified_payment(uuid,uuid,text,bigint)
  to service_role;

commit;

-- REQUIRED TEST GATES (not executed):
-- 1) Expiry releases every active reservation for one expired pending order exactly once.
-- 2) Expiry and payment commit racing on the same order serialize on the order row.
-- 3) A late callback after expiry cannot mark an order paid or consume stock.
-- 4) A verified payment commits every reservation and decrements on_hand/reserved once.
-- 5) Repeated verified callback returns idempotent replay and creates no second sale movement.
-- 6) Amount/provider-reference mismatch never commits inventory.
-- 7) Injected failure during the last reservation commit rolls back all earlier balance changes.
-- 8) Payment verification is performed by a provider-specific server-to-server adapter first.
-- 9) Functions remain inaccessible to anon/authenticated and are not deployed by this proposal.
