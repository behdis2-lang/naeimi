-- PROPOSAL ONLY — NOT APPLIED TO THE LIVE DATABASE.
-- Targets six confirmed unindexed foreign keys in the existing educational schema.
-- Indexes are additive and do not alter data or authorization. Review query plans
-- and write overhead before applying in a controlled maintenance window.

begin;

create index if not exists enrollments_course_id_fk_idx
  on public.enrollments (course_id);

create index if not exists lessons_chapter_course_fk_idx
  on public.lessons (chapter_id, course_id);

create index if not exists lessons_course_id_fk_idx
  on public.lessons (course_id);

create index if not exists media_assets_created_by_fk_idx
  on public.media_assets (created_by);

create index if not exists orders_course_id_fk_idx
  on public.orders (course_id);

create index if not exists orders_student_id_fk_idx
  on public.orders (student_id);

commit;

-- Acceptance checks (run after applying only in a controlled environment):
-- 1) pg_indexes contains all six named indexes with the exact key order above.
-- 2) Supabase unindexed_foreign_keys advisor no longer lists these six constraints.
-- 3) EXPLAIN (ANALYZE, BUFFERS) for representative joins and parent DELETE/UPDATE
--    paths is compared before/after; do not infer benefit from index existence alone.
-- 4) Existing course enrollment, lesson progress, media access and order RLS tests pass.
-- 5) No existing index is dropped as part of this proposal.
