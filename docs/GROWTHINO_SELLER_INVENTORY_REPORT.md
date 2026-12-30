# Seller inventory report RPC

Status: proposal only; not applied to live Supabase.

`marketplace_seller_inventory_report` returns paginated inventory balances for one seller. It includes product title, SKU, listing state, warehouse, physical on-hand, reserved, unavailable, sellable quantity, low-stock threshold, balance version and update time.

Access is limited to authenticated seller owner/manager/inventory members or marketplace warehouse/operations/superadmin roles. Catalog-only and order-only seller members do not receive inventory access. Pagination is bounded to 200 rows per request.

The function is read-only and does not grant direct table access. Review role semantics, seller suspension policy, SECURITY DEFINER ownership, query plans and two-seller negative tests before applying.
