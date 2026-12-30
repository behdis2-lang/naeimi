-- PROPOSAL ONLY — NOT APPLIED TO LIVE SUPABASE.
-- Narrow public inventory availability projection; never exposes warehouse IDs or balances.
begin;

create or replace function public.marketplace_public_inventory_availability(
  p_listing_ids uuid[]
) returns table (
  listing_id uuid,
  available_quantity bigint,
  stock_state text
)
language plpgsql
stable
security definer
set search_path = ''
as $function$
begin
  if coalesce(pg_catalog.cardinality(p_listing_ids), 0) > 200 then
    raise exception using errcode = '22023', message = 'too_many_listing_ids';
  end if;
  return query
  with requested as (
    select distinct u.listing_id
    from pg_catalog.unnest(coalesce(p_listing_ids, array[]::uuid[])) as u(listing_id)
    where u.listing_id is not null
  ),
  eligible as (
    select r.listing_id
    from requested r
    join public.marketplace_seller_listings sl on sl.id = r.listing_id
    where public.marketplace_listing_is_public(sl.seller_id, sl.variant_id)
  ),
  stock as (
    select e.listing_id,
           coalesce(sum(greatest(b.on_hand - b.reserved - b.unavailable, 0)),0)::bigint as available,
           coalesce(sum(b.low_stock_threshold),0)::bigint as threshold
    from eligible e
    left join public.marketplace_inventory_balances b on b.listing_id = e.listing_id
    group by e.listing_id
  )
  select s.listing_id,
         s.available,
         case
           when s.available <= 0 then 'out_of_stock'
           when s.available <= greatest(s.threshold,1) then 'low_stock'
           else 'in_stock'
         end
  from stock s;
end;
$function$;

revoke all on function public.marketplace_public_inventory_availability(uuid[])
  from public;
grant execute on function public.marketplace_public_inventory_availability(uuid[])
  to anon, authenticated, service_role;

commit;

-- Acceptance: null/empty arrays, >200 IDs, duplicate IDs, unpublished product,
-- inactive variant/listing, unapproved seller, no balance, multiple warehouses,
-- reserved/unavailable stock, and anonymous/authenticated callers. Ensure only the
-- three declared output fields are visible and no warehouse or reservation identifiers.
