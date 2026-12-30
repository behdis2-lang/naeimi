# رشدینو — ممیزی فقط‌خواندنی Supabase پیش از افزودن مارکت‌پلیس

تاریخ بررسی: 2026-12-25
پروژه: zowmefbbhowjyozynpay
وضعیت پروژه هنگام بررسی: ACTIVE_HEALTHY
محدوده: فقط خواندن schema، policyها، functionها، bucketها، migration history و گزارش lint.
هیچ SQL تغییردهنده، migration، deploy یا هزینه‌ای اجرا نشده است.

## 1) خلاصه وضعیت واقعی

- پروژه Supabase اکنون ACTIVE_HEALTHY است.
- در schema عمومی 10 جدول موجود مشاهده شد: profiles، courses، enrollments، lessons، orders، lesson_progress، media_assets، chapters، support_tickets، content_pages.
- هر 10 جدول RLS فعال دارند.
- شمارش مستقیم فقط‌خواندنی در دیتابیس: profiles=3، courses=1، support_tickets=2؛ enrollments، lessons، orders و media_assets هرکدام صفر. این یعنی داده آموزشی/پروفایل واقعی وجود دارد و حفاظت از آن الزامی است.
- فهرست migrationهای ثبت‌شده خالی است.
- هیچ Edge Function در پروژه فهرست نشد.
- تنها bucket موجود در Storage: course-media؛ خصوصی، حداکثر حجم 50 MiB، انواع مجاز شامل تصویر، صوت و ویدئو.
- هیچ جدول مارکت‌پلیسی در schema فعلی وجود ندارد.
- پس از بازیابی، هنوز هیچ جدول یا رکوردی تغییر نکرده است.

## 2) ساختار موجود و اصل حفاظت

ساختار فعلی برای پلتفرم آموزشی است:
- profiles: پروفایل و نقش محدود student/admin.
- courses، chapters، lessons: محتوای آموزشی.
- enrollments، lesson_progress: ثبت‌نام و پیشرفت دانشجو.
- orders: پرداخت/سفارش دوره آموزشی.
- media_assets: فایل‌های آموزشی و محتوایی.
- support_tickets: تیکت پشتیبانی.
- content_pages: صفحات محتوایی.

قانون توسعه رشدینو: جداول فوق حذف، تغییر معنا یا بازاستفاده برای فروشگاه نشوند. مدل مارکت‌پلیس باید به‌صورت دامنه جدا و با پیشوند/نام‌گذاری روشن ایجاد شود؛ اتصال حساب کاربری در صورت نیاز با FK و سیاست‌های مجزا انجام شود.

## 3) یافته‌های امنیتی قابل اقدام

### SEC-01 — دسترسی EXECUTE عمومی به public.is_admin()
شدت: هشدار lint
- تابع public.is_admin() از نوع SECURITY DEFINER است.
- مجوز EXECUTE برای anon و authenticated وجود دارد.
- تابع فقط وجود پروفایل با auth.uid() و role='admin' را بررسی می‌کند؛ برای درخواست anon، auth.uid() تهی است و نتیجه عادی false خواهد بود.
- بنابراین این یافته به‌تنهایی اثبات افشای داده مدیریتی نیست؛ اما expose شدن تابع حساس در API عمومی غیرضروری است و باید مجوزها محدود شوند.
- مرجع: https://supabase.com/docs/guides/database/database-linter?lint=0028_anon_security_definer_function_executable

### SEC-02 — تابع admin_list_students() برای authenticated قابل اجراست
شدت: هشدار lint
- تابع SECURITY DEFINER است و EXECUTE برای authenticated دارد.
- بدنه تابع علاوه بر auth.uid()، نقش caller را از public.profiles.role='admin' بررسی می‌کند؛ پس منطق فعلی محدودیت مدیر دارد.
- با این حال خروجی شامل ایمیل و اطلاعات ثبت‌نام/پیشرفت دانشجویان است؛ سطح دسترسی باید به نقش موردنیاز محدود و آزمون منفی شود.
- مرجع: https://supabase.com/docs/guides/database/database-linter?lint=0029_authenticated_security_definer_function_executable

### SEC-03 — نیاز به آزمون مؤثر Storage و RLS (نه اثبات نشت قطعی)
شدت: بازبینی امنیتی؛ یافته قطعیِ افشای premium هنوز اثبات نشده است
- policy با نام "Users read permitted media asset files" روی storage.objects برای authenticated تعریف شده و در شرط خودش فقط bucket/path و is_published=true را بررسی می‌کند.
- اما شرط EXISTS از جدول public.media_assets خوانده می‌شود و این جدول خودش RLS فعال دارد؛ policy "Students view allowed media assets" برای course/lesson، access_level و enrollment را بررسی می‌کند.
- بنابراین تحلیل policy مربوط به storage.objects به‌تنهایی کافی نیست که نتیجه بگیریم فایل premium افشا می‌شود؛ باید رفتار مؤثر زیر هویت‌های واقعی و با تست Storage API بررسی شود.
- policy "Enrolled students can read course media" مسیرهای ثبت‌نشده در media_assets را پوشش می‌دهد و policy صفحه‌های عمومی نیز مسیر جداگانه دارد.
- پیش‌نویس SQL قبلی برای جایگزینی این policy بر اساس فرض‌های نادرست درباره ستون‌ها/روابط media_assets بود و نباید اجرا شود؛ نسخه superseded به‌صورت comment-only نگهداری شده است.
- پیش از افزودن رسانه فروشگاه، باید bucket مستقل برای تصاویر عمومی کالا و bucket خصوصی برای اسناد فروشندگان/سفارش‌ها طراحی و با تست نقش‌ها بررسی شود.
- مرجع راهنما: https://supabase.com/docs/guides/storage/security/access-control

