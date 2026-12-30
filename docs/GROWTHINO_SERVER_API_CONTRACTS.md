# رشدینو — قرارداد API و عملیات سمت سرور مارکت‌پلیس

وضعیت: قرارداد اجرایی برای توسعه؛ هیچ Edge Function یا API جدیدی deploy نشده است.

## اصل معماری
مرورگر فقط درخواست کاربر را می‌فرستد و نتیجه مجاز را نمایش می‌دهد. قیمت نهایی، نقش، موجودی، رزرو، کمیسیون، وضعیت پرداخت و مالکیت سفارش فقط سمت سرور محاسبه و اعتبارسنجی می‌شوند. کلید service_role هرگز در مرورگر، HTML، مخزن عمومی یا log قرار نمی‌گیرد.

## توابع پیشنهادی

### 1. seller-application
- POST /seller-application
- ورودی: نام نمایشی فروشگاه، نوع شخصیت حقوقی/حقیقی، اطلاعات تماس و فیلدهای احراز هویت موردنیاز.
- کنترل: محدودسازی نرخ، اعتبارسنجی schema، ثبت درخواست با وضعیت pending_review؛ عدم ساخت عضویت owner قبل از تأیید.
- خروجی: application_id و status؛ هرگز اسناد خصوصی را در پاسخ عمومی برنگرداند.

### 2. seller-review
- POST /admin/sellers/{seller_id}/review
- نقش مجاز: operations یا superadmin.
- ورودی: approve/reject/suspend، reason اجباری، version برای جلوگیری از overwrite.
- اثر: تغییر وضعیت فروشنده و ثبت audit event؛ در approve، ایجاد عضویت owner فقط با شناسه کاربر تأییدشده و در همان transaction.
- ممنوع: تغییر نقش با user metadata یا درخواست خود فروشنده.

### 3. catalog-submit
- POST /seller/listings
- نقش مجاز: seller owner/manager/catalog.
- ورودی: product/variant reference، seller_sku، price_irr، handling_days و مشخصات لازم.
- کنترل: seller membership فعال، variant قابل عرضه، قیمت عدد صحیح مثبت، یکتایی SKU فروشنده، عدم عبور از محدودیت دسته/برند.
- خروجی: listing id و moderation status. فروشنده نمی‌تواند listing را مستقیماً published/active کند.

### 4. catalog-moderate
- POST /admin/catalog/{listing_id}/moderate
- نقش مجاز: catalog/operations/superadmin.
- ورودی: approve/reject و reason در صورت رد.
- کنترل: بررسی محصول، تصاویر، مشخصات، ممنوعیت‌های کالا و مالکیت؛ ثبت actor و timestamp.

### 5. inventory-receive / inventory-adjust
- POST /seller/inventory/receive و POST /seller/inventory/adjust
- نقش مجاز: inventory یا manager؛ adjustment حساس ممکن است تأیید دوم بخواهد.
- ورودی: warehouse_id، listing_id، quantity، reason، idempotency_key و reference.
- کنترل: مجوز انبار، مقدار صحیح مثبت، reason اجباری، قفل تراکنشی balance و ثبت movement append-only.

### 6. cart-quote
- POST /cart/quote
- ورودی: listing ids، quantities، نشانی/کدپستی و کد تخفیف.
- خروجی: قیمت معتبر، تخفیف، هزینه ارسال برآوردی، فروشنده‌های درگیر و زمان انقضای quote.
- کنترل: همه قیمت‌ها و وضعیت انتشار از دیتابیس خوانده شود؛ قیمت ارسالی مرورگر قابل اعتماد نیست. این endpoint موجودی را رزرو نمی‌کند.

### 7. checkout-reserve
- POST /checkout/reserve
- ورودی: quote id، idempotency key، نشانی تحویل و اطلاعات تماس لازم.
- کنترل: quote معتبر و منقضی‌نشده، بازخوانی قیمت، محاسبه مجدد تخفیف/ارسال، رزرو all-or-nothing، ایجاد order و seller orders در transaction.
- خروجی: order id، مبلغ نهایی، expires_at و اطلاعات لازم برای شروع پرداخت.

### 8. payment-initiate / payment-callback
- آغاز پرداخت فقط از سمت سرور و با مبلغ order ذخیره‌شده.
- callback باید امضا/توکن درگاه، merchant reference، مبلغ و وضعیت را اعتبارسنجی کند.
- callback تکراری idempotent باشد؛ فقط یک انتقال وضعیت به paid و یک commit موجودی انجام شود.
- هیچ پارامتر مبلغ یا وضعیت پرداخت از مرورگر پذیرفته نشود.

### 9. reservation-expire
- اجرای زمان‌بندی‌شده با حداقل دسترسی لازم.
- فقط reservationهای pending با expires_at گذشته را با قفل ردیفی آزاد کند.
- هر آزادسازی با idempotency و movement/event ثبت شود.
- قبل از فعال‌سازی، نرخ اجرا، سقف batch، retry و مانیتورینگ تعریف شود.

## قرارداد خطا
- AUTH_REQUIRED: کاربر وارد نشده است.
- FORBIDDEN: نقش یا مالکیت کافی نیست.
- VALIDATION_ERROR: ورودی نامعتبر.
- LISTING_UNAVAILABLE: کالا منتشر/فعال نیست.
- INSUFFICIENT_STOCK: موجودی کافی نیست؛ مقدار قابل فروش تازه برگردد.
- QUOTE_EXPIRED: قیمت‌گذاری منقضی شده و باید quote تازه ساخته شود.
- IDEMPOTENCY_CONFLICT: همان کلید با payload متفاوت استفاده شده است.
- PAYMENT_VERIFICATION_FAILED: callback یا اطلاعات پرداخت معتبر نیست.
- CONFLICT: وضعیت منبع همزمان تغییر کرده است؛ کاربر باید وضعیت تازه را دریافت کند.

