# رشدینو — برنامه آزمون خودکار امنیت، چندفروشندگی و خرید هم‌زمان

وضعیت: سناریوها و معیار پذیرش آماده‌اند؛ هنوز دیتابیس مارکت‌پلیس ساخته نشده و هیچ تستی روی دیتابیس زنده اجرا نشده است.

## محیط و داده‌های آزمایشی
- دو حساب فروشنده مستقل: seller_a_owner و seller_b_owner.
- دو حساب مشتری: customer_a و customer_b.
- یک مدیر عملیات و یک مدیر کاتالوگ با نقش‌های مجزا.
- دو فروشگاه مستقل و حداقل یک کالای مشترک مرجع با listingهای جداگانه.
- هر listing حداقل دو variant با SKU مستقل و موجودی متفاوت.
- داده‌ها باید مصنوعی باشند؛ هیچ اطلاعات واقعی مشتری/فروشنده در تست استفاده نشود.

## ماتریس کنترل دسترسی
| عامل | منبع | عمل | نتیجه مورد انتظار |
|---|---|---|---|
| ناشناس | محصولات منتشرشده | SELECT | فقط اطلاعات عمومی |
| ناشناس | محصولات پیش‌نویس | SELECT | بدون دسترسی |
| مشتری A | سفارش مشتری B | SELECT | بدون دسترسی |
| فروشنده A | listing فروشنده B | SELECT خصوصی | بدون دسترسی؛ فقط listing عمومی فعال |
| فروشنده A | موجودی فروشنده B | SELECT/UPDATE | بدون دسترسی |
| فروشنده A | نقش admin | INSERT/UPDATE | رد شود |
| مدیر کاتالوگ | محصول | moderation | مجاز |
| مدیر مالی | موجودی | UPDATE | رد شود |
| مدیر انبار | موجودی انبار مجاز | adjustment با علت | مجاز و audit شود |
| مدیر انبار | انبار خارج از حوزه | UPDATE | رد شود |
| مشتری | قیمت/تخفیف نهایی | دست‌کاری payload | سرور قیمت معتبر را محاسبه کند |

## آزمون‌های جلوگیری از ارتقای دسترسی فروشنده
- فروشنده owner نتواند status فروشگاه خود را از pending_review به approved تغییر دهد.
- فروشنده نتواند عضویت owner یا admin role جدید برای خود بسازد.
- فروشنده نتواند listing را مستقیماً active کند یا moderation را دور بزند.
- فروشنده نتواند product moderation_status را published کند.
- فروشنده نتواند listing متعلق به فروشنده دیگر را به seller_id خودش منتقل کند.
- نقش finance نتواند قیمت، وضعیت انتشار یا موجودی را تغییر دهد.
- مدیر catalog بتواند listing را تأیید کند، اما نتواند نقش superadmin به خود بدهد.

## آزمون‌های یکپارچگی کاتالوگ
1. SKU تکراری در کل variantها رد شود.
2. seller_sku تکراری برای یک فروشنده رد شود؛ seller_sku یکسان نزد دو فروشنده متفاوت مجاز باشد.
3. قیمت صفر یا منفی رد شود.
4. قیمت مقایسه‌ای کمتر از قیمت فروش رد شود.
5. listing فروشنده pending یا suspended در کاتالوگ عمومی ظاهر نشود.
6. محصول منتشرنشده یا variant غیرفعال listing عمومی نسازد.
7. seller نتواند product moderation_status را مستقیماً published کند.
8. تغییر slug تکراری رد شود.

