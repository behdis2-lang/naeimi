-- PROPOSAL ONLY — NOT APPLIED TO LIVE SUPABASE.
-- Seller/admin-scoped inventory report for the inventory panel.
begin;

create or replace function public.marketplace_seller_inventory_report(
  p_seller_id uuid,
  p_limit integer default 100,
  p_offset integer default 0
) returns table (
  listing_id uuid,
  product_title text,
  sku text,
  listing_status text,
  warehouse_id uuid,
  warehouse_name text,
  on_hand bigint,
  reserved bigint,
  unavailable bigint,
  available bigint,
  low_stock_threshold bigint,
  balance_version bigint,
  updated_at timestamptz
)
language plpgsql
stable
security definer
set search_path = ''
as $function$
begin
  if (select auth.uid()) is null then
    raise exception using errcode = '28000', message = 'authentication_required';
  end if;
  if p_seller_id is null or p_limit is null or p_limit < 1 or p_limit > 200
     or p_offset is null or p_offset < 0 or p_offset > 100000 then
    raise exception using errcode = '22023', message = 'invalid_report_paging';
  end if;
  if not (
    public.marketplace_has_admin_role(array['warehouse','operations','superadmin'])
    or public.marketplace_seller_has_any_role(
      p_seller_id, array['owner','manager','inventory']
    )
  ) then
    raise exception using errcode = '42501', message = 'inventory_permission_denied';
  end if;

  return query
  select sl.id,
         p.title,
         v.sku,
         sl.status,
         w.id,
         w.name,
         b.on_hand,
         b.reserved,
         b.unavailable,
         b.on_hand - b.reserved - b.unavailable,
         b.low_stock_threshold,
         b.version,
         b.updated_at
  from public.marketplace_inventory_balances b
  join public.marketplace_seller_listings sl on sl.id = b.listing_id
  join public.marketplace_sellers s on s.id = sl.seller_id
  join public.marketplace_product_variants v on v.id = sl.variant_id
  join public.marketplace_products p on p.id = v.product_id
  join public.marketplace_warehouses w on w.id = b.warehouse_id
  where sl.seller_id = p_seller_id
  order by p.title, v.sku, w.name, b.id
  limit p_limit offset p_offset;
end;
$function$;

revoke all on function public.marketplace_seller_inventory_report(uuid,integer,integer)
  from public, anon;
grant execute on function public.marketplace_seller_inventory_report(uuid,integer,integer)
  to authenticated, service_role;

commit;

-- Acceptance tests: unauthenticated, unrelated seller, catalog-only member,
-- inventory member, seller manager, warehouse/operations admin, suspended seller,
-- pagination bounds, listing with multiple warehouses, and no direct table grants.
