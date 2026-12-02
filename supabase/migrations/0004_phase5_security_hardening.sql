-- MT Alchemy (Alchemy360) — Phase 5 Final Security Hardening
-- Builds idempotently on 0001_init.sql, 0002_hardening_and_features.sql,
-- and 0003_staging_security_and_ai.sql.
-- Do NOT apply to remote databases without explicit review & approval.

-- ---------------------------------------------------------------------------
-- 1. Organization, Employee, Assignment & Order Multi-Tenant Isolation
-- ---------------------------------------------------------------------------
drop policy if exists orgs_insert_employer on public.organizations;
create policy orgs_insert_employer on public.organizations for insert
  with check (
    exists (
      select 1
      from public.profiles p
      where p.id = auth.uid()
        and p.is_active = true
        and p.role in ('employer', 'administrator')
    )
  );

drop policy if exists employees_org on public.employees;
create policy employees_org on public.employees for select
  using (
    public.is_admin()
    or public.is_org_manager(organization_id)
  );

drop policy if exists assignments_org on public.course_assignments;
create policy assignments_org on public.course_assignments for select
  using (
    public.is_admin()
    or public.is_org_manager(organization_id)
  );

drop policy if exists orders_own on public.orders;
create policy orders_own on public.orders for select
  using (
    user_id = auth.uid()
    or public.is_admin()
    or (
      organization_id is not null
      and public.is_org_manager(organization_id)
    )
  );

-- ---------------------------------------------------------------------------
-- 2. Trainer Assignment Verification & Session Spoofing Prevention
-- ---------------------------------------------------------------------------
create or replace function public.is_assigned_trainer(p_course_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.profiles p
    where p.id = auth.uid()
      and p.is_active = true
      and (
        p.role = 'administrator'
        or (
          p.role = 'trainer'
          and exists (
            select 1
            from public.course_trainers ct
            where ct.course_id = p_course_id
              and ct.trainer_id = auth.uid()
          )
        )
      )
  );
$$;

drop policy if exists training_sessions_trainer on public.training_sessions;
create policy training_sessions_trainer on public.training_sessions for all
  using (
    public.is_admin()
    or (trainer_id = auth.uid() and public.is_assigned_trainer(course_id))
  )
  with check (
    public.is_admin()
    or (trainer_id = auth.uid() and public.is_assigned_trainer(course_id))
  );

create or replace function public.trainer_assigned_learners()
returns table (
  enrollment_id uuid,
  course_id uuid,
  course_title text,
  learner_id uuid,
  learner_name text,
  learner_email text,
  progress numeric,
  enrolled_at timestamptz
)
language sql
stable
security definer
set search_path = public
as $$
  select
    e.id as enrollment_id,
    c.id as course_id,
    c.title as course_title,
    p.id as learner_id,
    coalesce(p.display_name, 'Learner') as learner_name,
    coalesce(p.email, '') as learner_email,
    e.progress,
    e.enrolled_at
  from public.enrollments e
  join public.courses c on c.id = e.course_id
  join public.profiles p on p.id = e.user_id
  where exists (
      select 1
      from public.profiles caller
      where caller.id = auth.uid()
        and caller.is_active = true
        and caller.role in ('trainer', 'administrator')
    )
    and (
      public.is_admin()
      or exists (
        select 1 from public.course_trainers ct
        where ct.course_id = e.course_id and ct.trainer_id = auth.uid()
      )
    )
  order by e.enrolled_at desc;
$$;

grant execute on function public.is_assigned_trainer(uuid) to authenticated;
grant execute on function public.trainer_assigned_learners() to authenticated;

-- ---------------------------------------------------------------------------
-- 3. Strict Server-Side Lesson Completion, Quiz Rate Lock & Certificate Guard
-- ---------------------------------------------------------------------------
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
  v_course_lessons_count int := 0;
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
  if p_watched_ratio is not null and (p_watched_ratio < 0 or p_watched_ratio > 1) then
    raise exception 'Invalid watch ratio';
  end if;

  select completed_lessons into v_lessons
  from public.enrollments
  where user_id = v_uid and course_id = p_course_id
  for update;

  if v_lessons is null then
    raise exception 'Not enrolled';
  end if;

  select count(*) into v_course_lessons_count
  from public.course_lessons
  where course_id = p_course_id;

  select lesson_type, video_url
  into v_lesson_type, v_video_url
  from public.course_lessons
  where course_id = p_course_id and id::text = p_lesson_id
  limit 1;

  -- Reject forged/unknown lesson IDs whenever structured course_lessons exist
  if v_course_lessons_count > 0 and v_lesson_type is null then
    raise exception 'Lesson not found in this course';
  end if;

  -- Quiz lessons can only be marked complete by passing submit_quiz_attempt
  if v_lesson_type = 'quiz' or lower(trim(p_lesson_id)) = 'quiz' then
    raise exception 'Complete and pass the graded assessment instead of marking the quiz directly';
  end if;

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

  if v_course_lessons_count > 0 then
    v_total := greatest(v_course_lessons_count, 1);
  else
    select greatest(coalesce(modules, 1), 1) into v_total
    from public.courses where id = p_course_id;
  end if;

  v_done := coalesce(jsonb_array_length(v_lessons), 0);
  v_progress := least(1.0, v_done::numeric / greatest(v_total, 1));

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