## آزمون‌های موجودی و هم‌زمانی
1. موجودی ۵ واحد؛ دو checkout هم‌زمان هرکدام ۴ واحد: فقط یک درخواست موفق شود.
2. دو درخواست هم‌زمان با یک idempotency key و payload برابر: یک reservation ساخته شود و هر دو پاسخ به همان نتیجه برسند.
3. یک idempotency key با payload متفاوت: IDEMPOTENCY_CONFLICT.
4. رزرو ۳ واحد از ۵: available برابر ۲ شود، on_hand همان ۵ بماند.
5. پرداخت موفق: on_hand به ۲ و reserved به صفر برسد؛ فقط یک sale movement ثبت شود.
6. callback موفق تکراری: موجودی دوباره کم نشود.
7. لغو/انقضای رزرو: reserved آزاد شود و on_hand تغییر نکند.
8. دو فروشنده با variant مرجع یکسان: موجودی مستقل و غیرقابل‌تداخل داشته باشند.
9. quantity صفر، منفی، اعشاری یا خارج از محدوده رد شود.
10. انتقال انبار: مجموع موجودی کل ثابت بماند و دو حرکت متوازن ثبت شود.

## آزمون سبد چندفروشنده‌ای
- quote قیمت را از دیتابیس بگیرد؛ قیمت ارسالی مرورگر را نادیده بگیرد.
- تغییر قیمت بعد از quote موجب refresh/QUOTE_EXPIRED یا محاسبه مجدد شفاف شود.
- checkout نسخه اول all-or-nothing باشد: شکست رزرو هر قلم، تمام رزروهای همان تلاش را rollback کند.
- سفارش اصلی به seller orders تفکیک شود؛ هر قلم فقط یک seller_id داشته باشد.
- مجموع مبلغ اقلام، تخفیف، ارسال و مبلغ نهایی در سرور محاسبه و با order snapshot ذخیره شود.
- تخفیف نامعتبر، منقضی، محدود به فروشنده دیگر یا بیش از سقف مجاز رد شود.

## آزمون‌های امنیتی و regression سایت آموزشی
- تمام تست‌های فعلی profiles, courses, enrollments, lessons, orders, lesson_progress, media_assets, chapters, support_tickets و content_pages حفظ شوند.
- نقش student و admin فعلی بدون تغییر باقی بماند.
- کاربر غیرعضو دوره نتواند فایل خصوصی course-media را دریافت کند؛ عضو مجاز و مدیر طبق policy فعلی رفتار درست داشته باشند.
- توابع is_admin() و admin_list_students() فقط از مسیرهای مجاز قابل اجرا باشند؛ قبل از تغییر grantها تست regression لازم است.
- هیچ جدول آموزشی یا داده موجود در اجرای migration مارکت‌پلیس حذف، truncate یا بازنویسی نشود.

## معیار قبولی انتشار
- همه تست‌های مثبت و منفی پاس شوند.
- تست هم‌زمانی حداقل ۵۰ بار تکرار شود و oversell صفر باشد.
- تست دو فروشنده ثابت کند هیچ داده خصوصی cross-tenant افشا نمی‌شود.
- تست regression آموزشی بدون افت دسترسی مجاز پاس شود.
- log و پاسخ API فاقد service_role، token، اطلاعات هویتی و داده پرداخت حساس باشند.
- نتیجه تست‌ها، نسخه migration، commit و محیط اجرا ثبت شود.

## محدودیت اجرا
این سند فقط برنامه آزمون است. اجرای واقعی نیازمند جداول، RPCها، داده مصنوعی، محیط تست امن و تأیید مالک است. هیچ تستی با داده واقعی یا روی سایت زنده بدون تأیید انجام نشود.

