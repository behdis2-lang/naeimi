# Growthino payment gateway adapter contract

**Status:** provider-neutral design only. No gateway has been selected, configured, or connected. No credentials or payment requests are present in this document.

## Security boundary

- Browser code must never call a gateway with merchant secrets and must never be trusted to declare payment success.
- The Edge Function authenticates the customer JWT, derives the customer ID from the verified claims, verifies order ownership and current order state, and performs all provider communication server-to-server.
- Gateway secrets belong only in the Edge Function's secret environment. Never store them in SQL, Git, client bundles, logs, audit metadata, or payment events.
- The database RPC `marketplace_commit_verified_payment` may be called only after independent provider verification of merchant reference, provider transaction reference, currency, exact amount in IRR, and final successful/captured state.
- A browser redirect, screenshot, client callback, query-string status, or user-supplied receipt is never payment proof.

## Required provider adapter operations

Every provider-specific adapter must implement:

1. **Create payment session**
   - Input: internal order ID, immutable order number, exact `total_irr`, currency `IRR`, customer-safe return URL, server-generated idempotency key.
   - Output: provider transaction reference, hosted checkout URL or supported payment instructions, expiry time, and provider status.
   - The adapter must use the exact amount read from the locked order row; never accept an amount from the browser.
   - Persist only provider name, opaque transaction reference, status, timestamps and allowlisted non-sensitive metadata.

2. **Verify payment**
   - Verify callback signature/token according to provider documentation.
   - Independently query provider server-to-server using the transaction reference.
   - Verify merchant identity, internal order reference, exact amount, currency, final status and transaction uniqueness.
   - A callback is only a notification to verify, not the source of truth.

3. **Reconcile unknown outcomes**
   - If the provider times out or returns an ambiguous state, leave the attempt pending/verification_required.
   - Do not release inventory while an attempt is initiated, pending or verification_required.
   - A scheduled reconciliation worker must query the provider. Only a confirmed non-payment may mark an attempt failed/expired and permit reservation expiry.
   - If payment is confirmed after the order expired or was cancelled, do not consume stock automatically. Create a reconciliation case and follow the provider's refund/reversal process.

4. **Refund**
   - Refunds require a separate idempotent workflow, capped by the amount actually captured less prior successful refunds.
   - Never treat a refund request as a successful refund until provider-side confirmation is received and independently verified.

## State transitions

| Local attempt state | Allowed next states | Notes |
|---|---|---|
| initiated | pending, failed, expired, verification_required | Session creation started |
| pending | verified, failed, expired, verification_required | Awaiting provider result |
| verification_required | verified, failed, expired | Only after trusted reconciliation |
| verified | refunded | Captured payment; no downgrade |
| failed / expired | none | A new attempt uses a new idempotency key |

The database currently allows `refunded` as a payment-attempt state; refund accounting still requires its own refund records and provider confirmation. A partial refund must not incorrectly mark the entire payment attempt refunded.

## API boundary

- `POST /api/marketplace/orders/{order_id}/payment-attempts`: authenticate owner, select only a configured/approved provider, create or replay an idempotent local attempt, then create the provider session.
- `POST /api/marketplace/payments/{provider}/callback`: accept provider notification, verify signature and independently fetch transaction status, then invoke the verified-payment RPC only for a final exact match.
- `POST /api/marketplace/orders/{order_id}/payment-reconcile`: privileged worker-only operation; never exposed as a customer-controlled state mutation.
- `POST /api/marketplace/orders/{order_id}/refunds`: separate authenticated/authorized workflow; no direct client mutation of refund rows.

These are contracts, not deployed endpoints. The current Edge Function scaffold intentionally returns NOT_IMPLEMENTED for commerce operations.

## Operational requirements before choosing a provider

Evaluate and record:
- legal availability for an Iran-targeted merchant and the merchant's actual registration/settlement situation;
- IRR/Toman handling, exact integer amount semantics, settlement currency and fees;
- supported payment methods, refund and partial-refund APIs;
- signed callback support, server-to-server inquiry, idempotency and transaction reference guarantees;
- test/sandbox availability, documentation quality, uptime/support, reconciliation exports;
- credentials lifecycle, IP allowlisting if required, and provider outage behavior.

Do not infer provider eligibility from marketing pages. Confirm contractual onboarding requirements directly with the provider before integration.

## Non-negotiable acceptance tests

- forged callback, invalid signature, wrong merchant, wrong order reference, wrong amount, wrong currency, duplicate provider reference and non-final provider state are all rejected;
- duplicate successful callback is idempotent and cannot decrement stock twice;
- provider timeout leaves the attempt unresolved and preserves stock reservations;
- confirmed failed payment permits expiry; unresolved or mismatched payment does not;
- late success after expiry/cancellation enters reconciliation and never silently reopens or consumes stock;
- raw card data, CVV, secrets and full sensitive callback payloads are never stored or logged;
- refund amount cannot exceed captured balance less successful prior refunds.

## Current decision gate

A real payment gateway cannot be integrated until the user selects a provider that is contractually available for the merchant's situation. Until then, payment initiation remains disabled, the database proposals remain unexecuted, and no customer can be charged.
