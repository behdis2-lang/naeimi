-- PROPOSAL ONLY — NOT A LIVE MIGRATION.
-- Safe customer cancellation and inventory release for unpaid marketplace orders.
-- Depends on marketplace inventory, commerce tables and the customer-scoped
-- order idempotency constraint in commerce_operations_v1.
-- Gateway cancellation/verification must happen before this RPC when a payment
-- session exists. This RPC never assumes an external payment was cancelled.

begin;

create or replace function public.marketplace_cancel_pending_order(
  p_order_id uuid,
  p_customer_id uuid,
  p_reason text default 'customer_requested'
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_order public.marketplace_orders%rowtype;
  v_reservation record;
  v_balance record;
  v_released integer := 0;
  v_now timestamptz := clock_timestamp();
  v_reason text;
begin
  if p_order_id is null or p_customer_id is null
     or p_reason is null or length(btrim(p_reason)) = 0
     or length(p_reason) > 120 then
    raise exception using errcode = '22023', message = 'invalid_cancel_input';
  end if;
  v_reason := regexp_replace(btrim(p_reason), '[^a-zA-Z0-9_ .:-]', '', 'g');
  if v_reason = '' then
    raise exception using errcode = '22023', message = 'invalid_cancel_reason';
  end if;

  -- Same first lock as payment commit and reservation expiry.
  select * into v_order
  from public.marketplace_orders
  where id = p_order_id and customer_id = p_customer_id
  for update;

  if not found then
    raise exception using errcode = 'P0002', message = 'order_not_found';
  end if;

  if v_order.status = 'cancelled' then
    return jsonb_build_object(
      'order_id',p_order_id,'status','cancelled',
      'idempotent_replay',true,'released_reservations',0
    );
  end if;

  if v_order.status <> 'pending_payment' then
    raise exception using errcode = 'P0001', message = 'order_not_cancellable';
  end if;

  -- Never release stock while a gateway payment could still complete.
  if exists (
    select 1 from public.marketplace_payment_attempts pa
    where pa.order_id = p_order_id
      and pa.status in ('initiated','pending','verification_required')
  ) then
    raise exception using errcode = 'P0001', message = 'payment_session_must_be_closed_first';
  end if;

  -- Reservation locks are deterministic. Balance locks are also ordered by ID
  -- to match the verified-payment commit protocol.
  perform r.id
  from public.marketplace_inventory_reservations r
  where r.order_id = p_order_id and r.status = 'active'
  order by r.id
  for update;

  perform b.id
  from public.marketplace_inventory_balances b
  join public.marketplace_inventory_reservations r
    on r.listing_id = b.listing_id and r.warehouse_id = b.warehouse_id
  where r.order_id = p_order_id and r.status = 'active'
  order by b.id
  for update of b;

  for v_reservation in
    select r.id,r.listing_id,r.warehouse_id,r.quantity
    from public.marketplace_inventory_reservations r
    where r.order_id = p_order_id and r.status = 'active'
    order by r.id
  loop
    select b.id,b.reserved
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
    set status = 'released', updated_at = v_now
    where id = v_reservation.id and status = 'active';

    insert into public.marketplace_inventory_movements (
      listing_id,warehouse_id,movement_type,on_hand_delta,
      reserved_delta,unavailable_delta,reference_type,reference_id,
      reason,actor_user_id,idempotency_key
    ) values (
      v_reservation.listing_id,v_reservation.warehouse_id,'release',
      0,-v_reservation.quantity,0,'reservation',v_reservation.id::text,
      'customer cancelled unpaid order',p_customer_id,
      'cancel:' || v_reservation.id::text
    )
    on conflict (idempotency_key) do nothing;

    v_released := v_released + 1;
  end loop;

  update public.marketplace_seller_orders
  set status = 'cancelled', updated_at = v_now
  where order_id = p_order_id and status = 'pending_payment';

  update public.marketplace_orders
  set status = 'cancelled', updated_at = v_now
  where id = p_order_id and status = 'pending_payment';

  insert into public.marketplace_audit_events (
    actor_user_id,action,entity_type,entity_id,result,reason,
    correlation_id,safe_metadata
  ) values (
    p_customer_id,'order.cancel_pending','marketplace_order',p_order_id,
    'success',v_reason,p_order_id::text,
    jsonb_build_object('released_reservations',v_released)
  );

  return jsonb_build_object(
    'order_id',p_order_id,'status','cancelled',
    'released_reservations',v_released,'idempotent_replay',false
  );
end;
$function$;

revoke all on function public.marketplace_cancel_pending_order(uuid,uuid,text)
  from public,anon,authenticated;
grant execute on function public.marketplace_cancel_pending_order(uuid,uuid,text)
  to service_role;

commit;

-- REQUIRED TEST GATES (not executed):
-- 1) Customer A cannot cancel Customer B's order.
-- 2) Paid, shipped, refunded or otherwise non-pending orders cannot be cancelled.
-- 3) Cancellation refuses while an initiated/pending/verification_required payment
--    attempt exists; the trusted gateway adapter must close/verify it first.
-- 4) Active reservations are released exactly once; on_hand is unchanged.
-- 5) Repeated cancellation returns an idempotent replay and creates no duplicate
--    release movement.
-- 6) A failure during any reservation release rolls back the entire cancellation.
-- 7) Cancellation racing with payment commit serializes on the order row.
-- 8) anon/authenticated cannot execute this function; customer ID comes only
--    from a verified JWT in the Edge Function, never from request JSON.