## آزمون‌های تکمیلی بسته انبار و عملیات
11. رسید ورود با مقدار مثبت، انبار فعال و مرجع معتبر ثبت شود؛ مقدار صفر/منفی یا مرجع خالی رد شود.
12. مرجوعی ابتدا به unavailable/قرنطینه اضافه شود و available افزایش پیدا نکند.
13. restock فقط پس از تأیید کنترل کیفیت، unavailable را کاهش و موجودی قابل فروش را افزایش دهد.
14. adjustment بدون reason یا با actor فاقد مجوز انبار رد شود.
15. adjustment کاهشی بیشتر از available رد شود؛ تغییر حساس بدون تأیید دوم رد شود.
16. transfer dispatch موجودی مبدأ را کاهش دهد و تا زمان receive در وضعیت in_transit بماند.
17. transfer receive فقط برای انتقال dispatch‌شده مجاز باشد؛ تکرار receive با همان کلید دوباره موجودی مقصد را افزایش ندهد.
18. دو حرکت transfer_out و transfer_in با transfer reference مشترک و مقدار برابر ثبت شوند.
19. customer نتواند مستقیماً جدول balance، reservation یا movement را بخواند.
20. seller inventory فقط balanceهای seller خودش و warehouseهای مجاز را از API امن دریافت کند.
21. finance نتواند receive، adjust، reserve، release یا transfer اجرا کند.
22. release روی reservation committed یا released تغییری ایجاد نکند.
23. expire job فقط reservationهای active و منقضی را در batch محدود آزاد کند.
24. ثبت هر movement باید actor، زمان، علت، مرجع و idempotency key (در عملیات مربوط) داشته باشد.
25. جمع on_hand، reserved و unavailable پس از هر عملیات با قیود DB سازگار بماند.


## آزمون‌های سفارش، پرداخت، ارسال و مرجوعی
26. سفارش اصلی با دو seller order برای دو فروشنده ساخته شود و هر فروشنده فقط سفارش فرعی خود را بخواند.
27. تغییر مبلغ، seller_id، customer_id یا quantity در payload مرورگر نادیده گرفته یا رد شود؛ سرور snapshot را محاسبه کند.
28. checkout چندقلمی در صورت کمبود موجودی یک قلم، هیچ order/reservation ناقصی باقی نگذارد.
29. کلید idempotency برابر با payload برابر یک سفارش بسازد؛ همان کلید با payload متفاوت conflict بدهد.
30. redirect موفق بدون callback معتبر وضعیت paid ایجاد نکند.
31. callback با مبلغ، currency، provider reference یا order نامعتبر رد شود.
32. callback تکراری یا out-of-order باعث commit دوباره موجودی نشود.
33. seller A نتواند سفارش یا shipment فروشنده B را بخواند یا تغییر دهد.
34. shipment فقط از state transition مجاز عبور کند و هر تغییر event ثبت کند.
35. مرجوعی با quantity بیشتر از مقدار خریداری‌شده منهای مرجوعی پذیرفته‌شده رد شود.
36. کالای مرجوعی تا inspection و تصمیم resellable به available افزوده نشود.
37. refund تکراری یا بیش از مبلغ captureشده باقی‌مانده رد شود.
38. refund موفق بدون restock خودکار انجام‌پذیر باشد؛ این دو جریان مستقل‌اند.
39. مغایرت مبلغ درگاه و مبلغ داخلی به صف reconciliation برود و پرداخت خودکار انجام نشود.
40. دسترسی مستقیم anon/authenticated به جداول مالی و audit در baseline fail-closed باشد.

## کنترل یکپارچگی ارجاع‌های سفارش و فروشنده (افزوده‌شده 2026-12-30)
- ساخت order_item با seller_order_id متعلق به order دیگری باید با FK مرکب رد شود.
- ساخت order_item با seller_id متفاوت از seller_order باید رد شود.
- ساخت order_item با listing_id متعلق به فروشنده دیگر باید رد شود.
- ساخت order_item با variant_id متفاوت از variant ثبت‌شده در listing باید رد شود.
- درج معتبر با تطابق هم‌زمان order_id، seller_id، seller_order_id، listing_id و variant_id باید پذیرفته شود.
- آزمون‌ها باید روی دیتابیس تست مجزا اجرا شوند؛ تا قبل از ایجاد محیط تست و تصویب migration، هیچ‌کدام روی پروژه زنده اجرا نشوند.


