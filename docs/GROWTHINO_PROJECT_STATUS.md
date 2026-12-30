# رشدینو — وضعیت یکپارچه پروژه

آخرین به‌روزرسانی: 2026-12-30
شاخه: `growthino-marketplace-foundation`
مخزن: `behdis2-lang/naeimi`

## خلاصه واقعی
رشدینو در مرحله طراحی فنی و ساخت پیش‌نمایش‌های تعاملی قرار دارد. خروجی‌های زیر در شاخه توسعه ثبت شده‌اند؛ هیچ‌کدام هنوز به Supabase متصل نیستند و هیچ migration فروشگاهی روی دیتابیس زنده اجرا نشده است.

## پیش‌نمایش‌ها
- `marketplace-preview.html`: ویترین فروشگاه و جست‌وجوی نمونه.
- `seller-catalog-preview.html`: ثبت محصول، تنوع/SKU، قیمت و صف بررسی مدیر.
- `inventory-management-preview.html`: انبار، رسید، اصلاح، انتقال، گردش و رزرو نمونه.
- `commerce-operations-preview.html`: سفارش چندفروشنده‌ای، پرداخت نمایشی، مرسوله، مرجوعی و تطبیق مالی.

## طرح‌های دیتابیس (همه proposal و اجرا نشده)
1. `supabase/proposals/20261225_marketplace_foundation_v1.sql`
2. `supabase/proposals/20261225_inventory_foundation_v1.sql`
3. `supabase/proposals/20261225_commerce_operations_v1.sql`

ترتیب وابستگی: foundation → inventory → commerce operations. پیش از اجرا باید SQLها در کنار هم از نظر FK، constraints، grants، RLS، policy interaction، ownership و rollback بازبینی شوند.

## اسناد اصلی
- `docs/GROWTHINO_MARKETPLACE_ARCHITECTURE.md`
- `docs/GROWTHINO_INVENTORY_SPEC.md`
- `docs/GROWTHINO_INVENTORY_RESERVATION_IMPLEMENTATION_SPEC.md`
- `docs/GROWTHINO_SERVER_API_CONTRACTS.md`
- `docs/GROWTHINO_ORDER_LIFECYCLE.md`
- `docs/GROWTHINO_PAYMENT_SECURITY_SPEC.md`
- `docs/GROWTHINO_SHIPPING_RETURNS_SPEC.md`
- `docs/GROWTHINO_CATALOG_ENTRY_WORKFLOW.md`
- `docs/GROWTHINO_INVENTORY_WAREHOUSE_DELIVERY.md`
- `docs/GROWTHINO_COMMERCE_OPERATIONS_DELIVERY.md`
- `docs/GROWTHINO_AUTOMATED_QA_TEST_PLAN.md`
- `docs/GROWTHINO_TECHNICAL_ARCHITECTURE_ROADMAP.md`

## کنترل‌های قطعی
- پروژه Supabase موجود روی پلن Free است؛ هیچ ارتقا یا هزینه‌ای انجام نشود.
- هیچ جدول آموزشی/داده موجود حذف یا بازنویسی نشده است.
- هیچ سفارش یا پرداخت واقعی ساخته نشده است.
- هیچ درگاه، پیامک، ایمیل پولی یا شرکت حمل متصل نشده است.
- هیچ migration یا DDL فروشگاهی روی دیتابیس زنده اجرا نشده است.
- هیچ merge به main یا deploy سایت اصلی انجام نشده است.
- تمام رابط‌ها داده آزمایشی دارند و با refresh ممکن است reset شوند.

## بازبینی یکپارچگی سفارش‌ها (2026-12-30)
در proposal عملیات تجارت، دو کلید خارجی مرکب اضافه شد تا هر قلم سفارش نتواند به سفارش فرعی فروشنده‌ای دیگر یا listing متعلق به فروشنده/variant دیگری اشاره کند. تست‌های منفی و مثبت متناظر به QA plan افزوده شد. این اصلاح فقط در فایل proposal است و روی دیتابیس زنده اعمال نشده است.

## اسکلت API سمت سرور (ثبت‌شده، deploy نشده)
مسیر: `supabase/functions/marketplace-api/`
- `index.ts`: health endpoint و مسیرهای محافظت‌شده با اعتبارسنجی JWT؛ مسیرهای عملیاتی عمداً پاسخ 501 می‌دهند تا RPC و کنترل مالکیت واقعاً پیاده‌سازی و آزموده شوند.
- `_shared/http.ts`: پاسخ JSON و CORS مبتنی بر allowlist محیطی.
- `_shared/validation.ts`: اعتبارسنجی UUID، کلید idempotency و JSON object.
- `tests/validation_test.ts`: تست‌های واحد پایه.
- `deno.json`: نسخه pin شده Supabase JS.
این اسکلت هیچ service-role secret ندارد و از آن استفاده نمی‌کند. متغیرهای محیطی لازم برای اجرا: `SUPABASE_URL`, `SUPABASE_ANON_KEY`, `ALLOWED_ORIGINS`. این فایل‌ها فقط در GitHub ثبت شده‌اند؛ نه تست Deno در محیط واقعی اجرا شده و نه Edge Function deploy شده است.

