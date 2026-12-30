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