### SEC-04 — محافظت در برابر رمزهای افشاشده غیرفعال است
شدت: هشدار lint
- Auth password leaked protection غیرفعال گزارش شده است.
- فعال‌سازی آن نیازمند بررسی گزینه‌های در دسترس پروژه و اثر احتمالی بر تجربه ورود است.
- مرجع: https://supabase.com/docs/guides/auth/password-security#password-strength-and-leaked-password-protection

### SEC-05 — تیکت پشتیبانی: ارسال عمومی مجاز، خواندن کاربر عادی تعریف نشده
شدت: بازبینی طراحی
- policy درج تیکت برای anon و authenticated وجود دارد.
- policy مدیریتی ALL وجود دارد.
- policy SELECT اختصاصی برای کاربر عادی در pg_policies مشاهده نشد؛ بنابراین کاربر احتمالاً تیکت خود را از طریق RLS مستقیماً نمی‌تواند بخواند، مگر مسیر سروری دیگری وجود داشته باشد.
- برای رشدینو باید مدل customer_id، seller scope، پیام‌های تیکت و مجوز خواندن/پاسخ جداگانه طراحی شود؛ جدول قدیمی را بی‌بررسی تغییر ندهیم.

### SEC-06 — چند policy permissive برای برخی عملیات وجود دارد
شدت: هشدار lint / نیازمند ارزیابی
- روی orders، profiles و support_tickets چند policy permissive برای یک action گزارش شده است.
- در RLS، policyهای permissive با OR ترکیب می‌شوند؛ باید هر policy در کنار بقیه تحلیل شود، نه جداگانه.
- تا پیش از تغییر، رفتار فعلی با تست‌های نقش anon/authenticated/admin ثبت شود.

## 4) یافته‌های عملکردی
- شش foreign key بدون index پوشاننده گزارش شده‌اند: enrollments.course_id، lessons.chapter_id/course_id، media_assets.created_by، orders.course_id/student_id.
- یازده index به‌عنوان unused گزارش شده‌اند؛ در پروژه کم‌ترافیک/تازه، unused بودن دلیل کافی برای حذف نیست.
- هیچ indexی در این مرحله حذف یا ایجاد نمی‌شود.
- پس از راه‌اندازی واقعی و جمع‌آوری آمار کافی، indexها بر اساس query plan و workload بازبینی شوند.

## 5) وضعیت migration و انتشار
- list_migrations خروجی خالی داد؛ تاریخچه migration ثبت‌شده‌ای از ابزار دریافت نشد.
- قبل از افزودن هر migration، باید baseline واقعی schema موجود از مخزن/داشبورد یا dump امن بازسازی و با وضعیت دیتابیس تطبیق داده شود.
- ایجاد migration فروشگاهی بدون baseline می‌تواند خطر drift و اجرای دوباره DDL را ایجاد کند.
- Edge Functions فهرست‌شده: صفر؛ عملیات حساس مارکت‌پلیس هنوز backend server-side ندارد.
- هیچ deploy انجام نشده است.

## 6) برنامه اصلاح و ترتیب امن

1. تهیه baseline و نسخه پشتیبان/روش بازیابی قابل اتکا؛ فقط پس از بررسی امکان در پلن فعلی.
2. ثبت تست‌های رفتاری RLS فعلی سایت آموزشی.
3. بازبینی و محدودسازی EXECUTE تابع is_admin() با حفظ کارکرد policyها.
4. بررسی دسترسی admin_list_students() و محدودسازی سطح اجرا به نقش لازم.
5. اصلاح policy Storage با تفکیک public/free، enrolled/premium و private seller media؛ تست anon، authenticated غیرعضو، عضو دوره و مدیر.
6. بررسی سیاست‌های support_tickets و مسیر خواندن امن تیکت خود.
7. بررسی تنظیم leaked password protection.
8. ثبت migration baseline و سپس افزودن جداول مارکت‌پلیس در migrationهای کوچک و مجزا.
9. آزمون RLS چندفروشنده‌ای، مشتری و نقش‌های مدیریتی پیش از فعال‌سازی.

## 7) تصمیم‌های اجرا نشده
این ممیزی هیچ‌یک از یافته‌ها را اصلاح نکرده است. به‌دلیل اثر احتمالی بر سایت آموزشی و حساسیت امنیتی، هیچ policy، function، auth setting، index یا schema تغییر داده نشده است. برای اجرای تغییرات روی دیتابیس، تأیید جداگانه مالک لازم است. تمام بررسی‌های فوق read-only بوده‌اند و هیچ هزینه یا ارتقایی انجام نشده است.


## Live project recheck — 2026-12-30
- Exact live row counts: `profiles=3`, `courses=1`, `content_pages=11`, `support_tickets=2`; `enrollments=0`, `lessons=0`, `orders=0`, `lesson_progress=0`, `media_assets=0`, `chapters=0`.
- Live `public` schema contains no marketplace-prefixed tables or functions. The marketplace proposal set has not been applied.
- No Edge Function is deployed.
- Existing educational `orders`, `profiles`, and content remain untouched. `profiles.role` still allows only student/admin.
- Current issue scan: leaked-password protection disabled; `is_admin()` and `admin_list_students()` flagged because authenticated can execute SECURITY DEFINER functions; three auth-initplan performance findings; 13 multiple-permissive-policy findings; six unindexed foreign keys.
- Important interpretation: `is_admin()` is used by existing RLS policies, so removing authenticated EXECUTE without replacing the policy design would break authorization. `admin_list_students()` contains its own caller-role check. Do not treat either warning as an automatic instruction to revoke permissions.
- This was a read-only audit; no remediation or data change was performed.