## یافته‌های ممیزی فنی 2026-12-30
- فهرست جداول فعلی Supabase فقط ساختار آموزشی را نشان می‌دهد؛ ستون `profiles.role` همچنان فقط `student/admin` است و نباید برای نقش‌های فروشگاهی دستکاری شود.
- فهرست migrationهای Supabase خالی برگشت و جدول `supabase_migrations.schema_migrations` در بررسی خواندنی پیدا نشد؛ بنابراین baseline و تاریخچه migration هنوز قابل اتکا نیست.
- هیچ Edge Function فعالی در پروژه دیده نشد.
- در سه SQL proposal، نام‌های اصلی وابستگی انبار/سفارش با هم هم‌خوان هستند: `marketplace_warehouses` و `marketplace_inventory_reservations` در inventory و ارجاع آن‌ها در commerce؛ FK اختیاری `order_id` به `marketplace_orders` در proposal سفارش تعریف می‌شود.
- Security Advisor همچنان هشدار leaked-password protection، دو SECURITY DEFINER قدیمی قابل اجرا برای authenticated، سه RLS initplan و ۱۳ مورد multiple permissive policies را گزارش می‌کند. این هشدارها متعلق به سطح فعلی پروژه‌اند و قبل از تغییر باید سیاست‌های آموزشی موجود جداگانه بررسی شوند.

## کارهای باقی‌مانده برای اجرای واقعی
1. تثبیت baseline و migration tracking و تهیه backup/restore plan.
2. بازبینی و یکپارچه‌سازی سه proposal و اصلاح هر mismatch.
3. محیط تست غیرتولیدی رایگان یا راهکار تست محلی بدون ارتقای پلن.
4. پیاده‌سازی Edge Functions/RPC با JWT validation، seller/customer ownership، idempotency، audit و secrets امن.
5. افزودن read APIهای محدود و اتصال پنل‌ها.
6. تست RLS با دو فروشنده و دو مشتری؛ تست هم‌زمانی رزرو و checkout؛ تست callback جعلی/تکراری؛ تست regression آموزشی.
7. انتخاب درگاه/حمل‌کننده فقط پس از بررسی دسترسی و هزینه و تأیید مالک.
8. انتشار فقط با تأیید صریح مالک.

## معیار صداقت وضعیت
«فایل در GitHub ثبت شد» به معنی «قابلیت در سایت زنده فعال شد» نیست. «SQL proposal آماده شد» به معنی «جدول در Supabase ساخته شد» نیست. تا زمان انجام آزمون end-to-end در محیط غیرتولیدی، هیچ قابلیت سفارش/پرداخت/موجودی را عملیاتی تلقی نکنید.


## طراحی رزرو اتمیک سبد خرید (2026-12-30)
فایل جدید supabase/proposals/20261230_atomic_checkout_reserve_cart_v1.sql اضافه شد. تابع پیشنهادی marketplace_reserve_cart:
- ورودی cart lineها را اعتبارسنجی می‌کند و قیمت را از دیتابیس می‌خواند، نه از مرورگر.
- ردیف‌های موجودی را با ترتیب ثابت قفل می‌کند و ردیف‌های listing/catalog را برای جلوگیری از تغییر قیمت/وضعیت در میانه checkout قفل اشتراکی می‌کند.
- موجودی یک listing را به‌صورت deterministic بین چند انبار فعال تخصیص می‌دهد.
- order اصلی، seller orderها، item snapshotها، reservationها، inventory movements و audit event را در یک transaction می‌سازد؛ شکست هر قلم باید کل transaction را rollback کند.
- retry با customer + idempotency key به همان order پاسخ می‌دهد.
- اجرای مستقیم anon/authenticated بسته است؛ Edge Function مورد اعتماد باید JWT را بررسی و customer_id را از هویت احراز‌شده استخراج کند.
- کمیسیون و هزینه ارسال در این نسخه عمداً محاسبه نشده‌اند؛ shipping صفر و commission snapshot با وضعیت not_calculated است، بنابراین این proposal به‌تنهایی مجوز دریافت وجه یا checkout عملیاتی نیست.
- provisioning ردیف balance هنگام checkout باید با قفل listing هماهنگ شود؛ این محدودیت به pre-apply gates افزوده شده است.