## آزمون‌های RPC رزرو اتمیک سبد (2026-12-30)
1. سبد با چند listing از یک فروشنده و چند فروشنده، یک order اصلی و seller orderهای صحیح بسازد.
2. کمبود موجودی حتی در یک قلم، کل transaction را rollback کند؛ هیچ order، item، reservation یا movement باقی نماند.
3. تخصیص یک قلم بین چند انبار فعال، مجموع quantity دقیق و بدون اضافه/کسری بسازد.
4. انبار inactive در تخصیص موجودی لحاظ نشود.
5. retry با همان customer و idempotency key، همان order را برگرداند و رزرو جدید نسازد.
6. idempotency key کوتاه، بلند یا خالی رد شود؛ کلید یکسان برای customer متفاوت با قید یکتا تعارض امن بدهد.
7. listing غیرفعال، seller تأییدنشده، product منتشرنشده یا variant غیرفعال رد شود.
8. تغییر هم‌زمان قیمت/وضعیت listing با checkout با قفل ردیفی serialize شود؛ قیمت snapshot از دیتابیس باشد.
9. دو checkout هم‌زمان برای آخرین موجودی، oversell نداشته باشند.
10. شکست تزریقی بعد از درج order یا اولین reservation کل transaction را rollback کند.
11. اجرای مستقیم RPC توسط anon/authenticated رد شود؛ فقط مسیر مورد اعتماد service_role مجاز باشد.
12. Edge Function باید customer_id را از JWT معتبر استخراج کند؛ customer_id ارسالی در body پذیرفته نشود.
13. shipping snapshot خالی/غیرآبجکت و TTL خارج از محدوده رد شود.
14. مقادیر ریالی از حد مجاز یا ضرب quantity × price با overflow رد شوند.
15. مجموع order subtotal با جمع line_totalها برابر باشد و shipping/discount فقط طبق سیاست مصوب محاسبه شود.
16. balance-row provisioning هم‌زمان با checkout ممنوع یا با همان قفل listing هماهنگ شود تا phantom stock وارد تخصیص نشود.
17. همه تست‌ها روی PostgreSQL ایزوله اجرا و نتیجه concurrency با تعداد تکرار و نسخه commit ثبت شود؛ این تست‌ها هنوز اجرا نشده‌اند.


## آزمون‌های آزادسازی رزرو و قطعی‌کردن فروش پس از پرداخت (2026-12-30)
1. expire فقط سفارش pending_payment با expires_at گذشته را پردازش کند؛ سفارش آینده یا paid دست‌نخورده بماند.
2. انقضای یک سفارش تمام reservationهای active همان سفارش را آزاد کند؛ reserved دقیقاً به اندازه quantity کم شود و on_hand ثابت بماند.
3. اجرای دوباره expire هیچ movement یا کاهش reserved تکراری نسازد.
4. دو اجرای هم‌زمان expire روی یک سفارش به‌کمک قفل سفارش و SKIP LOCKED دوباره‌کاری نکنند.
5. callback پرداخت و expire هم‌زمان روی یک order با قفل order serialize شوند؛ فقط یکی برنده شود.
6. پرداخت پس از انقضای سفارش رد شود و موجودی مصرف نکند.
7. پرداخت معتبر با مبلغ برابر order.total_irr تمام reservationهای active را commit کند؛ on_hand و reserved هر دو به‌اندازه رزرو کاهش یابند.
8. callback معتبر تکراری با همان provider reference پاسخ idempotent بدهد و sale movement دوم نسازد.
9. مبلغ یا provider reference متفاوت، وضعیت verification_required و رویداد needs_review ثبت کند؛ هیچ موجودی commit نشود.
10. payment attempt متعلق به order دیگر یا وضعیت نهایی نامعتبر رد شود.
11. شکست تزریقی هنگام commit یکی از reservationها کل تغییرات balance، reservation، payment و order را rollback کند.
12. آزمون‌ها ثابت کنند anon/authenticated امکان اجرای مستقیم هیچ‌یک از RPCهای privileged را ندارند.
13. قبل از فراخوانی commit، adapter اختصاصی درگاه باید امضا/توکن، merchant reference، مبلغ، currency و وضعیت نهایی را server-to-server تأیید کند.
14. تا زمانی که درگاه مشخص و adapter واقعی پیاده نشده، هیچ callback یا پرداختی نباید به این RPC برسد.


