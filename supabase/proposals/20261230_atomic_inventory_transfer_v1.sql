-- PROPOSAL ONLY — NOT APPLIED TO LIVE SUPABASE.
-- Atomic same-seller inter-warehouse stock transfer.
-- Depends on marketplace foundation, inventory foundation and adjustment RPC proposal.
begin;

create or replace function public.marketplace_transfer_inventory(
  p_listing_id uuid,
  p_from_warehouse_id uuid,
  p_to_warehouse_id uuid,
  p_quantity bigint,
  p_reason text,
  p_idempotency_key text
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_actor uuid := (select auth.uid());
  v_seller_id uuid;
  v_from public.marketplace_inventory_balances%rowtype;
  v_to public.marketplace_inventory_balances%rowtype;
  v_from_warehouse_seller uuid;
  v_to_warehouse_seller uuid;
  v_transfer_id uuid;
  v_out public.marketplace_inventory_movements%rowtype;
  v_in public.marketplace_inventory_movements%rowtype;
  v_first_id uuid;
  v_second_id uuid;
begin
  if v_actor is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  if p_listing_id is null or p_from_warehouse_id is null or p_to_warehouse_id is null
     or p_from_warehouse_id = p_to_warehouse_id
     or p_quantity is null or p_quantity <= 0 then
    raise exception using errcode = '22023', message = 'invalid_transfer_request';
  end if;
  if p_reason is null or length(btrim(p_reason)) < 4 or length(p_reason) > 500 then
    raise exception using errcode = '22023', message = 'reason_required';
  end if;
  if p_idempotency_key is null or length(p_idempotency_key) < 8
     or length(p_idempotency_key) > 110
     or p_idempotency_key !~ '^[A-Za-z0-9._:-]+$' then
    raise exception using errcode = '22023', message = 'invalid_idempotency_key';
  end if;

  perform pg_catalog.pg_advisory_xact_lock(
    pg_catalog.hashtextextended('growthino-transfer:' || p_idempotency_key, 0)
  );

  select * into v_out
  from public.marketplace_inventory_movements
  where idempotency_key = p_idempotency_key || ':out';
  select * into v_in
  from public.marketplace_inventory_movements
  where idempotency_key = p_idempotency_key || ':in';

  if found or v_out.id is not null then
    if v_out.id is null or v_in.id is null
       or v_out.listing_id <> p_listing_id or v_in.listing_id <> p_listing_id
       or v_out.warehouse_id <> p_from_warehouse_id
       or v_in.warehouse_id <> p_to_warehouse_id
       or v_out.on_hand_delta <> -p_quantity
       or v_in.on_hand_delta <> p_quantity
       or v_out.reason <> btrim(p_reason) or v_in.reason <> btrim(p_reason) then
      raise exception using errcode = '23505', message = 'idempotency_key_payload_conflict';
    end if;
    return pg_catalog.jsonb_build_object(
      'ok', true, 'replayed', true, 'transfer_id', v_out.reference_id,
      'out_movement_id', v_out.id, 'in_movement_id', v_in.id
    );
  end if;

  select s.id into v_seller_id
  from public.marketplace_seller_listings sl
  join public.marketplace_sellers s on s.id = sl.seller_id
  where sl.id = p_listing_id and s.status = 'approved';
  if v_seller_id is null then
    raise exception using errcode = 'P0002', message = 'approved_listing_not_found';
  end if;

  if not (
    public.marketplace_has_admin_role(array['warehouse','operations','superadmin'])
    or public.marketplace_seller_has_any_role(
      v_seller_id, array['owner','manager','inventory']
    )
  ) then
    raise exception using errcode = '42501', message = 'inventory_permission_denied';
  end if;

  select seller_id into v_from_warehouse_seller
  from public.marketplace_warehouses
  where id = p_from_warehouse_id and status = 'active';
  if not found then
    raise exception using errcode = 'P0002', message = 'source_warehouse_not_found';
  end if;

  select seller_id into v_to_warehouse_seller
  from public.marketplace_warehouses
  where id = p_to_warehouse_id and status = 'active';
  if not found then
    raise exception using errcode = 'P0002', message = 'destination_warehouse_not_found';
  end if;

  if (v_from_warehouse_seller is not null and v_from_warehouse_seller <> v_seller_id)
     or (v_to_warehouse_seller is not null and v_to_warehouse_seller <> v_seller_id) then
    raise exception using errcode = '42501', message = 'warehouse_seller_mismatch';
  end if;

  select id into v_first_id
  from public.marketplace_inventory_balances
  where listing_id = p_listing_id
    and warehouse_id in (p_from_warehouse_id,p_to_warehouse_id)
  order by id
  limit 1;
  select id into v_second_id
  from public.marketplace_inventory_balances
  where listing_id = p_listing_id
    and warehouse_id in (p_from_warehouse_id,p_to_warehouse_id)
      and id <> v_first_id
  order by id
  limit 1;

  if v_first_id is null or v_second_id is null then
    raise exception using errcode = 'P0002', message = 'transfer_balance_missing';
  end if;

  perform 1
  from public.marketplace_inventory_balances
  where id in (v_first_id,v_second_id)
  order by id
  for update;

  select * into v_from
  from public.marketplace_inventory_balances
  where listing_id = p_listing_id and warehouse_id = p_from_warehouse_id;
  select * into v_to
  from public.marketplace_inventory_balances
  where listing_id = p_listing_id and warehouse_id = p_to_warehouse_id;

  if v_from.on_hand - v_from.reserved - v_from.unavailable < p_quantity then
    raise exception using errcode = '23514', message = 'insufficient_available_stock';
  end if;

  v_transfer_id := pg_catalog.gen_random_uuid();

  update public.marketplace_inventory_balances
  set on_hand = on_hand - p_quantity, version = version + 1,
      updated_at = pg_catalog.now()
  where id = v_from.id;

  update public.marketplace_inventory_balances
  set on_hand = on_hand + p_quantity, version = version + 1,
      updated_at = pg_catalog.now()
  where id = v_to.id;

  insert into public.marketplace_inventory_movements(
    listing_id,warehouse_id,movement_type,on_hand_delta,reference_type,
    reference_id,reason,actor_user_id,idempotency_key
  ) values (
    p_listing_id,p_from_warehouse_id,'transfer_out',-p_quantity,'stock_transfer',
    v_transfer_id::text,btrim(p_reason),v_actor,p_idempotency_key || ':out'
  ) returning * into v_out;

  insert into public.marketplace_inventory_movements(
    listing_id,warehouse_id,movement_type,on_hand_delta,reference_type,
    reference_id,reason,actor_user_id,idempotency_key
  ) values (
    p_listing_id,p_to_warehouse_id,'transfer_in',p_quantity,'stock_transfer',
    v_transfer_id::text,btrim(p_reason),v_actor,p_idempotency_key || ':in'
  ) returning * into v_in;

  insert into public.marketplace_audit_events(
    actor_user_id,action,entity_type,entity_id,result,reason,safe_metadata
  ) values (
    v_actor,'inventory.transfer','stock_transfer',v_transfer_id,'success',
    btrim(p_reason),pg_catalog.jsonb_build_object(
      'listing_id',p_listing_id,'from_warehouse_id',p_from_warehouse_id,
      'to_warehouse_id',p_to_warehouse_id,'quantity',p_quantity,
      'out_movement_id',v_out.id,'in_movement_id',v_in.id
    )
  );

  return pg_catalog.jsonb_build_object(
    'ok',true,'replayed',false,'transfer_id',v_transfer_id,
    'out_movement_id',v_out.id,'in_movement_id',v_in.id,
    'source_on_hand',v_from.on_hand-p_quantity,
    'destination_on_hand',v_to.on_hand+p_quantity
  );
end;
$function$;

revoke all on function public.marketplace_transfer_inventory(uuid,uuid,uuid,bigint,text,text)
  from public,anon,authenticated;
grant execute on function public.marketplace_transfer_inventory(uuid,uuid,uuid,bigint,text,text)
  to authenticated;

commit;

-- Acceptance tests: two sellers cannot cross-transfer; seller cannot use another seller's
-- warehouse; inactive warehouse is rejected; source available floor is enforced; missing
-- balance rejects without partial writes; paired movement/audit atomicity; concurrent
-- duplicate requests replay exactly once; conflicting payload with same key is rejected.
-- Validate SELECT INTO, ordered FOR UPDATE and all grants in disposable PostgreSQL first.