**وضعیت آزمون:** SQL در Supabase اجرا نشده و تست PostgreSQL/Deno یا concurrency اجرا نشده است. این فایل صرفاً proposal است و پیش از staging نیازمند بازبینی syntax، grants، وابستگی‌ها، lock ordering، idempotency و سناریوهای rollback است. هیچ deploy، migration زنده، merge یا هزینه‌ای انجام نشده است.


## آزادسازی رزرو و قطعی‌کردن موجودی پس از پرداخت (2026-12-30)
فایل `supabase/proposals/20261230_payment_commit_and_reservation_expiry_v1.sql` به شاخه توسعه اضافه شد:
- RPC پیشنهادی `marketplace_expire_reservations`: پردازش batch محدود سفارش‌های منقضی، آزادسازی reservationهای active، کاهش reserved بدون دست‌زدن به on_hand، ثبت movement idempotent و لغو order/seller orders و payment attempts باز.
- RPC پیشنهادی `marketplace_commit_verified_payment`: تطبیق مبلغ سفارش و payment attempt با مبلغ تأییدشده، commit اتمیک تمام رزروها، کاهش on_hand و reserved، ثبت sale movements و انتقال سفارش‌ها به paid.
- هر دو تابع فقط به service_role مجوز اجرا می‌دهند. تابع commit فقط پس از آن قابل استفاده است که adapter واقعی درگاه، امضا/توکن و وضعیت پرداخت را مستقل و server-to-server تأیید کرده باشد.
- مغایرت مبلغ به verification_required و رویداد needs_review تبدیل می‌شود؛ موجودی commit نمی‌شود.
- برنامه QA و قراردادهای API برای سناریوهای expiry، callback تکراری، race condition و rollback به‌روزرسانی شد.

**محدودیت‌های فعلی:** درگاه پرداخت و adapter واقعی هنوز انتخاب/پیاده‌سازی نشده‌اند؛ ایجاد payment attempt و payment initiation هنوز فعال نیست. هیچ SQL روی Supabase اجرا نشده و هیچ پرداختی عملیاتی نیست. ابزارهای محلی PostgreSQL/Deno/Docker در محیط بررسی حاضر نبودند؛ بنابراین تست syntax/runtime، concurrency و rollback انجام نشده است. هیچ deploy، merge به main یا هزینه‌ای انجام نشده است.


## 2026-12-30 follow-up engineering
- Corrected order idempotency uniqueness to `UNIQUE(customer_id,idempotency_key)`, matching the customer-scoped advisory lock and replay lookup in checkout.
- Added a server-only unpaid-order cancellation proposal with customer ownership check, deterministic reservation/balance locking, idempotent stock release, and a hard stop when an external payment attempt may still complete.
- Added QA coverage and API contract for cancellation and customer-scoped idempotency.
- These are branch-only proposals and documentation. No SQL was applied to the live Supabase project; no gateway, Edge Function, deployment, merge, or paid upgrade was performed.
- Local PostgreSQL/Deno/Docker executables are unavailable in the current environment, so SQL/runtime tests have not been executed. Staging validation remains a mandatory gate.


## 2026-12-30 consistency hardening
- Order idempotency is now customer-scoped in the commerce schema proposal, matching checkout's advisory lock and replay lookup.
- Checkout rejects a NULL reservation TTL.
- Reservation expiry now pre-locks affected balances in deterministic balance-ID order, matching checkout, payment commit and customer cancellation.
- Verified-payment replay is checked before mismatch handling, preventing a duplicate altered callback from downgrading an already verified payment attempt.
- Provider reference input is bounded and rejects leading/trailing whitespace and control characters.
- Added unpaid-order cancellation proposal with strict ownership check and payment-session guard.
- All SQL remains proposal-only; no live schema changes, tests, gateway integration, deployment or spending occurred.


## Payment expiry safety correction
- Reservation expiry now skips orders with any `initiated`, `pending`, or `verification_required` payment attempt.
- The expiry worker no longer marks payment attempts expired on its own. Only a trusted provider adapter, after authoritative server-to-server reconciliation, may mark an attempt failed/expired.
- This prevents stock release while an external payment may still settle and preserves the `verification_required` review state.


## Provider-neutral payment adapter contract
- Added `docs/GROWTHINO_PAYMENT_GATEWAY_ADAPTER_CONTRACT.md` defining server-side session creation, signed callback verification, independent provider inquiry, reconciliation, refund boundaries, state transitions and acceptance tests.
- No payment provider was chosen or connected. Payment initiation remains disabled until provider eligibility and merchant onboarding are confirmed.


