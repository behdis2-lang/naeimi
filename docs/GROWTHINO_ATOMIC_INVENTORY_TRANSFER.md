# Growthino atomic warehouse transfer RPC

Status: proposal only; not executed on live Supabase.

## Behavior
`marketplace_transfer_inventory` moves a positive quantity of one listing between two active warehouses in a single transaction. Both balance rows must already exist. Source and destination cannot be the same warehouse.

## Safety
- Identity is taken from `auth.uid()`; seller owner/manager/inventory or marketplace warehouse/operations/superadmin is required.
- Seller-scoped warehouses must belong to the listing's seller. Global warehouses are allowed for authorized operators.
- Both balance rows are locked in ascending UUID order before either is updated.
- Source stock is limited to `on_hand - reserved - unavailable`; reservations and unavailable units never move implicitly.
- Paired `transfer_out` and `transfer_in` movements share a transfer reference and are written with one audit event.
- A transaction-scoped advisory lock serializes retries. Matching retries return the existing pair; payload conflicts fail closed.
- Both balance updates, both movements and audit event roll back together on any error.

## Explicit non-goals
This RPC does not create balance rows, transfer reservations, move stock between sellers, perform shipping, or settle payments.

## Required staging tests
Test two-seller isolation, seller warehouse ownership, inactive warehouses, absent balances, insufficient available stock, duplicate and conflicting idempotency keys, concurrent duplicate calls, and rollback on movement/audit failure. Review query plans, function ownership and grants before any application.