create or replace function public.submit_quiz_attempt(p_course_id uuid, p_answers jsonb)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_score int := 0;
  v_total int := 0;
  v_passed boolean;
  v_correct jsonb := '[]'::jsonb;
  v_explanations jsonb := '[]'::jsonb;
  v_attempt_id uuid;
  q record;
  given int;
  ok boolean;
  v_enrolled boolean;
  v_recent_attempts int;
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  perform pg_advisory_xact_lock(hashtext('quiz_attempt:' || v_uid::text || ':' || p_course_id::text));

  select exists(
    select 1 from public.enrollments where user_id = v_uid and course_id = p_course_id
  ) into v_enrolled;
  if not v_enrolled then
    raise exception 'Enrolment required before submitting an assessment';
  end if;

  select count(*) into v_recent_attempts
  from public.quiz_attempts
  where user_id = v_uid
    and course_id = p_course_id
    and submitted_at > now() - interval '24 hours';
  if v_recent_attempts >= 10 then
    raise exception 'Daily assessment attempt limit reached. Try again later.';
  end if;

  for q in
    select id, correct_index, explanation from public.quiz_questions
    where course_id = p_course_id order by sort_order
  loop
    v_total := v_total + 1;
    given := (p_answers->>(v_total - 1))::int;
    ok := (given = q.correct_index);
    if ok then v_score := v_score + 1; end if;
    if ok then
      v_correct := v_correct || to_jsonb(q.correct_index);
    else
      v_correct := v_correct || 'null'::jsonb;
    end if;
    v_explanations := v_explanations || to_jsonb(coalesce(q.explanation, ''));
  end loop;

  if v_total = 0 then
    raise exception 'No questions for this course';
  end if;

  if v_total = 5 then
    v_passed := v_score >= 4;
  else
    v_passed := (v_score::numeric / v_total) >= 0.8;
  end if;

  insert into public.quiz_attempts (user_id, course_id, score, total, passed, answers, correct)
  values (v_uid, p_course_id, v_score, v_total, v_passed, p_answers, v_correct)
  returning id into v_attempt_id;

  if v_passed then
    update public.enrollments
    set progress = 1,
        completed_lessons = (select jsonb_agg(distinct e)
          from jsonb_array_elements_text(
            coalesce(completed_lessons, '[]'::jsonb) || '["quiz"]'::jsonb) e),
        updated_at = now()
    where user_id = v_uid and course_id = p_course_id;

    insert into public.notifications (user_id, title, body, category, action_route)
    values (
      v_uid,
      'Assessment passed',
      'You passed the course assessment and unlocked your certificate.',
      'lms',
      '/certificate'
    );
  end if;

  return jsonb_build_object(
    'id', v_attempt_id,
    'course_id', p_course_id,
    'score', v_score,
    'total', v_total,
    'passed', v_passed,
    'answers', p_answers,
    'correct', v_correct,
    'explanations', v_explanations,
    'submitted_at', now()
  );
end;
$$;

