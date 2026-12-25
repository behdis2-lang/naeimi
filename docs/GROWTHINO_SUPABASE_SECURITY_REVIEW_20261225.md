# رشدینو — گزارش بازبینی فنی و امنیتی به‌روزشده

تاریخ بررسی: 2026-12-25
پروژه Supabase: zowmefbbhowjyozynpay
شاخه کد: growthino-marketplace-foundation
نوع عملیات: فقط خواندنی؛ هیچ تغییر دیتابیسی اجرا نشده است.

## وضعیت سرویس
- Supabase status: ACTIVE_HEALTHY
- PostgreSQL: 17.11.0.019
- منطقه: ap-southeast-2
- Edge Functions: هیچ تابعی ثبت نشده است.
- Supabase migration listing: آرایه migrations خالی برگشت.
- این نتیجه اثبات نمی‌کند که migrationهای تاریخی هرگز اجرا نشده‌اند؛ فقط تاریخچه قابل اتکایی از ابزار فعلی دریافت نشد.

## جداول موجود و داده‌های فعلی
۱۰ جدول public مشاهده شد: profiles, courses, enrollments, lessons, orders, lesson_progress, media_assets, chapters, support_tickets, content_pages.
همه ۱۰ جدول RLS فعال دارند.
شمارش قبلی مستقیم (2026-12-25): profiles=3، courses=1، support_tickets=2؛ enrollments, lessons, orders, media_assets صفر. برای سایر جداول شمارش مستقیم تازه در این نوبت انجام نشد.
هیچ جدول آموزشی، پروفایل، سفارش یا داده‌ای تغییر نکرد.

## هشدارهای Security Advisor / Database Linter
### دسترسی اجرای توابع SECURITY DEFINER
1. public.is_admin() برای anon و authenticated قابل اجرا گزارش شده است.
2. public.admin_list_students() برای authenticated قابل اجرا گزارش شده است.
این هشدارها نیازمند بررسی بدنه تابع، کاربرد در policyها و تست نقش‌ها هستند. revoke کورکورانه ممکن است ورود مدیر یا صفحات فعلی را مختل کند. ابتدا باید وابستگی‌ها و رفتار واقعی آزموده شوند.

### تنظیم Auth
- leaked password protection غیرفعال گزارش شده است. فعال‌سازی باید از تنظیمات Auth انجام شود و پیش از هر تغییر، سازگاری و اثر آن بررسی شود.

### کارایی RLS
- سه policy روی media_assets، profiles و support_tickets فراخوانی auth را در هر ردیف دوباره ارزیابی می‌کنند. پیشنهاد بهینه‌سازی (select auth.uid()) است؛ این تغییر باید با آزمون دسترسی و مقایسه policyها انجام شود.

### سیاست‌های permissive متعدد
- ۱۳ مورد برای SELECT/INSERT/UPDATE/DELETE در چند جدول آموزشی گزارش شده‌اند. این موارد الزاماً آسیب‌پذیری نیستند؛ چون سیاست‌های permissive با OR ترکیب می‌شوند، باید مجموع دسترسی حاصل از همه policyها تست شود، نه اینکه صرفاً برای حذف هشدار یکی از policyها حذف شود.

### ایندکس‌ها
- ۶ کلید خارجی بدون ایندکس پوششی و ۱۱ ایندکس بدون استفاده گزارش شده‌اند. ایندکس‌های بدون استفاده حذف نشوند مگر پس از بررسی بار واقعی؛ به‌خصوص چون آمار ممکن است در محیط کم‌ترافیک گمراه‌کننده باشد.

## معماری امن نقش‌های فروشگاهی
- public.profiles.role فعلی فقط student/admin را می‌پذیرد و نباید برای فروشنده/انباردار/مالی بازتعریف شود.
- نقش‌های فروشگاه در جداول marketplace مستقل نگهداری شوند.
- هیچ user-editable metadata مبنای تشخیص superadmin یا finance نباشد.
- اولین superadmin فقط با فرایند bootstrap امن و سمت سرور/سرویس مورد اعتماد تخصیص یابد؛ هیچ policy عمومی برای self-promotion وجود نداشته باشد.
- ایجاد فروشنده و عضویت owner فقط از مسیر عملیات سمت سرور پس از تأیید مدارک انجام شود.
- اطلاعات هویتی و اسناد فروشندگان هرگز در bucket عمومی قرار نگیرند.

## تصمیم‌های اجرایی
1. فایل‌های migration قدیمی تا زمان تطبیق baseline دوباره اجرا نشوند.
2. Supabase development branch ساخته نشود؛ ساخت آن می‌تواند هزینه محاسباتی داشته باشد.
3. هیچ DDL/DML، تغییر Auth، policy، grant، Storage یا deploy بدون تأیید صریح اجرا نشود.
4. توسعه کد و مستندات فقط روی branch مستقل GitHub انجام شود.
5. مرحله بعدی برای اجرای واقعی: baseline قابل بازسازی، روش backup/restore، تست دسترسی نقش‌ها و سپس migrationهای کوچک و قابل rollback.