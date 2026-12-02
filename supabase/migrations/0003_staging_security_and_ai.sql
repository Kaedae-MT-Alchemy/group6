-- MT Alchemy (Alchemy360) — Phase 4 Staging Security & AI Rate-Limiting Hardening
-- Builds idempotently on 0001_init.sql and 0002_hardening_and_features.sql.
-- Do NOT apply to remote databases without explicit review & human approval.

-- ---------------------------------------------------------------------------
-- 1. Persistent cross-instance AI rate limiting & daily quota (Edge Function)
-- ---------------------------------------------------------------------------
create table if not exists public.ai_usage_logs (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  chars_in int not null default 0 check (chars_in >= 0),
  route text,
  created_at timestamptz not null default now()
);

create index if not exists idx_ai_usage_user_created
  on public.ai_usage_logs (user_id, created_at desc);

alter table public.ai_usage_logs enable row level security;

drop policy if exists ai_usage_select_own on public.ai_usage_logs;
create policy ai_usage_select_own on public.ai_usage_logs for select
  using (user_id = auth.uid() or public.is_admin());

-- Atomic sliding-window + daily cost-control check executed only by service_role
create or replace function public.check_and_record_ai_usage(
  p_user_id uuid,
  p_window_seconds int default 600,
  p_max_window int default 15,
  p_daily_max int default 60,
  p_chars_in int default 0,
  p_route text default '/'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_window_count int;
  v_daily_count int;
  v_oldest_in_window timestamptz;
  v_retry_after int := 0;
begin
  if p_user_id is null then
    return jsonb_build_object('allowed', false, 'reason', 'unauthorized');
  end if;

  -- Serialize per-user quota checks across concurrent Edge Function workers
  perform pg_advisory_xact_lock(hashtext('ai_quota:' || p_user_id::text));

  select count(*), min(created_at)
  into v_window_count, v_oldest_in_window
  from public.ai_usage_logs
  where user_id = p_user_id
    and created_at > now() - make_interval(secs => greatest(p_window_seconds, 1));

  if v_window_count >= p_max_window then
    if v_oldest_in_window is not null then
      v_retry_after := greatest(
        1,
        ceil(extract(epoch from (v_oldest_in_window + make_interval(secs => p_window_seconds) - now())))::int
      );
    end if;
    return jsonb_build_object(
      'allowed', false,
      'reason', 'window_limit',
      'window_count', v_window_count,
      'daily_count', v_window_count,
      'retry_after_seconds', v_retry_after
    );
  end if;

  select count(*)
  into v_daily_count
  from public.ai_usage_logs
  where user_id = p_user_id
    and created_at > now() - interval '24 hours';

  if v_daily_count >= p_daily_max then
    return jsonb_build_object(
      'allowed', false,
      'reason', 'daily_limit',
      'window_count', v_window_count,
      'daily_count', v_daily_count,
      'retry_after_seconds', 3600
    );
  end if;

  insert into public.ai_usage_logs (user_id, chars_in, route)
  values (p_user_id, greatest(0, coalesce(p_chars_in, 0)), left(coalesce(p_route, '/'), 60));

  return jsonb_build_object(
    'allowed', true,
    'window_count', v_window_count + 1,
    'daily_count', v_daily_count + 1,
    'retry_after_seconds', 0
  );
end;
$$;

revoke all on function public.check_and_record_ai_usage(uuid, int, int, int, int, text) from public, anon, authenticated;
grant execute on function public.check_and_record_ai_usage(uuid, int, int, int, int, text) to service_role;

-- ---------------------------------------------------------------------------
-- 2. Server-enforced video watch & lesson completion security
-- ---------------------------------------------------------------------------
create table if not exists public.lesson_progress (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  lesson_id text not null,
  watched_ratio numeric not null default 0 check (watched_ratio >= 0 and watched_ratio <= 1),
  resume_seconds int not null default 0 check (resume_seconds >= 0),
  completed boolean not null default false,
  completed_at timestamptz,
  updated_at timestamptz not null default now(),
  unique (user_id, course_id, lesson_id)
);

create index if not exists idx_lesson_progress_user_course
  on public.lesson_progress (user_id, course_id);

alter table public.lesson_progress enable row level security;

drop policy if exists lesson_progress_select_own on public.lesson_progress;
create policy lesson_progress_select_own on public.lesson_progress for select
  using (user_id = auth.uid() or public.is_admin());

-- Prevent direct client mutations to enrollments.progress / completed_lessons
drop policy if exists enrollments_own on public.enrollments;
drop policy if exists enrollments_select_own on public.enrollments;
create policy enrollments_select_own on public.enrollments for select
  using (user_id = auth.uid() or public.is_admin());

drop policy if exists enrollments_insert_own on public.enrollments;
create policy enrollments_insert_own on public.enrollments for insert
  with check (
    user_id = auth.uid()
    and progress = 0
    and jsonb_array_length(coalesce(completed_lessons, '[]'::jsonb)) = 0
  );

drop policy if exists enrollments_update_resume_own on public.enrollments;
create policy enrollments_update_resume_own on public.enrollments for update
  using (user_id = auth.uid())
  with check (
    user_id = auth.uid()
    and progress = (select e.progress from public.enrollments e where e.id = enrollments.id)
    and completed_lessons = (select e.completed_lessons from public.enrollments e where e.id = enrollments.id)
  );

-- Monotonic watch telemetry RPC called during video playback
create or replace function public.report_lesson_watch(
  p_course_id uuid,
  p_lesson_id text,
  p_watched_ratio numeric,
  p_resume_seconds int default 0
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_enrolled boolean;
  v_ratio numeric := least(1.0, greatest(0.0, coalesce(p_watched_ratio, 0)));
  v_seconds int := greatest(0, coalesce(p_resume_seconds, 0));
  v_saved numeric;
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;

  select exists(
    select 1 from public.enrollments where user_id = v_uid and course_id = p_course_id
  ) into v_enrolled;
  if not v_enrolled then
    raise exception 'Enrolment required before recording watch telemetry';
  end if;

  insert into public.lesson_progress (
    user_id, course_id, lesson_id, watched_ratio, resume_seconds, updated_at
  ) values (
    v_uid, p_course_id, p_lesson_id, v_ratio, v_seconds, now()
  )
  on conflict (user_id, course_id, lesson_id)
  do update set
    watched_ratio = greatest(public.lesson_progress.watched_ratio, excluded.watched_ratio),
    resume_seconds = excluded.resume_seconds,
    updated_at = now()
  returning watched_ratio into v_saved;

  return jsonb_build_object(
    'lesson_id', p_lesson_id,
    'watched_ratio', v_saved,
    'resume_seconds', v_seconds
  );
end;
$$;

-- Drop 2-arg record_lesson_completion from 0001_init.sql to avoid PostgREST PGRST203 ambiguity
drop function if exists public.record_lesson_completion(uuid, text);

-- Server-verified lesson completion RPC (>=85% watch ratio required for video lessons)
create or replace function public.record_lesson_completion(
  p_course_id uuid,
  p_lesson_id text,
  p_watched_ratio numeric default 0
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_total int;
  v_done int;
  v_progress numeric;
  v_lessons jsonb;
  v_lesson_type text;
  v_video_url text;
  v_saved_ratio numeric := 0;
  v_effective_ratio numeric := 0;
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;

  select completed_lessons into v_lessons
  from public.enrollments
  where user_id = v_uid and course_id = p_course_id
  for update;

  if v_lessons is null then
    raise exception 'Not enrolled';
  end if;

  select lesson_type, video_url
  into v_lesson_type, v_video_url
  from public.course_lessons
  where course_id = p_course_id and id::text = p_lesson_id
  limit 1;

  select coalesce(watched_ratio, 0) into v_saved_ratio
  from public.lesson_progress
  where user_id = v_uid and course_id = p_course_id and lesson_id = p_lesson_id;

  v_effective_ratio := least(1.0, greatest(coalesce(p_watched_ratio, 0), coalesce(v_saved_ratio, 0)));

  if v_lesson_type = 'video' and v_video_url is not null and length(trim(v_video_url)) > 0 then
    if v_effective_ratio < 0.85 then
      raise exception 'Watch at least 85%% of the video lesson before marking it complete';
    end if;
  end if;

  insert into public.lesson_progress (
    user_id, course_id, lesson_id, watched_ratio, completed, completed_at, updated_at
  ) values (
    v_uid, p_course_id, p_lesson_id, greatest(v_effective_ratio, case when v_lesson_type = 'video' then 0.85 else 1.0 end), true, now(), now()
  )
  on conflict (user_id, course_id, lesson_id)
  do update set
    watched_ratio = greatest(public.lesson_progress.watched_ratio, excluded.watched_ratio),
    completed = true,
    completed_at = coalesce(public.lesson_progress.completed_at, now()),
    updated_at = now();

  v_lessons := (
    select jsonb_agg(distinct e)
    from jsonb_array_elements_text(v_lessons || jsonb_build_array(p_lesson_id)) e
  );

  select count(*) into v_total from public.course_lessons where course_id = p_course_id;
  if coalesce(v_total, 0) = 0 then
    select modules into v_total from public.courses where id = p_course_id;
  end if;
  v_total := greatest(coalesce(v_total, 1), 1);
  v_done := coalesce(jsonb_array_length(v_lessons), 0);
  v_progress := least(1.0, v_done::numeric / v_total);

  update public.enrollments
  set completed_lessons = v_lessons,
      progress = v_progress,
      updated_at = now()
  where user_id = v_uid and course_id = p_course_id;

  return jsonb_build_object(
    'progress', v_progress,
    'completed_lessons', v_lessons,
    'watched_ratio', v_effective_ratio
  );
end;
$$;

grant execute on function public.report_lesson_watch(uuid, text, numeric, int) to authenticated;
grant execute on function public.record_lesson_completion(uuid, text, numeric) to authenticated;

-- ---------------------------------------------------------------------------
-- 3. Storage path prefix resilience on course-materials
-- ---------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from information_schema.tables where table_schema = 'storage' and table_name = 'objects') then
    drop policy if exists course_materials_enrolled_read on storage.objects;
    create policy course_materials_enrolled_read on storage.objects for select
      using (
        bucket_id = 'course-materials'
        and (
          public.is_admin()
          or exists (
            select 1
            from public.course_lessons cl
            join public.enrollments e on e.course_id = cl.course_id
            where (
              cl.video_url = name
              or cl.video_url = 'course-materials/' || name
              or cl.resource_path = name
              or cl.resource_path = 'course-materials/' || name
            )
              and e.user_id = auth.uid()
          )
          or exists (
            select 1
            from public.course_lessons cl
            join public.course_trainers ct on ct.course_id = cl.course_id
            where (
              cl.video_url = name
              or cl.video_url = 'course-materials/' || name
              or cl.resource_path = name
              or cl.resource_path = 'course-materials/' || name
            )
              and ct.trainer_id = auth.uid()
          )
        )
      );
  end if;
exception when insufficient_privilege then
  null;
end $$;