## Verified live baseline — 2026-12-30
- Current live educational data counts: profiles 3; courses 1; content_pages 11; support_tickets 2; all other existing public educational tables listed in the audit have 0 rows.
- No marketplace tables/functions exist in live public schema; no Edge Function is deployed. All marketplace schema and RPCs remain unexecuted proposals.
- `is_admin()` is required by current RLS policies. Its EXECUTE permission must not be revoked until an alternative policy-safe design is prepared and tested. `admin_list_students()` checks the caller's profile role internally.
- Current advisor findings are documented without blind policy/index changes. No live changes were made.


## Legacy database performance follow-up
- Added proposal-only covering indexes for six live unindexed foreign keys, based on the exact current advisor findings and index catalog.
- Added proposal-only, semantics-preserving auth.uid() initplan optimization for the three live RLS performance findings.
- These proposals deliberately do not drop existing indexes, merge permissive policies, or revoke `is_admin()` execution because existing RLS policies depend on it.
- No live SQL was applied. Controlled test and query-plan comparison are still required.


## Inventory mutation boundary (2026-12-30)
- Added proposal-only RPC `marketplace_adjust_inventory` for controlled stock receipts and manual corrections.
- Caller identity is derived from `auth.uid()`; seller owner/manager/inventory and marketplace warehouse/operations/superadmin roles are checked server-side.
- The RPC locks one balance row, prevents on-hand from falling below reserved + unavailable, increments version, and writes an idempotent movement plus audit event atomically.
- Exact retries return the original movement; reuse of an idempotency key with a different payload is rejected.
- The SQL and contract are in `supabase/proposals/20261230_inventory_adjustment_rpc_v1.sql` and `docs/GROWTHINO_INVENTORY_MUTATION_RPC.md`.
- Proposal only: not run, not runtime-tested, and not connected to the preview UI. Staging review must validate composite types, grants, role matrix, concurrent replay, overflow and rollback. No live changes, deploy, merge or spending occurred.


## انتقال اتمیک بین انبارها (2026-12-30)
- RPC پیشنهادی `marketplace_transfer_inventory` و قرارداد آن اضافه شد.
- انتقال فقط برای یک listing و بین دو انبار فعال انجام می‌شود؛ هر دو balance باید از قبل وجود داشته باشند.
- دو balance با ترتیب ثابت UUID قفل می‌شوند؛ مقدار رزروشده و غیرقابل‌فروش منتقل نمی‌شود و موجودی قابل‌فروش مبدأ کنترل می‌شود.
- دو movement جفت‌شده transfer_out/transfer_in و یک audit event در یک transaction ثبت می‌شوند؛ شکست هر بخش کل انتقال را rollback می‌کند.
- کنترل نقش seller/admin، تطبیق مالکیت انبارهای seller-scoped و idempotency برای replay/conflict در RPC لحاظ شده است.
- فایل‌ها: `supabase/proposals/20261230_atomic_inventory_transfer_v1.sql` و `docs/GROWTHINO_ATOMIC_INVENTORY_TRANSFER.md`.
- صرفاً proposal؛ اجرا و runtime test نشده، به UI وصل نیست و هیچ تغییری روی Supabase زنده انجام نشده است.


## Inventory operations expansion (2026-12-30)
- Added proposal-only public availability projection: `marketplace_public_inventory_availability` (batch capped at 200, public listing filter, sellable quantity and stock state only).
- Added proposal-only seller inventory report: `marketplace_seller_inventory_report` (bounded pagination and seller/admin role checks; physical, reserved, unavailable and sellable quantities per warehouse).
- Added fail-closed Edge Function route registrations for `/inventory/adjust` and `/inventory/transfer`; these routes still return NOT_IMPLEMENTED after JWT validation and are not deployed.
- Added dedicated contracts and expanded QA cases for adjustment, transfer, public stock projection and seller inventory reporting.
- All new SQL remains unexecuted proposals. No UI is connected to live data; no live schema change, deployment, merge or spending occurred.


## Inventory validation hardening (2026-12-30)
- Adjustment RPC now rejects directionally invalid movements: receive/restock must increase on-hand; damage must decrease it; generic adjustment may move either direction.
- QA acceptance coverage updated. SQL remains proposal-only and unexecuted.


## Product media and seller document storage (2026-12-30)
- Added proposal-only media metadata table and separated storage buckets for product images and private seller verification documents.
- Product image bucket is private; read access is gated by approved media, published product and a currently public listing. Seller document bucket has no public read policy; operations/superadmin review access only.
- Seller uploads are scoped by seller UUID folder and role; media metadata approval remains a separate server-side step.
- Added storage security acceptance tests. No storage bucket or policy was created on live Supabase; proposal requires isolated staging review and does not touch educational media.
