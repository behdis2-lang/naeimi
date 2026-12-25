-- PROPOSAL ONLY: pgTAP-style smoke tests for the future marketplace schema.
-- Do not execute until marketplace migrations have been reviewed and applied
-- in a disposable test database. Requires pgTAP and test fixtures.

begin;

select plan(8);

-- 1. Required marketplace relations exist after migration.
select has_table('public', 'marketplace_sellers', 'seller table exists');
select has_table('public', 'marketplace_seller_members', 'seller membership table exists');
select has_table('public', 'marketplace_admin_roles', 'admin roles table exists');
select has_table('public', 'marketplace_products', 'product table exists');
select has_table('public', 'marketplace_product_variants', 'variant table exists');
select has_table('public', 'marketplace_seller_listings', 'seller listing table exists');

-- 2. RLS must be enabled for all marketplace foundation tables.
select ok((select relrowsecurity from pg_class where oid = 'public.marketplace_sellers'::regclass), 'RLS enabled on sellers');
select * from finish();

-- IMPORTANT:
-- This smoke test only verifies schema presence and RLS flags.
-- It does NOT prove row-level isolation, grants, SECURITY DEFINER safety,
-- inventory concurrency, payment idempotency, or regression safety.
-- Those require authenticated fixtures and dedicated integration tests
-- described in docs/GROWTHINO_AUTOMATED_QA_TEST_PLAN.md.

rollback;