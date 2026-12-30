# رشدینو — ماتریس آزمون امنیتی RLS و Storage

تاریخ مبنا: 2026-12-25
محیط فعلی: Supabase Free / پروژه ACTIVE_HEALTHY
این سند برنامه آزمون است؛ هیچ تستی با جعل هویت یا تغییر داده در دیتابیس تولیدی اجرا نشده است.

## 1) داده‌های فعلی تأییدشده
شمارش مستقیم read-only:
- profiles: 3
- courses: 1
- support_tickets: 2
- enrollments، lessons، orders، media_assets: هرکدام 0

این دیتابیس خالی نیست. همه تست‌های آینده باید در staging یا با fixtureهای آزمایشی ایزوله اجرا شوند.

## 2) ماتریس نقش‌ها
| نقش آزمایشی | هدف |
|---|---|
| anon | بازدیدکننده بدون ورود |
| customer A | مشتری/دانشجوی مجاز |
| customer B | کاربر واردشده بدون enrollment |
| seller A | عضو فروشگاه A |
| seller B | عضو فروشگاه B |
| support | پشتیبانی |
| finance | مالی |
| admin | مدیر سامانه |

برای تست فعلی آموزشی، seller و finance هنوز نقش/جدول واقعی ندارند و فقط در تست‌های آتی مارکت‌پلیس استفاده می‌شوند.

## 3) تست‌های فعلی آموزشی

### profiles
- anon: هیچ پروفایلی نبیند.
- customer A: فقط پروفایل خودش را بخواند.
- customer A: نتواند پروفایل customer B را بخواند یا تغییر دهد.
- admin: مطابق سیاست مدیریتی بتواند پروفایل‌ها را بخواند.

### courses / chapters / lessons
- anon: فقط courseهای published و صفحه‌های عمومی مجاز را ببیند.
- customer B بدون enrollment: نباید chapter/lesson پولی را ببیند.
- customer A با enrollment معتبر: فقط محتوای منتشرشده همان دوره را ببیند.
- admin: دسترسی مدیریتی حفظ شود.

### enrollments / lesson_progress
- customer A: فقط enrollment و progress خودش را بخواند.
- customer A: نتواند student_id را به کاربر دیگر تغییر دهد.
- customer B: نتواند progress مربوط به درس/دوره‌ای که مجاز نیست ایجاد کند.
- admin: دسترسی لازم حفظ شود.
- آزمون جداگانه برای UPDATE و DELETE progress انجام شود؛ به‌خصوص اطمینان از اینکه کاربر نمی‌تواند شناسه lesson/student را دستکاری کند.

### orders آموزشی
- مشتری فقط سفارش‌های student_id خودش را بخواند.
- مشتری نتواند مبلغ، وضعیت پرداخت یا payment_reference را با دسترسی مستقیم تغییر دهد.
- admin مطابق نقش دسترسی داشته باشد.

### support_tickets
- anon می‌تواند فقط تیکت عمومی با user_id تهی ایجاد کند.
- کاربر واردشده فقط با user_id برابر auth.uid() تیکت بسازد.
- کاربر عادی نباید تیکت دیگران را بخواند یا به admin_reply/status دسترسی نوشتن داشته باشد.
- بررسی شود کاربر عادی راه امنی برای مشاهده تیکت خودش دارد یا خیر؛ در policyهای فعلی SELECT مخصوص صاحب تیکت دیده نشد.
- admin می‌تواند تیکت‌ها را مدیریت کند.

## 4) تست مؤثر Storage
فقط بررسی pg_policies کافی نیست؛ باید درخواست واقعی Storage API با توکن هر نقش انجام شود.

| مورد | anon | authenticated غیرعضو | enrolled | admin |
|---|---|---|---|---|
| فایل premium دوره | رد | رد | مجاز، اگر منتشرشده | مجاز |
| فایل free دوره | طبق سیاست فعلی و تصمیم محصول | مجاز، اگر منتشرشده و دوره عمومی | مجاز | مجاز |
| فایل free صفحه منتشرشده | مجاز | مجاز | مجاز | مجاز |
| فایل صفحه پیش‌نویس | رد | رد | رد | طبق سیاست مدیریتی |
| فایل خارج از media_assets | رد، مگر policy مشخص | رد، مگر policy مشخص | فقط طبق enrollment و مسیر معتبر | مجاز |

شرط کلیدی: چون policy Storage از media_assets می‌خواند و آن جدول RLS دارد، باید رفتار مؤثر و نتیجه واقعی API آزمایش شود؛ صرفاً از روی متن policy نباید نشت premium را قطعی اعلام کرد.

## 5) آزمون‌های آینده مارکت‌پلیس
- seller A نتواند listing، SKU، balance، order یا مشتری seller B را بخواند/تغییر دهد.
- seller A نتواند seller_id را در payload به seller B تغییر دهد.
- مشتری A نتواند سفارش مشتری B را بخواند.
- نقش support به اطلاعات پرداخت/حساب تسویه دسترسی نداشته باشد.
- finance نتواند محصول یا موجودی را تغییر دهد.
- warehouse فقط عملیات انبار مجاز را انجام دهد.
- superadmin role فقط از مسیر امن مدیریتی تخصیص یابد، نه user-editable metadata.
- رزرو هم‌زمان آخرین واحد کالا فقط به یک سفارش موفق منجر شود.
- callback پرداخت تکراری، سفارش/کسر موجودی/ledger تکراری نسازد.

## 6) معیار قبولی
- تست منفی cross-user و cross-seller همگی fail closed باشند.
- تمام عملیات مالی/موجودی از سمت سرور و تراکنشی انجام شوند.
- تست‌های Storage برای همه نقش‌ها نتیجه مستند و قابل تکرار داشته باشند.
- داده آموزشی فعلی و رفتار ورود/دوره/پیشرفت بدون regression باقی بماند.

## 7) اجرای تست
این ماتریس باید ابتدا در محیط آزمایشی/fixture اجرا شود. هیچ fixture، کاربر آزمایشی، bucket یا policy جدیدی در پروژه فعلی ایجاد نشده است.


## Verified live project state — 2026-12-30
- Marketplace-prefixed tables and SQL functions are absent from the live public schema; the planned marketplace schema has not been applied.
- No Edge Functions are deployed.
- Existing course/site data counts were checked directly: 3 profiles, 1 course, 11 content pages, 2 support tickets; the remaining listed educational tables currently contain 0 rows.
- `is_admin()` is used by multiple existing RLS policies. A direct revoke would break the existing educational authorization path; preserve it unless a tested replacement is supplied.
- `admin_list_students()` includes an internal admin-role predicate, but the security advisor still flags authenticated EXECUTE on SECURITY DEFINER. Keep this under review and test admin/non-admin behavior before changing grants.
- No fixtures or policy edits were made in production as part of this audit.
