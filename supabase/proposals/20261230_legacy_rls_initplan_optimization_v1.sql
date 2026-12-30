-- PROPOSAL ONLY — NOT APPLIED TO THE LIVE DATABASE.
-- Performance-only rewrite of three confirmed auth-initplan RLS findings.
-- Authorization predicates and visibility semantics are intentionally unchanged.
-- Keep is_admin() EXECUTE available to authenticated because existing policies call it.

begin;

alter policy "Users can view their own profile"
on public.profiles
using ((select auth.uid()) = id);

alter policy "Anyone can submit support tickets"
on public.support_tickets
with check (
  status = 'open'
  and admin_reply is null
  and replied_at is null
  and (
    ((select auth.uid()) is null and user_id is null)
    or
    ((select auth.uid()) is not null and user_id = (select auth.uid()))
  )
);

alter policy "Students view allowed media assets"
on public.media_assets
using (
  is_published = true
  and (
    (
      owner_type = 'course'
      and exists (
        select 1
        from public.courses c
        where c.id = media_assets.course_id
          and c.is_published = true
          and (
            media_assets.access_level = 'free'
            or exists (
              select 1
              from public.enrollments e
              where e.course_id = c.id
                and e.student_id = (select auth.uid())
            )
          )
      )
    )
    or
    (
      owner_type = 'lesson'
      and exists (
        select 1
        from public.lessons l
        join public.courses c on c.id = l.course_id
        where l.id = media_assets.lesson_id
          and l.course_id = media_assets.course_id
          and l.is_published = true
          and c.is_published = true
          and (
            media_assets.access_level = 'free'
            or exists (
              select 1
              from public.enrollments e
              where e.course_id = c.id
                and e.student_id = (select auth.uid())
            )
          )
      )
    )
  )
);

commit;

-- Acceptance tests before any production application:
-- A) Anonymous can read only the same public/free published page media allowed
--    by the separate policy; this policy must not grant anonymous course/lesson media.
-- B) Authenticated non-enrolled user cannot read premium course or lesson assets.
-- C) Enrolled user can read only eligible published assets for their enrolled course.
-- D) Admin retains existing access through the separate admin policy.
-- E) Profile owner can read own profile; another user cannot gain access.
-- F) Anonymous ticket insert requires user_id NULL; authenticated insert requires
--    user_id equal to auth.uid(); all submitted tickets must start open and have no reply.
-- G) Compare current policies and advisor output; no policy is dropped or merged here.
-- H) Run full educational RLS and Storage regression suite before deployment.
