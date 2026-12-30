# رشدینو — بسته سفارش، پرداخت، ارسال و مرجوعی

وضعیت: مدل داده و پیش‌نمایش عملیات آماده شده؛ هیچ درگاه، API یا migration روی پروژه زنده اجرا نشده است.

## وابستگی و ترتیب
این طرح به ترتیب به این موارد وابسته است:
1. `20261225_marketplace_foundation_v1.sql` برای seller، listing و variant.
2. `20261225_inventory_foundation_v1.sql` برای warehouse، balance و reservation.
3. `20261225_commerce_operations_v1.sql` برای order، payment، shipment و return.

اجرای این فایل‌ها در محیط اصلی ممنوع است تا baseline، نسخه‌بندی migration، محیط تست، بازبینی grants/RLS و تأیید مالک تکمیل شود.

## مدل سفارش چندفروشنده‌ای
- یک `marketplace_orders` برای مشتری و snapshot نشانی/قیمت.
- به ازای هر فروشنده یک `marketplace_seller_orders`.
- هر قلم به یک seller order، listing، variant و seller تعلق دارد.
- هر سفارش اصلی می‌تواند چند مرسوله مستقل داشته باشد.
- قیمت‌ها integer IRR هستند؛ UI تومان را با تقسیم بر ۱۰ نمایش می‌دهد.
- جمع مبلغ از رابطه subtotal - discount + shipping محاسبه و با constraint کنترل می‌شود.

## Checkout و رزرو
- quote فقط از listing منتشر و فعال، قیمت دیتابیس و آدرس معتبر ساخته می‌شود.
- checkout دوباره قیمت/وضعیت را می‌خواند و همه balanceها را با ترتیب ثابت قفل می‌کند.
- رزرو تمام اقلام سبد all-or-nothing است؛ شکست یک قلم کل تراکنش را rollback می‌کند.
- order و seller orders و order items و reservationها در یک transaction ایجاد می‌شوند.
- idempotency key یکتا است؛ payload متفاوت با همان کلید باید conflict بدهد.

## پرداخت
- تلاش پرداخت با مبلغ و ارز snapshotشده در سرور ایجاد می‌شود.
- redirect مرورگر یا پارامتر success به تنهایی پرداخت را تأیید نمی‌کند.
- callback باید با قرارداد مستند درگاه، شناسه تراکنش، مبلغ و سفارش اعتبارسنجی شود؛ در صورت امکان استعلام server-to-server.
- callback تکراری یا out-of-order فقط یک بار اثر دارد.
- پرداخت موفق و commit موجودی در transaction idempotent انجام می‌شود.
- درگاه انتخاب نشده و هیچ secret یا حساب پذیرندگی ایجاد نشده است.

## ارسال و تحویل
- هر seller order می‌تواند چند shipment داشته باشد.
- مقصد در سفارش و مرسوله snapshot می‌شود.
- status فقط از ماشین حالت مجاز عبور می‌کند؛ هر انتقال در shipment_events ثبت می‌شود.
- نسخه اول ثبت دستی carrier و tracking code دارد؛ اتصال API حمل‌کننده نیازمند بررسی دسترسی و هزینه است.

## مرجوعی و بازپرداخت
- درخواست مرجوعی به order item و customer متصل است و quantity سقف خرید منهای مرجوعی‌های قبلی دارد.
- دریافت کالا، بازرسی و تصمیم قابل‌فروش‌بودن ثبت می‌شود.
- کالا قبل از بازرسی وارد available نمی‌شود؛ restock فقط از مسیر inventory movement انجام می‌شود.
- refund با idempotency و سقف مبلغ پرداخت‌شده باقی‌مانده انجام می‌شود.
- بازپرداخت مالی و restock دو عملیات جدا هستند.

## امنیت
- همه جدول‌های مالی و سفارش RLS دارند و هیچ grant مستقیم به anon/authenticated داده نشده است؛ fail-closed تا طراحی read API.
- service_role فقط سمت سرور و هرگز در مرورگر؛ Edge Function باید JWT caller را اعتبارسنجی و مالکیت/نقش را مستقل بررسی کند.
- اطلاعات کارت، کلید درگاه، token و payload خام حساس در log ذخیره نشود.
- audit eventها append-only طراحی شوند؛ هر عملیات actor، زمان، نتیجه، دلیل و correlation id داشته باشد.
- finance نمی‌تواند موجودی یا وضعیت moderation را تغییر دهد؛ seller فقط seller order خودش را مدیریت می‌کند.

## پیش‌نمایش
`commerce-operations-preview.html` شامل سفارش‌ها، پرداخت نمایشی، مرسوله‌ها، مرجوعی و تطبیق مالی ساختگی است. داده‌ها فقط در حافظه صفحه‌اند و با refresh پاک می‌شوند؛ هیچ API یا درگاه واقعی فراخوانی نمی‌شود.

## پذیرش پیش از اتصال واقعی
- تست دو مشتری و دو فروشنده برای عدم نشت داده.
- checkout هم‌زمان آخرین واحد و تست idempotency.
- rollback کامل در شکست یک قلم checkout.
- callback جعلی/تکراری/مبلغ متفاوت/مرجع اشتباه.
- انتقال وضعیت غیرمجاز shipment.
- مرجوعی بیشتر از مقدار خریداری‌شده.
- refund تکراری یا بیش از مبلغ capture شده.
- restock فقط بعد از inspection.
- regression تمام جداول آموزشی فعلی.

## وضعیت فعلی
فایل SQL صرفاً proposal است؛ هیچ جدول یا داده‌ای در Supabase زنده تغییر نکرده. UI پیش‌نمایش است؛ سفارش، پرداخت، حمل، پیامک، ایمیل و بازپرداخت واقعی فعال نیستند. هیچ هزینه یا ارتقایی انجام نشده است.
