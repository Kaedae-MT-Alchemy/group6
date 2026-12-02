-- MT Alchemy (Alchemy360) — Controlled Staging Seed Dataset
-- Target: STAGING Supabase project ONLY (never run against production).
-- Prerequisites:
--   1. Apply migrations 0001_init.sql, 0002_hardening_and_features.sql, and
--      0003_staging_security_and_ai.sql in order.
--   2. Upload a real MP4 test clip (e.g. bee.mp4) to private Storage bucket:
--      bucket = `course-materials`, object path = `eq-foundations/lesson1.mp4`
--   3. Create four test Auth users (via Supabase Auth Dashboard or Admin API)
--      with your chosen staging emails/passwords:
--        - learner@staging.local
--        - employer@staging.local
--        - trainer@staging.local
--        - admin@staging.local

-- ---------------------------------------------------------------------------
-- 1. Sample Organization
-- ---------------------------------------------------------------------------
insert into public.organizations (id, name, registration_number)
values (
  'aaaa0000-0000-0000-0000-000000000001',
  'MT Alchemy Staging Org',
  'STG-2026-001'
)
on conflict (id) do update
set name = excluded.name;

-- ---------------------------------------------------------------------------
-- 2. Structured Course Lessons (including private Storage video path)
-- ---------------------------------------------------------------------------
insert into public.course_lessons (
  id, course_id, module_index, title, lesson_type, duration_minutes,
  content_markdown, video_url, resource_path, sort_order
) values
  (
    '33333333-3333-3333-3333-333333330101',
    '11111111-1111-1111-1111-111111111101',
    0,
    'Module 1: What Emotional Intelligence Really Is',
    'video',
    12,
    'Watch the core EQ video briefing stored inside the private course-materials bucket. Completion unlocks at 85% watched.',
    'eq-foundations/lesson1.mp4',
    null,
    0
  ),
  (
    '33333333-3333-3333-3333-333333330102',
    '11111111-1111-1111-1111-111111111101',
    1,
    'Module 2: Emotional Triggers & Hijacks Audit',
    'reading',
    18,
    'Identify stress cues, pause before responding, and label emotions accurately during high-stakes team conversations.',
    null,
    null,
    1
  ),
  (
    '33333333-3333-3333-3333-333333330103',
    '11111111-1111-1111-1111-111111111101',
    2,
    'Module 3: Final Course Assessment',
    'quiz',
    15,
    'Complete the 5-question graded assessment (minimum 4/5 required) to unlock your verifiable certificate.',
    null,
    null,
    2
  )
on conflict (id) do update
set title = excluded.title,
    lesson_type = excluded.lesson_type,
    video_url = excluded.video_url,
    sort_order = excluded.sort_order;

update public.courses
set modules = 3
where id = '11111111-1111-1111-1111-111111111101';

-- ---------------------------------------------------------------------------
-- 3. Staging Store Coupon & Public Insight
-- ---------------------------------------------------------------------------
insert into public.coupons (code, percent_off, fixed_off, min_subtotal, is_active)
values ('STAGE10', 10, 0, 20, true)
on conflict (code) do update
set is_active = excluded.is_active;

insert into public.insights (id, title, category, read_time, image, body, is_published)
values (
  '44444444-4444-4444-4444-444444440001',
  'Building Psychological Safety in Hybrid Teams',
  'Team Culture',
  '4 min read',
  '',
  'Psychological safety grows when leaders model curiosity, separate critique of work from blame, and close every retrospective with clear ownership.',
  true
)
on conflict (id) do nothing;

-- ---------------------------------------------------------------------------
-- 4. Role & Assignment Binding for Staging Test Accounts (safe if absent yet)
-- ---------------------------------------------------------------------------
do $$
declare
  v_org uuid := 'aaaa0000-0000-0000-0000-000000000001';
  v_course uuid := '11111111-1111-1111-1111-111111111101';
  v_trainer uuid;
begin
  update public.profiles
  set role = 'learner', is_active = true
  where lower(email) = 'learner@staging.local';

  update public.profiles
  set role = 'employer', organization_id = v_org, is_active = true
  where lower(email) = 'employer@staging.local';

  update public.profiles
  set role = 'trainer', organization_id = v_org, is_active = true
  where lower(email) = 'trainer@staging.local'
  returning id into v_trainer;

  update public.profiles
  set role = 'administrator', is_active = true
  where lower(email) = 'admin@staging.local';

  if v_trainer is not null then
    insert into public.course_trainers (course_id, trainer_id)
    values (v_course, v_trainer)
    on conflict (course_id, trainer_id) do nothing;

    insert into public.training_sessions (
      id, course_id, organization_id, trainer_id, title, scheduled_at, duration_minutes, status, notes
    ) values (
      '55555555-5555-5555-5555-555555550001',
      v_course,
      v_org,
      v_trainer,
      'Staging Cohort Live EQ Workshop',
      now() + interval '2 days',
      90,
      'scheduled',
      'Controlled staging cohort session for trainer portal validation.'
    )
    on conflict (id) do nothing;
  end if;
end $$;
