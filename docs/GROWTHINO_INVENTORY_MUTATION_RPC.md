# Growthino inventory mutation RPC — review contract

Status: proposal only; not executed on Supabase.

## Scope
The proposed `marketplace_adjust_inventory` RPC is the first controlled write boundary for inventory receipts and manual corrections. It changes one existing balance row and appends one immutable movement plus one audit event in the same transaction.

## Authorization
- Caller identity comes only from `auth.uid()`; unauthenticated execution fails closed.
- Allowed roles: seller owner/manager/inventory for their own listing, or marketplace warehouse/operations/superadmin.
- A seller-owned warehouse cannot be used to adjust another seller's listing.
- Direct browser writes to balance and movement tables remain prohibited.

## Invariants
- A non-zero delta and an explicit reason are required.
- New on-hand quantity cannot fall below reserved + unavailable.
- The RPC increments the balance version exactly once per new operation.
- Movement and audit records commit atomically with the balance update.
- An idempotency key is globally serialized with an advisory transaction lock. Exact replay returns the prior movement; a changed payload with the same key is rejected.
- This RPC does not implement transfers, balance creation, reservation release, payment commit, or refund restock.

## Required tests before execution
Test role boundaries with two sellers; seller-owned warehouse mismatch; inactive memberships; negative and floor-boundary quantities; duplicate replay; same-key payload conflict; concurrent calls; rollback on audit insert failure; and query plans/locking. Confirm grants and helper function ownership after applying foundation proposals in an isolated disposable database.

## Deployment boundary
No SQL has been run, no live data or policies changed, no Edge Function deployed, and no paid service selected. This file must be reviewed together with the foundation and inventory proposals before staging.
