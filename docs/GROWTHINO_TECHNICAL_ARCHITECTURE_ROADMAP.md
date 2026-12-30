# رشدینو — نقشه اجرای فنی یکپارچه

وضعیت در 2026-12-30: طراحی دامنه و چند پیش‌نمایش تعاملی در شاخه توسعه ثبت شده‌اند؛ اتصال تولیدی و migration زنده هنوز انجام نشده است.

## 1) معماری هدف
- رابط فارسی RTL و واکنش‌گرا.
- Supabase Auth/Postgres/Storage برای هویت، داده و رسانه.
- Edge Functions یا عملیات server-side تراکنشی برای رزرو، checkout، پرداخت و عملیات حساس.
- GitHub به‌عنوان منبع نسخه‌دار؛ همه تغییرات در `growthino-marketplace-foundation`.
- کلید service_role فقط سمت سرور و هرگز در مرورگر/HTML/repository عمومی.

## 2) حفظ سایت آموزشی
- جداول آموزشی فعلی `profiles`, `courses`, `enrollments`, `lessons`, `orders`, `lesson_progress`, `media_assets`, `chapters`, `support_tickets`, `content_pages` دست‌نخورده بمانند.
- مدل فروشگاه فقط از جداول با پیشوند `marketplace_` استفاده کند.
- هیچ drop/truncate/rename یا تغییر معنای ستون‌های موجود مجاز نیست.
- قبل از هر migration: baseline، snapshot/backup، dependency map، RLS، grants، triggers، functions و Storage policies ثبت شوند.

## 3) ماژول‌ها و وابستگی
1. Identity و عضویت فروشنده/نقش مدیر.
2. Catalog: category, brand, product, variant.
3. Seller listing و قیمت.
4. Warehouse و inventory balance/movement/reservation.
5. Cart quote و checkout چندفروشنده‌ای.
6. Orders و seller orders.
7. Payment attempts/events و refunds.
8. Shipment/events و returns.
9. Commission, ledger, reconciliation, payouts.
10. Customer/seller/admin panels, support, reporting.

ترتیب اجرای proposalها: foundation → inventory → commerce operations. هیچ proposal به‌تنهایی migration تولیدی محسوب نمی‌شود.

## 4) واحد پول و snapshot
- مقدار ذخیره‌شده integer IRR (ریال) است؛ نمایش تومان با تقسیم بر ۱۰.
- هر سفارش snapshot قیمت، تخفیف، ارسال، نشانی، عنوان محصول، SKU، فروشنده و کمیسیون را حفظ کند.
- محاسبه مبلغ فقط سمت سرور؛ payload مرورگر مرجع قیمت نیست.

## 5) قواعد موجودی
- `available = on_hand - reserved - unavailable`.
- هر balance به listing فروشنده + warehouse تعلق دارد.
- رزرو تمام اقلام checkout اتمیک و all-or-nothing، با idempotency و قفل به ترتیب ثابت.
- commit پرداخت و آزادسازی رزرو فقط یک‌بار و با movement append-only.
- مرجوعی تا بازرسی وارد available نمی‌شود.

## 6) امنیت
- RLS فعال روی تمام جداول public.
- دسترسی پیش‌فرض جداول مالی/سفارش/انبار برای anon و authenticated بسته است تا APIهای read امن طراحی شوند.
- Edge Function باید JWT caller را اعتبارسنجی کند و سپس مالکیت customer، عضویت seller یا نقش admin را مستقل بررسی کند؛ استفاده از service_role به معنی اعتماد به ورودی کاربر نیست.
- هیچ نقش حساس از user-editable metadata استخراج نشود.
- helperهای SECURITY DEFINER فقط در صورت ضرورت، با search_path ثابت، مالکیت/grants بازبینی‌شده و آزمون صریح استفاده شوند.
- callback پرداخت باید با روش اختصاصی ارائه‌دهنده و در صورت امکان استعلام server-to-server تأیید شود.

## 7) وضعیت خروجی‌های شاخه توسعه
- معماری، مشخصات کاتالوگ، موجودی، رزرو، API، چرخه سفارش و پرداخت، ارسال/مرجوعی و پنل‌ها مستند شده‌اند.
- `marketplace-preview.html`: پیش‌نمایش فروشگاه.
- `seller-catalog-preview.html`: فرم ثبت کالا و بررسی مدیر.
- `inventory-management-preview.html`: داشبورد موجودی، رسید، اصلاح، انتقال و رزرو نمایشی.
- `commerce-operations-preview.html`: سفارش، پرداخت، ارسال، مرجوعی و تطبیق مالی نمایشی.
- SQLهای foundation/inventory/commerce فقط در `supabase/proposals/` هستند و اجرا نشده‌اند.
- QA plan شامل امنیت، دو فروشنده/دو مشتری، concurrency، پرداخت، ارسال و مرجوعی است.

## 8) مراحل بعدی برای تبدیل proposal به محصول واقعی
1. baseline/migration history و backup در محیط امن؛ بررسی هزینه/امکان محیط تست رایگان.
2. بازبینی کامل SQL و تطبیق نام ستون‌ها/FKها بین سه proposal؛ اصلاح migration ordering.
3. اجرای آزمایشی فقط در دیتابیس غیرتولیدی مجاز و سپس آزمون schema/RLS با داده مصنوعی.
4. طراحی و پیاده‌سازی Edge Functions با JWT validation، ownership checks، idempotency، audit و provider sandbox.
5. اتصال پیش‌نمایش‌ها به APIهای read/write محدود و مدیریت خطا/بارگذاری.
6. تست‌های concurrency و regression سایت آموزشی.
7. تنها با تأیید مالک: برنامه merge/deploy و migration تولیدی.

## 9) دروازه‌های توقف
- هیچ هزینه، ارتقا، خرید سرویس، پیامک/ایمیل پولی، درگاه یا قرارداد بدون تأیید صریح.
- هیچ migration روی دیتابیس زنده، merge به main، انتشار سایت یا تغییر دامنه بدون تأیید.
- اگر تست RLS، backup/restore یا rollback ناقص باشد، انتشار متوقف.
- اگر قابلیت به پلن پولی نیاز داشته باشد، گزینه رایگان یا کاهش دامنه بررسی شود.

## 10) تعریف تکمیل
مشتری بتواند کالا را جست‌وجو، فیلتر، سفارش و پیگیری کند؛ فروشنده کالا، موجودی و سفارش خودش را مدیریت کند؛ مدیر کاتالوگ، فروشندگان و عملیات را کنترل کند؛ پرداخت و مرجوعی قابل تطبیق باشند؛ موجودی در خرید هم‌زمان oversell نکند؛ و داده‌های آموزشی قبلی سالم بمانند.
