-- PROPOSAL ONLY — NOT APPLIED TO SUPABASE.
-- Review against the live policies and test in a disposable environment first.
-- This draft is intentionally stored outside supabase/migrations because the
-- repository migration history and live database baseline are not reconciled.

begin;

-- 1) Keep is_admin() callable by authenticated users for existing RLS policies,
--    but remove unnecessary anonymous/public execution.
revoke all on function public.is_admin() from public;
revoke all on function public.is_admin() from anon;
grant execute on function public.is_admin() to authenticated;
grant execute on function public.is_admin() to service_role;

-- 2) admin_list_students() checks profiles.role='admin' internally.
--    Remove anonymous/public execution while preserving the authenticated
--    admin UI call path. The Supabase linter may continue to warn because the
--    function is SECURITY DEFINER and executable by authenticated users.
revoke all on function public.admin_list_students() from public;
revoke all on function public.admin_list_students() from anon;
grant execute on function public.admin_list_students() to authenticated;
grant execute on function public.admin_list_students() to service_role;

-- 3) Replace the overly broad authenticated Storage policy.
--    Previous condition allowed any authenticated user to read any published
--    media_assets object, without checking access_level or course enrollment.
drop policy if exists "Users read permitted media asset files" on storage.objects;

create policy "Users read permitted media asset files"
on storage.objects
for select
to authenticated
using (
  bucket_id = 'course-media'
  and exists (
    select 1
    from public.media_assets m
    where m.bucket_id = storage.objects.bucket_id
      and m.storage_path = storage.objects.name
      and m.is_published = true
      and (
        (
          m.access_level = 'free'
          and (
            (
              m.owner_type = 'course'
              and exists (
                select 1 from public.courses c
                where c.id = m.course_id
                  and c.is_published = true
              )
            )
            or
            (
              m.owner_type = 'lesson'
              and exists (
                select 1
                from public.lessons l
                join public.courses c on c.id = l.course_id
                where l.id = m.lesson_id
                  and l.course_id = m.course_id
                  and l.is_published = true
                  and c.is_published = true
              )
            )
          )
        )
        or
        (
          m.access_level = 'premium'
          and (
            (
              m.owner_type = 'course'
              and exists (
                select 1 from public.enrollments e
                where e.course_id = m.course_id
                  and e.student_id = (select auth.uid())
              )
            )
            or
            (
              m.owner_type = 'lesson'
              and exists (
                select 1
                from public.lessons l
                join public.enrollments e on e.course_id = l.course_id
                where l.id = m.lesson_id
                  and l.course_id = m.course_id
                  and e.student_id = (select auth.uid())
              )
            )
          )
        )
      )
  )
);

commit;

-- Required tests before considering this proposal:
-- A. anon cannot read private course-media objects.
-- B. authenticated non-enrolled user cannot read premium course/lesson files.
-- C. enrolled user can read only files for enrolled, published course content.
-- D. authenticated user can read published free course/lesson media as intended.
-- E. admin retains access through the existing "Admins can read course media" policy.
-- F. public free page media continues to work through its dedicated existing policy.
-- G. existing lesson/course content and enrollment flows still work.
-- H. RLS policies are permissive OR-combined; verify the result across ALL
--    policies, not only this new policy.