## Customer-scoped checkout idempotency and cancellation (2026-12-30)
- Checkout idempotency is scoped by the pair `(customer_id, idempotency_key)`; two different customers may safely use the same client-generated key without colliding or receiving one another's order response.
- Added `marketplace_cancel_pending_order(order_id, customer_id, reason)` as a service-role-only proposal RPC.
- Negative tests: customer ownership mismatch; cancellation of paid/non-pending orders; cancellation while a payment attempt remains initiated/pending/verification_required.
- Positive tests: release active reservations exactly once; preserve on_hand; write one idempotent release movement per reservation; mark parent and pending seller orders cancelled; repeat cancellation is an idempotent replay.
- Concurrency tests: cancellation racing with payment commit; cancellation racing with expiry; inject a failure mid-release and verify full transaction rollback.
- The Edge Function must derive customer_id from the verified JWT. It must not accept a customer ID from the request body.
- All tests remain planned, not executed; no database proposal has been applied.


## Additional regression cases — 2026-12-30
- Checkout rejects a NULL reservation TTL rather than creating a pending order with a NULL expiry.
- Two different customers may use the same idempotency key; same-customer retries return only that customer's original order.
- Expiry, verified-payment commit, checkout and cancellation acquire affected inventory balance rows in deterministic balance-ID order after the parent order/reservation locks.
- A duplicate callback for an already-paid order returns an idempotent replay and cannot downgrade the verified payment attempt, even if a later duplicate carries altered amount data.
- A changed provider reference on a previously verified attempt is rejected; provider reference is trimmed, bounded and rejects control characters.
- Expiry/cancellation/commit race tests must verify no deadlock, double release, double sale or oversell under concurrent workers.
- These are authored regression tests; they have not been executed because a PostgreSQL/Deno test runtime is unavailable in this environment.


## Payment reconciliation versus reservation expiry
- The expiry worker must skip an order while any payment attempt is `initiated`, `pending`, or `verification_required`.
- It must not automatically convert `verification_required` to `expired`; that state requires provider reconciliation/manual review.
- Only after a trusted provider adapter has independently confirmed no capture and marked the attempt `failed` or `expired` may the expiry worker release inventory.
- Regression: gateway pending/unknown/verification_required attempts keep reservations intact; confirmed failed/expired attempts allow expiry; late success cannot silently consume released stock and must enter reconciliation/refund review.


## Payment gateway adapter acceptance gate
- Provider adapter must verify signed callbacks and independently query provider state before calling the payment commit RPC.
- Wrong merchant/order/amount/currency, invalid signature, duplicate reference, non-final state and forged browser redirect must be rejected.
- Timeout/unknown outcome preserves reservations; only confirmed non-payment may mark an attempt failed/expired and permit reservation expiry.
- Late success after order expiry/cancellation must enter reconciliation/refund review and must not silently consume stock.
- These are acceptance requirements only; no provider integration or live payment test exists.


## Existing educational database performance proposals — 2026-12-30
- Added `supabase/proposals/20261230_legacy_fk_indexes_v1.sql` for six confirmed unindexed foreign keys: enrollments.course_id; lessons(chapter_id,course_id); lessons.course_id; media_assets.created_by; orders.course_id; orders.student_id.
- Added `supabase/proposals/20261230_legacy_rls_initplan_optimization_v1.sql` to wrap auth.uid() in scalar SELECTs for the three exact advisor findings: profiles own-profile SELECT, support-ticket INSERT, and student media SELECT.
- RLS acceptance requires identical anonymous, non-enrolled, enrolled, admin, profile-owner and ticket-submission behavior. Existing admin policies remain separate; no policy is dropped or merged.
- No index, policy, or database object was changed in the live project. Both SQL files are unexecuted proposals.


