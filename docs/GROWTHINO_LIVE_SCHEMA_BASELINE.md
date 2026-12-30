# رشدینو — فهرست ساختار فعلی دیتابیس (Read-only baseline)

تاریخ استخراج: 2026-12-25
پروژه Supabase: zowmefbbhowjyozynpay
وضعیت: ACTIVE_HEALTHY
این سند از information_schema و pg_catalog تهیه شده است؛ هیچ داده یا ساختاری تغییر نکرده است.

## جداول موجود در public

| جدول | RLS | ستون‌ها |
|---|---|---|
| chapters | فعال | id, course_id, title, description, sort_order, is_published, created_at |
| content_pages | فعال | id, slug, title, eyebrow, lead, intro, points, lesson, practice, next_step, sort_order, is_published, created_at, updated_at |
| courses | فعال | id, title, description, price, is_published, created_at, cover_image_path, audio_path, video_path |
| enrollments | فعال | id, student_id, course_id, enrolled_at |
| lesson_progress | فعال | id, student_id, lesson_id, is_completed, completed_at, updated_at |
| lessons | فعال | id, course_id, title, description, content_url, sort_order, is_published, created_at, chapter_id |
| media_assets | فعال | id, owner_type, owner_id, course_id, lesson_id, bucket_id, storage_path, original_file_name, title, description, mime_type, file_size, category, sort_order, access_level, is_downloadable, is_published, created_by, created_at, updated_at |
| orders | فعال | id, student_id, course_id, amount, status, payment_reference, created_at, paid_at |
| profiles | فعال | id, full_name, phone, role, created_at |
| support_tickets | فعال | id, ticket_code, visitor_name, visitor_email, subject, message, status, admin_reply, replied_at, created_at, updated_at, user_id, category |

## شمارش مستقیم ردیف‌ها

| جدول | تعداد |
|---|---:|
| profiles | 3 |
| courses | 1 |
| support_tickets | 2 |
| enrollments | 0 |
| lessons | 0 |
| orders | 0 |
| media_assets | 0 |

شمارش بالا فقط برای جدول‌های موردنیاز این ممیزی است؛ از آن نتیجه نگیریم که کل سامانه یا سایر schemaها فاقد داده‌اند.

## قیود مهم مشاهده‌شده
- profiles.id به auth.users متصل است.
- profiles.role دارای CHECK فعلی است و مقادیر student/admin را می‌پذیرد؛ نقش فروشنده نباید به این ستون تحمیل شود.
- orders.student_id به profiles.id و orders.course_id به courses.id متصل است.
- enrollments.student_id و enrollments.course_id به پروفایل و دوره مربوط‌اند.
- media_assets دارای owner_typeهای course, lesson, audiobook, meditation, article, page, library, other است.
- media_assets.access_level فقط free/premium است.
- media_assets برای course/lesson با FKهای مشخص به courses/lessons متصل است.
- support_tickets.user_id به auth.users متصل است؛ این جدول مدل قدیمی تیکت است و نباید بی‌بررسی با تیکت مارکت‌پلیس جایگزین شود.

## مجوزها و default privileges مشاهده‌شده
- روی جداول موجود، authenticated در چند جدول آموزشی مجوزهای SQL از نوع SELECT/INSERT/UPDATE/DELETE دارد؛ anon در جداول عمومی مشخصی مانند courses و content_pages و media_assets مجوز SELECT دارد. این grants به‌تنهایی دسترسی ردیف را تعیین نمی‌کنند؛ RLS همچنان اعمال می‌شود.
- default privileges برای اشیای آینده متعلق به postgres در public، دسترسی جدول را به postgres و service_role می‌دهد؛ اما default privileges ثبت‌شده برای supabase_admin گسترده‌تر است و anon/authenticated را نیز شامل می‌شود.
- چون نقش مالک اشیای آینده به مسیر اجرای migration وابسته است، migration رشدینو باید GRANT/REVOKE صریح و حداقلی داشته باشد و به default ACL اتکا نکند.

## نتیجه معماری
1. همه جدول‌های فعلی حفظ شوند.
2. از پیشوند marketplace_ برای جداول دامنه جدید استفاده شود تا نام‌های courses، orders، profiles و support_tickets تداخل نداشته باشند.
3. هویت مشترک فقط از auth.users استفاده کند؛ نقش‌های فروشگاهی در جداول مستقل قرار بگیرند.
4. قیمت‌های فروشگاهی قرارداد واحد روشن داشته باشند؛ پیش‌نویس فاز اول مقدار را به صورت integer ریال (IRR) ذخیره و در رابط به تومان نمایش می‌دهد.
5. این baseline هنوز جایگزین backup کامل و schema dump قابل بازیابی نیست؛ پیش از DDL باید backup/restore و migration tracking مستقل تعیین شود.


## Live read-only recheck — 2026-12-30
- Supabase project remains `ACTIVE_HEALTHY`, PostgreSQL 17.11.0.019, organization plan Free.
- Direct exact row counts at audit time: profiles 3; courses 1; content_pages 11; support_tickets 2; enrollments 0; lessons 0; orders 0; lesson_progress 0; media_assets 0; chapters 0.
- No `marketplace_%` tables or `marketplace_%` SQL functions currently exist in the live `public` schema. Marketplace SQL in this repository is still proposal-only.
- No Edge Functions are deployed in the project.
- The live schema still has the original educational `orders` table and the original `profiles.role` constraint (`student`/ `admin`). Marketplace orders and seller roles must remain separate; do not repurpose these tables/columns.
- The generated live TypeScript schema confirms the existing educational tables and columns. This is a current schema snapshot, not a backup or restore artifact.
- Security issue snapshot: leaked-password protection disabled; two SECURITY DEFINER functions callable by authenticated; three auth-initplan performance findings; 13 multiple-permissive-policy findings; six unindexed foreign keys. These are findings to assess, not proof of data exposure.
- `is_admin()` is referenced by current RLS policies and its body checks the caller's profile role. Revoking authenticated EXECUTE blindly would break those policies. `admin_list_students()` also contains an internal caller-role check. Any permission change must preserve these controls and be regression-tested.
- All checks above were read-only. No table, row, policy, function, auth setting, index, or storage object was modified.


## Performance remediation proposals (not applied)
- Six FK index gaps were confirmed against both the live FK constraints and current index catalog. Proposed indexes are isolated in `supabase/proposals/20261230_legacy_fk_indexes_v1.sql`.
- Three auth-initplan warnings were traced to exact live policies and rewritten using scalar `(select auth.uid())` without changing the intended predicates in `supabase/proposals/20261230_legacy_rls_initplan_optimization_v1.sql`.
- Existing unused-index findings are not acted on: current tables are small and workload evidence is insufficient to justify dropping indexes.
- Multiple permissive policies are not blindly merged because several intentionally combine admin and student/public access paths; preserve semantics and test before consolidation.