create or replace function public.issue_certificate(p_course_id uuid)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_enrolled record;
  v_quiz_count int := 0;
  v_passed_quiz boolean := false;
  v_code text;
  v_name text;
  v_title text;
  v_id uuid;
  v_url text;
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;

  select * into v_enrolled
  from public.enrollments where user_id = v_uid and course_id = p_course_id;

  if not found or v_enrolled.progress < 1 then
    raise exception 'Complete all lessons before requesting a certificate';
  end if;

  select count(*) into v_quiz_count from public.quiz_questions where course_id = p_course_id;
  if v_quiz_count > 0 then
    select exists(
      select 1 from public.quiz_attempts
      where user_id = v_uid and course_id = p_course_id and passed = true
    ) into v_passed_quiz;
    if not v_passed_quiz then
      raise exception 'Pass the course assessment before requesting a certificate';
    end if;
  end if;

  select display_name into v_name from public.profiles where id = v_uid;
  select title into v_title from public.courses where id = p_course_id;

  select id, code, verify_url into v_id, v_code, v_url
  from public.certificates where user_id = v_uid and course_id = p_course_id;

  if v_id is null then
    v_code := upper(replace(gen_random_uuid()::text, '-', ''));
    v_code := 'MTA-' || substring(v_code from 1 for 12);
    v_url := 'https://mtalchemy.my/verify/' || v_code;
    insert into public.certificates (code, user_id, course_id, learner_name, course_title, verify_url)
    values (v_code, v_uid, p_course_id, coalesce(v_name, 'Learner'), coalesce(v_title, 'Course'), v_url)
    returning id into v_id;
  end if;

  return jsonb_build_object(
    'id', v_id,
    'code', v_code,
    'learner_name', coalesce(v_name, 'Learner'),
    'course_title', coalesce(v_title, 'Course'),
    'issued_at', now(),
    'verify_url', coalesce(v_url, '')
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 4. Atomic Payment Webhook Handler (service_role only, restores stock on fail)
-- ---------------------------------------------------------------------------
create or replace function public.apply_payment_webhook(
  p_order_id uuid,
  p_provider text,
  p_event_id text,
  p_paid boolean,
  p_sandbox boolean default false,
  p_payload jsonb default '{}'::jsonb
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_order record;
  v_next_status text := case when p_paid then 'paid' else 'failed' end;
begin
  select * into v_order from public.orders where id = p_order_id for update;
  if not found then
    return jsonb_build_object('ok', false, 'error', 'order_not_found');
  end if;

  begin
    insert into public.payment_webhook_events (
      provider, event_id, order_id, payload, signature_valid
    ) values (
      p_provider, p_event_id, p_order_id, coalesce(p_payload, '{}'::jsonb), true
    );
  exception when unique_violation then
    return jsonb_build_object('ok', true, 'deduplicated', true);
  end;

  insert into public.payments (
    order_id, user_id, provider, provider_ref, idempotency_key,
    amount, currency, status, sandbox, metadata
  ) values (
    v_order.id, v_order.user_id, p_provider, p_event_id, p_provider || ':' || p_event_id,
    v_order.amount, coalesce(v_order.currency, 'MYR'), v_next_status, p_sandbox, coalesce(p_payload, '{}'::jsonb)
  )
  on conflict (idempotency_key) do nothing;

  if v_order.status = 'pending' then
    if v_next_status = 'failed' and jsonb_typeof(v_order.lines) = 'array' then
      update public.products p
      set stock = p.stock + coalesce((l->>'qty')::int, 0)
      from jsonb_array_elements(v_order.lines) l
      where p.id = (l->>'product_id')::uuid;
    end if;

    update public.orders
    set status = v_next_status,
        payment_provider = p_provider,
        payment_reference = p_event_id,
        updated_at = now()
    where id = p_order_id;

    if p_paid and v_order.user_id is not null and jsonb_typeof(v_order.lines) = 'array' then
      insert into public.entitlements (user_id, product_id, order_id, name, file_meta)
      select
        v_order.user_id,
        (l->>'product_id')::uuid,
        v_order.id,
        coalesce(l->>'name', 'Digital product'),
        'Digital download'
      from jsonb_array_elements(v_order.lines) l
      where (l->>'digital')::boolean = true
        and l ? 'product_id'
      on conflict (user_id, product_id) do nothing;

      if v_order.customer_email is not null and length(trim(v_order.customer_email)) > 0 then
        insert into public.email_outbox (recipient_email, template, subject, payload)
        values (
          v_order.customer_email,
          'order_confirmation',
          'MT Alchemy Order ' || coalesce(v_order.display_id, v_order.id::text),
          jsonb_build_object('order_id', v_order.id, 'amount', v_order.amount)
        );
      end if;
    end if;
  end if;

  return jsonb_build_object('ok', true, 'status', v_next_status);
end;
$$;

revoke all on function public.apply_payment_webhook(uuid, text, text, boolean, boolean, jsonb) from public, anon, authenticated;
grant execute on function public.apply_payment_webhook(uuid, text, text, boolean, boolean, jsonb) to service_role;
