# رشدینو — وضعیت اجرایی پروژه

آخرین به‌روزرسانی: 2026-12-25
شاخه فعال توسعه: growthino-marketplace-foundation
مخزن: behdis2-lang/naeimi
Supabase project: zowmefbbhowjyozynpay
Supabase status: ACTIVE_HEALTHY
محدودیت مالی: هیچ هزینه/ارتقای پولی بدون تأیید صریح؛ تاکنون هیچ هزینه‌ای تأیید یا پرداخت نشده است.

## 1) خروجی‌های موجود در شاخه

### معماری و مشخصات
- docs/GROWTHINO_MARKETPLACE_ARCHITECTURE.md
- docs/GROWTHINO_INVENTORY_SPEC.md
- docs/GROWTHINO_ORDER_LIFECYCLE.md
- docs/GROWTHINO_SELLER_ADMIN_PANELS.md
- docs/GROWTHINO_CATALOG_VARIANTS_SPEC.md
- docs/GROWTHINO_CART_CHECKOUT_SPEC.md
- docs/GROWTHINO_PRICING_PROMOTIONS_SPEC.md
- docs/GROWTHINO_SHIPPING_RETURNS_SPEC.md
- docs/GROWTHINO_PAYMENT_SECURITY_SPEC.md
- docs/GROWTHINO_CUSTOMER_ACCOUNT_SUPPORT_SPEC.md
- docs/GROWTHINO_SELLER_ONBOARDING_SPEC.md
- docs/GROWTHINO_TECHNICAL_ARCHITECTURE_ROADMAP.md

### ممیزی و ایمنی
- docs/GROWTHINO_EXISTING_SUPABASE_AUDIT.md
- docs/GROWTHINO_DATABASE_BASELINE_AND_REMEDIATION.md
- supabase/proposals/20261225_security_remediation_draft.sql (نسخه قبلی superseded و comment-only)
- supabase/proposals/20261225_marketplace_foundation_v1.sql (پیشنهاد DDL فاز اول، اجرا نشده)
- docs/GROWTHINO_LIVE_SCHEMA_BASELINE.md
- docs/GROWTHINO_RLS_STORAGE_TEST_MATRIX.md

### پیش‌نمایش‌های رابط کاربری (داده آزمایشی)
- marketplace-preview.html — فروشگاه عمومی
- catalog-preview.html — دسته‌بندی، فیلتر، تنوع و پیشنهاد فروشندگان
- marketplace-panels-preview.html — پنل فروشنده و مدیریت
- checkout-preview.html — سبد چندفروشنده‌ای و مراحل تسویه

## 2) وضعیت واقعی دیتابیس

- پروژه اکنون ACTIVE_HEALTHY است.
- 10 جدول آموزشی موجود مشاهده شد و RLS همه آن‌ها فعال بود؛ شمارش مستقیم نشان داد profiles=3، courses=1 و support_tickets=2 رکورد دارند. enrollments، lessons، orders و media_assets فعلاً صفرند.
- جدول‌های فعلی: profiles، courses، enrollments، lessons، orders، lesson_progress، media_assets، chapters، support_tickets، content_pages.
- هیچ جدول مارکت‌پلیسی در schema فعلی مشاهده نشد.
- هیچ Edge Function فهرست نشد.
- Storage bucket فعلی course-media خصوصی است.
- ابزار list_migrations خروجی خالی داد؛ در عین حال 12 فایل migration در مخزن وجود دارد و relation استاندارد supabase_migrations.schema_migrations در دیتابیس مشاهده نشد. تطبیق migrationهای مخزن با دیتابیس هنوز اثبات نشده است.
- ممیزی read-only چند موضوع امنیتی برای بررسی/اصلاح شناسایی کرده است؛ از جمله policy بیش از حد باز خواندن فایل‌های media_assets منتشرشده و EXECUTE عمومی تابع is_admin().
- هیچ جدول، policy، function، grant، auth setting، index یا داده‌ای تغییر نکرده است.

## 3) وضعیت قابلیت‌ها

| قابلیت | وضعیت |
|---|---|
| معماری مارکت‌پلیس چندفروشنده‌ای | طراحی شده |
| موجودی و رزرو SKU | مشخصات ثبت شده |
| چرخه سفارش | مشخصات ثبت شده |
| پنل فروشنده/مدیریت | مشخصات و پیش‌نمایش ثبت شده |
| کاتالوگ و تنوع محصول | مشخصات و پیش‌نمایش ثبت شده |
| سبد و checkout چندفروشنده‌ای | مشخصات و پیش‌نمایش ثبت شده |
| قیمت و کمپین | مشخصات ثبت شده |
| پرداخت و دفترکل | مشخصات ثبت شده |
| ارسال و مرجوعی | مشخصات ثبت شده |
| حساب مشتری و پشتیبانی | مشخصات ثبت شده |
| جذب و تأیید فروشنده | مشخصات ثبت شده |
| اتصال واقعی frontend به Supabase | انجام نشده |
| جدول‌ها و RLS مارکت‌پلیس | ایجاد نشده |
| Edge Functions | ایجاد نشده |
| درگاه پرداخت و ارسال واقعی | متصل نشده |
| انتشار روی سایت اصلی | انجام نشده |

## 4) گام‌های بعدی و وابستگی‌ها

### گام 1 — ایمن‌سازی و baseline
- بازبینی proposal امنیتی در محیط غیرتولیدی.
- ثبت تست‌های RLS فعلی سایت آموزشی.
- تعیین روش رسمی migration tracking و ساخت baseline قابل اتکا.
- گرفتن/تأیید روش بازیابی پیش از هر DDL.

### گام 2 — آماده‌سازی قبل از migration
- تکمیل baseline ساختار زنده و بررسی constraints.
- اجرای تست‌های RLS/Storage فقط در محیط آزمایشی.
- بازبینی پیش‌نویس فاز اول و تعیین مسیر امن ایجاد فروشنده/عضویت اولیه.

### گام 3 — هویت و عضویت مارکت‌پلیس
- افزودن مدل مستقل عضویت فروشنده و نقش‌های فروشگاهی.
- حفظ profiles.role فعلی student/admin.
- آزمون عدم دسترسی بین دو فروشنده.

### گام 4 — کاتالوگ و عرضه
- دسته‌بندی، برند، محصول مرجع، ویژگی و رسانه.
- listing فروشنده، SKU و تنوع.
- گردش بررسی و انتشار.

### گام 5 — موجودی و سفارش
- انبار، balance، reservation، movement.
- cart، checkout، orders و seller_orders.
- تست هم‌زمانی و idempotency.

### گام 6 — پرداخت و پس از خرید
- درگاه آزمایشی/واقعی پس از بررسی دسترسی و هزینه.
- ارسال، tracking، مرجوعی و refund.
- کمیسیون، ledger و تسویه.

### گام 7 — اتصال و راه‌اندازی
- اتصال UI به APIهای امن.
- تست end-to-end و RLS.
- انتشار آزمایشی، سپس انتشار اصلی فقط با تأیید صریح.

## 5) قواعد تغییرناپذیر پروژه
- سایت آموزشی و داده‌های فعلی باید حفظ شوند.
- هیچ migration یا SQL تغییردهنده بدون تأیید صریح جداگانه اجرا نشود.
- proposalهای SQL تا زمان بازبینی و تأیید، فقط فایل پیشنهادی هستند.
- هیچ deploy، merge به شاخه اصلی، تغییر دامنه یا اقدام هزینه‌زا بدون اجازه صریح انجام نشود.
- هرجا سرویس پولی لازم شد، گزینه رایگان بررسی و محدودیت آن شفاف اعلام شود.