## آزمون‌های کامل‌تر عملیات موجودی (2026-12-30)
### اصلاح و دریافت موجودی
- فقط seller owner/manager/inventory یا marketplace warehouse/operations/superadmin بتواند موجودی listing مجاز را تغییر دهد.
- catalog/orders-only، seller دیگر، کاربر ناشناس و عضو غیرفعال رد شوند.
- مقدار on_hand پس از adjustment هرگز از reserved + unavailable کمتر نشود.
- reason اجباری، delta صفر و movement type ناشناخته رد شوند.
- retry دقیق با idempotency key همان movement را برگرداند؛ payload متفاوت با همان key رد شود.
- شکست audit insert کل تغییر موجودی و movement را rollback کند.
### انتقال بین انبارها
- انتقال فقط بین دو انبار فعال و متعلق به همان seller یا انبار عمومی مجاز انجام شود.
- انتقال بین دو seller یا به انبار seller دیگر رد شود.
- موجودی قابل فروش مبدأ (on_hand-reserved-unavailable) کف انتقال باشد.
- نبود هر یک از balanceها، نبود listing تأییدشده یا انبار غیرفعال کل عملیات را بدون تغییر رد کند.
- دو balance با ترتیب ثابت قفل شوند؛ انتقال‌های متقاطع هم‌زمان deadlock یا موجودی منفی ایجاد نکنند.
- دقیقاً یک transfer_out و یک transfer_in با reference مشترک ثبت شود؛ audit و هر دو balance در یک transaction باشند.
- retry دقیق جفت movement قبلی را برگرداند؛ استفاده مجدد از key با payload متفاوت رد شود.
### خواندن موجودی
- endpoint عمومی فقط listing منتشرشده/فعال فروشنده تأییدشده را نشان دهد؛ انبار، reservation، سفارش و customer ID افشا نشود.
- ورودی بیش از 200 listing رد شود؛ duplicate IDها یک ردیف خروجی بسازند.
- مجموع موجودی قابل فروش از همه انبارها محاسبه شود؛ reserved و unavailable از آن کسر شوند.
- گزارش داخلی فقط برای owner/manager/inventory و warehouse/operations/superadmin باشد؛ catalog-only و orders-only رد شوند.
- pagination خارج از حد رد شود و نسخه balance برای تشخیص به‌روزرسانی هم‌زمان برگردد.
- هیچ‌یک از تست‌ها تا اجرای کنترل‌شده در PostgreSQL ایزوله، اجراشده تلقی نشود.

- در RPC اصلاح موجودی، receive/restock با delta منفی و damage با delta مثبت رد شود؛ adjustment تنها نوعی است که می‌تواند در هر دو جهت تغییر کند.


## آزمون‌های رسانه محصول و مدارک فروشنده (2026-12-30)
- bucket مدارک فروشنده برای anon و سایر فروشندگان کاملاً غیرقابل‌خواندن باشد؛ فقط operations/superadmin دسترسی بازبینی داشته باشند.
- seller owner فقط بتواند فایل را در پوشه seller UUID خودش بارگذاری کند؛ تلاش برای مسیر seller دیگر رد شود.
- تصاویر محصول تا قبل از moderation_status=approved و published بودن محصول و وجود listing عمومی، برای anon قابل دریافت نباشند.
- پس از رد moderation یا غیرفعال/خصوصی‌شدن همه listingها، دسترسی عمومی به تصویر قطع شود؛ signed URLهای قبلی فقط تا پایان TTL معتبرند و TTL باید محدود باشد.
- MIME، سقف حجم، مسیر فایل، اتصال product/variant/seller و orphan cleanup تست شوند.
- bucketها و policyهای قدیمی محتوای آموزشی بدون تغییر باقی بمانند.
