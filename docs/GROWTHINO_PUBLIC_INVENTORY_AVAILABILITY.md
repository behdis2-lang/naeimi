# Public inventory availability projection

Status: proposal only; not applied to live Supabase.

The `marketplace_public_inventory_availability(uuid[])` function exposes a bounded batch of public listing stock summaries. It returns only listing ID, summed sellable quantity, and one of `out_of_stock`, `low_stock`, or `in_stock`.

The function:
- filters through the approved/public listing predicate;
- calculates sellable quantity as on-hand minus reserved minus unavailable;
- aggregates across warehouses without revealing warehouse identities;
- caps one request at 200 distinct listing IDs;
- does not expose reservation/customer/order/movement records.

Before execution, verify function ownership and SECURITY DEFINER privileges, public listing predicate grants, null/empty input behavior, aggregate overflow and query plans. Public quantity disclosure should be product-approved; if policy changes, return only stock_state instead.
