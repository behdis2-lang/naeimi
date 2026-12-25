# رشدینو — تطبیق baseline دیتابیس با مخزن GitHub و برنامه اصلاح

تاریخ: 2026-12-25
شاخه بررسی‌شده: growthino-marketplace-foundation
پروژه Supabase: zowmefbbhowjyozynpay
نوع بررسی: read-only؛ هیچ DDL یا DML اجرا نشده است.

## 1) نکته مهم درباره migrationها

در مخزن GitHub پوشه supabase/migrations دارای این 12 فایل است:
- 20261117000000_create_chapters.sql
- 20261117010000_enforce_published_chapter_lessons.sql
- 20261117020000_section_content_pages.sql
- 20261117030000_add_meditation_chakra_kundalini_fengshui.sql
- 20261117040000_content_manager_permissions.sql
- 20261117045000_create_support_tickets.sql
- 20261117050000_support_ticket_categories_and_sender.sql
- 20261120000000_track_lesson_progress.sql
- 20261120010000_admin_student_roster.sql
- 20261125000000_harden_lesson_progress_updates.sql
- 20261125010000_complete_content_manager_permissions.sql
- 20261125020000_lock_down_support_ticket_grants.sql

تعداد فایل‌های فهرست‌شده: 12 (این فهرست کامل، بر اساس درخت GitHub در شاخه بررسی‌شده است).

اما ابزار فهرست migrationهای Supabase هیچ migration ثبت‌شده‌ای برنگرداند و query فقط‌خواندنی نشان داد relation با نام supabase_migrations.schema_migrations در دیتابیس وجود ندارد. این موضوع به معنی قطعیِ اجرا نشدن همه migrationها نیست؛ ممکن است migration history به شیوه دیگری مدیریت شده یا schema از قبل دستی ساخته شده باشد. اما یعنی در حال حاضر نمی‌توان تطابق فایل‌های migration مخزن با وضعیت واقعی دیتابیس را اثبات کرد.

**نتیجه:** هیچ migration قدیمی یا جدیدی را کورکورانه اجرا نکنیم. ابتدا باید baseline واقعی و تاریخچه قابل اعتماد ساخته شود.

## 1.1) شمارش مستقیم داده‌های فعلی (اصلاح‌شده)
شمارش read-only مستقیم در 2026-12-25 نشان داد: profiles=3، courses=1، support_tickets=2؛ enrollments، lessons، orders و media_assets هرکدام صفر. پس برخلاف خروجی اولیه فهرست جداول، دیتابیس خالی نیست. هیچ داده‌ای در این بررسی خوانده/ویرایش یا حذف نشده است.

## 2) موجودیت‌های آموزشی که باید حفظ شوند
- profiles
- courses
- chapters
- lessons
- enrollments
- lesson_progress
- orders
- media_assets
- support_tickets
- content_pages

همه این جداول در بررسی فعلی RLS فعال داشتند. برای افزودن مارکت‌پلیس، جدول profiles فعلی نباید با roleهای فروشگاهی بازطراحی یا constraint آن شکسته شود؛ constraint فعلی role فقط student/admin را می‌پذیرد. نقش‌های مارکت‌پلیس باید در مدل عضویت و نقش جداگانه تعریف شوند و به auth.users متصل شوند.

## 3) طرح سازگاری حساب و نقش
- auth.users شناسه هویت مشترک باقی بماند.
- profiles فعلی برای سایت آموزشی حفظ شود.
- نقش‌های فروشگاهی در جداول مستقل مانند marketplace_seller_memberships و marketplace_admin_roles تعریف شوند.
- فروشنده بودن یک کاربر نباید role آموزشی او را از student به seller تبدیل کند.
- مجوزهای فروشگاه بر اساس عضویت فعال و seller_id از سمت سرور محاسبه شوند.
- هیچ user-editable metadata مبنای تشخیص مدیر، مالک فروشگاه یا نقش مالی نباشد.

## 4) ریسک Storage موجود
Storage bucket فعلی course-media خصوصی است. policy "Users read permitted media asset files" شرط Storage را با EXISTS روی public.media_assets ارزیابی می‌کند؛ خود media_assets نیز RLS فعال دارد و policy خواندن آن access_level و enrollment را بررسی می‌کند. بنابراین از روی متن policy Storage به‌تنهایی نمی‌توان نشت فایل premium را قطعی دانست. آزمون مؤثر با کاربر غیرعضو/عضو/مدیر لازم است.
- این bucket را برای تصاویر خصوصی فروشنده، اسناد احراز هویت یا فایل‌های خصوصی سفارش دوباره استفاده نکنیم.
- رسانه عمومی کالا و اسناد خصوصی فروشندگان باید bucket/policy مجزا داشته باشند.
- policy فعلی آموزشی پیش از تغییر باید با آزمون‌های anon، authenticated غیرعضو، عضو دوره و مدیر بررسی و اصلاح شود.

## 5) اولویت اصلاحات قبل از توسعه فروشگاه
P0 — امنیت:
1. محدودکردن EXECUTE روی public.is_admin() به نقش‌های لازم، بدون شکستن policyهای فعلی.
2. بازبینی EXECUTE و خروجی admin_list_students().
3. آزمون مؤثر policy خواندن Storage با anon، کاربر واردشده غیرعضو، عضو دوره و مدیر؛ اصلاح فقط در صورت اثبات نقص.
4. بررسی leaked password protection.
5. ثبت تست‌های رفتاری RLS برای تمام جداول آموزشی.

P1 — کنترل تغییر:
6. تعیین روش رسمی migration tracking و ایجاد baseline قابل اتکا.
7. مقایسه هر migration مخزن با schema فعلی، نه اجرای دوباره.
8. مستندسازی rollback و روش backup/restore قبل از اولین DDL.

P2 — افزودن مارکت‌پلیس:
9. ایجاد schema/domain مستقل با پیشوند marketplace_ یا schema جدا پس از تصمیم معماری.
10. ایجاد نقش و عضویت فروشنده مستقل از profiles.role.
11. افزودن کاتالوگ، listing، SKU و موجودی در migrationهای کوچک.
12. آزمون RLS با دو فروشنده و دو مشتری قبل از هر اتصال UI.

## 6) سیاست اجرایی
این سند و ممیزی‌های قبلی فقط خواندنی‌اند. هیچ policy، function، grant، auth setting، index، table یا row تغییر نکرده است. به‌دلیل نبود migration tracking قابل اثبات و وجود policyهای امنیتی نیازمند بازبینی، اجرای DDL تا آماده‌شدن baseline و تأیید جداگانه مالک متوقف می‌ماند.