## ثبت رویداد و مشاهده‌پذیری
- هر عملیات با correlation_id، actor_id، entity_id، action، result، timestamp و duration ثبت شود.
- اطلاعات کارت بانکی، رمز، access token، اسناد هویتی و داده حساس در log ذخیره نشود.
- خطاهای پرداخت و موجودی قابل جست‌وجو باشند اما داده محرمانه redact شود.
- دسترسی به log برای نقش مالی/پشتیبانی محدود و audit شود.

## تست‌های ضروری قبل از deploy
1. درخواست بدون ورود و با token منقضی.
2. فروشنده A درخواست روی listing فروشنده B.
3. کاربر عادی تلاش برای فراخوانی endpoint مدیریت.
4. تغییر price در payload مرورگر.
5. دو checkout هم‌زمان روی آخرین واحد کالا.
6. تکرار checkout و callback با idempotency key یکسان.
7. callback با مبلغ/merchant reference نادرست.
8. انقضای رزرو هم‌زمان با callback پرداخت.
9. خطای میانی در سفارش چندفروشنده‌ای و rollback کامل.
10. بررسی عدم افشای service_role و داده‌های خصوصی در bundle و log.

## دروازه انتشار
هیچ endpointی تا زمان تعیین baseline، migration tracking، آزمون RLS، تست concurrency، secrets، CORS، rate limit و rollback deploy نشود.

## توابع تراکنشی رزرو و پرداخت (پیشنهاد 2026-12-30)
فایل `supabase/proposals/20261230_payment_commit_and_reservation_expiry_v1.sql` دو RPC محدودشده به service_role پیشنهاد می‌کند:

### marketplace_expire_reservations
- batch محدود ۱ تا ۲۰۰ سفارش منقضی‌شده را با FOR UPDATE SKIP LOCKED برمی‌دارد.
- ترتیب قفل‌ها: order → reservations → inventory balances.
- فقط رزروهای active را آزاد می‌کند، reserved را کاهش می‌دهد، on_hand را دست‌نخورده نگه می‌دارد، movement idempotent می‌نویسد و سفارش/سفارش‌های فرعی و تلاش پرداخت pending را منقضی/لغو می‌کند.
- اجرای تکراری نباید آزادسازی یا movement تکراری بسازد.

### marketplace_commit_verified_payment
- فقط پس از تأیید مستقل پرداخت از طریق adapter سمت سرور درگاه قابل فراخوانی است.
- مبلغ تأییدشده، مبلغ payment attempt و مبلغ سفارش را تطبیق می‌دهد.
- تمام رزروهای سفارش را یک‌جا commit می‌کند؛ on_hand و reserved هر دو کاهش می‌یابند.
- callback تکراری با همان مرجع درگاه idempotent است.
- مغایرت مبلغ به وضعیت verification_required و صف بررسی می‌رود و موجودی commit نمی‌شود.
- این RPC خودش امضا/توکن درگاه را بررسی نمی‌کند؛ اتصال درگاه و adapter اختصاصی هنوز ساخته نشده‌اند.

**محدودیت اجرا:** این دو تابع proposal هستند. هنوز SQL روی Supabase اجرا نشده، محیط PostgreSQL محلی در دسترس نبود و تست concurrency/rollback اجرا نشده است. پیش از اجرا باید ترتیب قفل‌ها، رفتار callback دیررس، سیاست تلاش‌های پرداخت چندگانه، reconciliation و تست‌های ایزوله بازبینی شوند.


## Unpaid order cancellation
- Server endpoint: authenticated customer requests cancellation for an order they own.
- Edge Function validates JWT and derives customer_id from claims; client-supplied customer IDs are ignored/rejected.
- Before invoking `marketplace_cancel_pending_order`, the server must ensure any external payment session is closed or independently verified as not paid. The RPC refuses cancellation while an attempt is `initiated`, `pending`, or `verification_required`.
- The RPC releases active inventory reservations atomically, leaves on_hand unchanged, marks order and pending seller orders cancelled, and is idempotent.
- Paid orders use a separate refund/return workflow and must never be routed through this cancellation endpoint.

## Idempotency key scope
- Checkout key uniqueness is per customer: `UNIQUE(customer_id, idempotency_key)`.
- The same key may be used by different customers without cross-customer replay or a global unique-key collision.


## Checkout idempotency and cancellation update
- Checkout idempotency key scope is per customer, not global. A retry by the same customer returns their existing order; another customer using the same key receives an independent order.
- Cancellation endpoint must authenticate the customer, derive the customer ID from the verified JWT, and call the service-only cancellation RPC.
- The cancellation RPC refuses while any payment attempt may still complete. The provider adapter must first close or independently verify the payment session as not paid.
- Cancellation releases only active reservations; it does not decrement physical on-hand stock. Paid orders must enter the refund workflow instead.


## Payment expiry guard
- The reservation-expiry worker does not release inventory for orders with an `initiated`, `pending`, or `verification_required` payment attempt.
- A trusted provider adapter must query the gateway server-to-server and mark the attempt failed/expired before the expiry worker can release the reservation.
- Unknown/mismatched payment outcomes remain in reconciliation; do not auto-expire them or release inventory.
