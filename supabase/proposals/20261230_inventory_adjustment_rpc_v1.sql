-- PROPOSAL ONLY — NOT APPLIED TO LIVE SUPABASE.
-- Controlled, idempotent stock receipt/adjustment endpoint.
-- Depends on marketplace foundation + inventory foundation proposals.
begin;

create or replace function public.marketplace_adjust_inventory(
  p_balance_id uuid,
  p_on_hand_delta bigint,
  p_movement_type text,
  p_reason text,
  p_idempotency_key text
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := (select auth.uid());
  v_balance public.marketplace_inventory_balances%rowtype;
  v_seller_id uuid;
  v_existing public.marketplace_inventory_movements%rowtype;
  v_new_on_hand bigint;
begin
  if v_actor is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  if p_balance_id is null or p_on_hand_delta is null or p_on_hand_delta = 0 then
    raise exception using errcode = '22023', message = 'invalid_inventory_delta';
  end if;
  if p_movement_type is null or p_movement_type not in ('receive','adjustment','damage','restock') then
    raise exception using errcode = '22023', message = 'unsupported_movement_type';
  end if;
  if (p_movement_type in ('receive','restock') and p_on_hand_delta < 0)
     or (p_movement_type = 'damage' and p_on_hand_delta > 0) then
    raise exception using errcode = '22023', message = 'movement_delta_direction_invalid';
  end if;
  if p_reason is null or length(btrim(p_reason)) < 4 or length(p_reason) > 500 then
    raise exception using errcode = '22023', message = 'reason_required';
  end if;
  if p_idempotency_key is null or length(p_idempotency_key) < 8
     or length(p_idempotency_key) > 128
     or p_idempotency_key !~ '^[A-Za-z0-9._:-]+$' then
    raise exception using errcode = '22023', message = 'invalid_idempotency_key';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('growthino-inventory:' || p_idempotency_key, 0)
  );

  select * into v_existing
  from public.marketplace_inventory_movements
  where idempotency_key = p_idempotency_key;

  if found then
    if v_existing.listing_id is distinct from (
         select listing_id from public.marketplace_inventory_balances where id = p_balance_id
       )
       or v_existing.warehouse_id is distinct from (
         select warehouse_id from public.marketplace_inventory_balances where id = p_balance_id
       )
       or v_existing.on_hand_delta is distinct from p_on_hand_delta
       or v_existing.movement_type is distinct from p_movement_type
       or v_existing.reason is distinct from btrim(p_reason) then
      raise exception using errcode = '23505', message = 'idempotency_key_payload_conflict';
    end if;
    return pg_catalog.jsonb_build_object(
      'ok', true, 'replayed', true, 'movement_id', v_existing.id
    );
  end if;

  select b.*
    into v_balance
  from public.marketplace_inventory_balances b
  where b.id = p_balance_id
  for update;

  if not found then
    raise exception using errcode = 'P0002', message = 'inventory_balance_not_found';
  end if;

  select sl.seller_id into v_seller_id
  from public.marketplace_seller_listings sl
  where sl.id = v_balance.listing_id;

  if not (
    public.marketplace_has_admin_role(array['warehouse','operations','superadmin'])
    or public.marketplace_seller_has_any_role(
      v_seller_id, array['owner','manager','inventory']
    )
  ) then
    raise exception using errcode = '42501', message = 'inventory_permission_denied';
  end if;

  if exists (
    select 1
    from public.marketplace_warehouses w
    where w.id = v_balance.warehouse_id
      and w.seller_id is not null
      and w.seller_id <> v_seller_id
  ) then
    raise exception using errcode = '42501', message = 'warehouse_seller_mismatch';
  end if;

  v_new_on_hand := v_balance.on_hand + p_on_hand_delta;
  if v_new_on_hand < v_balance.reserved + v_balance.unavailable then
    raise exception using errcode = '23514', message = 'stock_below_reserved_or_unavailable';
  end if;

  update public.marketplace_inventory_balances
  set on_hand = v_new_on_hand,
      version = version + 1,
      updated_at = pg_catalog.now()
  where id = p_balance_id;

  insert into public.marketplace_inventory_movements(
    listing_id, warehouse_id, movement_type, on_hand_delta,
    reference_type, reference_id, reason, actor_user_id, idempotency_key
  ) values (
    v_balance.listing_id, v_balance.warehouse_id, p_movement_type,
    p_on_hand_delta, 'inventory_balance', p_balance_id::text,
    btrim(p_reason), v_actor, p_idempotency_key
  ) returning * into v_existing;

  insert into public.marketplace_audit_events(
    actor_user_id, action, entity_type, entity_id, result, reason,
    safe_metadata
  ) values (
    v_actor, 'inventory.' || p_movement_type, 'inventory_balance',
    p_balance_id, 'success', btrim(p_reason),
    pg_catalog.jsonb_build_object(
      'movement_id', v_existing.id,
      'on_hand_delta', p_on_hand_delta,
      'new_on_hand', v_new_on_hand,
      'balance_version', v_balance.version + 1
    )
  );

  return pg_catalog.jsonb_build_object(
    'ok', true, 'replayed', false,
    'movement_id', v_existing.id,
    'on_hand', v_new_on_hand,
    'reserved', v_balance.reserved,
    'unavailable', v_balance.unavailable,
    'available', v_new_on_hand - v_balance.reserved - v_balance.unavailable,
    'version', v_balance.version + 1
  );
end;
$function$;

revoke all on function public.marketplace_adjust_inventory(uuid,bigint,text,text,text)
  from public, anon, authenticated;
grant execute on function public.marketplace_adjust_inventory(uuid,bigint,text,text,text)
  to authenticated;

commit;

-- Acceptance gates before any staging/live execution:
-- 1) Validate composite SELECT INTO row assignment against the target PostgreSQL version.
-- 2) Test seller membership, warehouse admin, cross-seller warehouse denial and inactive roles.
-- 3) Test duplicate replay and same-key/different-payload conflict under concurrency.
-- 4) Test negative stock, reserved/unavailable floor, bigint overflow and audit rollback.
-- 5) Confirm authenticated callers have only required SELECT access through helper functions;
--    do not grant direct table writes. No service-role browser exposure.
-- 6) This RPC does not create missing balances or support inter-warehouse transfers.
