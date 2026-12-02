-- MT Alchemy (Alchemy360) — Hardening, Commerce, Trainer, Notifications, Realtime & Storage
-- Builds on 0001_init.sql idempotently. Do NOT run against production without review & approval.

-- ---------------------------------------------------------------------------
-- 1. Profile account status & organization manager helper
-- ---------------------------------------------------------------------------
alter table public.profiles
  add column if not exists is_active boolean not null default true,
  add column if not exists deactivated_at timestamptz,
  add column if not exists avatar_path text,
  add column if not exists notification_prefs jsonb not null default '{"email": true, "in_app": true}'::jsonb;

create or replace function public.is_org_manager(p_org_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1
    from public.profiles
    where id = auth.uid()
      and is_active = true
      and (
        role = 'administrator'
        or (role in ('employer', 'trainer') and organization_id = p_org_id)
      )
  );
$$;

-- Prevent users from altering role, organization_id, email_verified, or is_active directly.
drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles for update
  using (id = auth.uid() and is_active = true)
  with check (
    id = auth.uid()
    and role = (select p.role from public.profiles p where p.id = auth.uid())
    and organization_id is not distinct from (select p.organization_id from public.profiles p where p.id = auth.uid())
    and email_verified = (select p.email_verified from public.profiles p where p.id = auth.uid())
    and is_active = (select p.is_active from public.profiles p where p.id = auth.uid())
  );

-- Allow self-deactivation via audited RPC
create or replace function public.deactivate_own_account()
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;
  update public.profiles
  set is_active = false,
      deactivated_at = now(),
      updated_at = now()
  where id = v_uid;

  insert into public.audit_log (actor_id, action, target_id, detail)
  values (v_uid, 'deactivate_account', v_uid::text, jsonb_build_object('self', true));
end;
$$;

-- Tighten employer/manager policies on employees & course_assignments
drop policy if exists assignments_insert_org on public.course_assignments;
create policy assignments_insert_org on public.course_assignments for insert
  with check (public.is_org_manager(organization_id));

drop policy if exists employees_org_write on public.employees;
create policy employees_org_write on public.employees for all
  using (public.is_org_manager(organization_id))
  with check (public.is_org_manager(organization_id));

-- Allow admin inserts into audit_log
drop policy if exists audit_admin_insert on public.audit_log;
create policy audit_admin_insert on public.audit_log for insert
  with check (public.is_admin() and actor_id = auth.uid());

-- Tighten invite_employee RPC to require org manager role (employer/trainer/admin)
create or replace function public.invite_employee(
  p_organization_id uuid,
  p_name text,
  p_email text,
  p_department text,
  p_role text
)
returns jsonb
language plpgsql
security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;
  if not public.is_org_manager(p_organization_id) then
    raise exception 'Not authorised to manage employees for this organisation';
  end if;

  insert into public.employees (organization_id, name, email, department, role, status)
  values (p_organization_id, trim(p_name), lower(trim(p_email)), trim(p_department), p_role, 'Invited')
  on conflict (organization_id, email)
  do update set name = excluded.name, department = excluded.department, role = excluded.role
  returning id into v_id;

  insert into public.audit_log (actor_id, action, target_id, detail)
  values (v_uid, 'invite_employee', v_id::text, jsonb_build_object('email', lower(trim(p_email))));

  return (
    select jsonb_build_object(
      'id', id, 'name', name, 'email', email, 'department', department,
      'role', role, 'status', status, 'progress', progress, 'course', course, 'score', score
    ) from public.employees where id = v_id
  );
end;
$$;

-- Replace bulk public certificate SELECT policy with exact-code verification RPC
drop policy if exists certificates_public_verify on public.certificates;

create or replace function public.verify_certificate(p_code text)
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
    'id', id,
    'code', code,
    'learner_name', learner_name,
    'course_title', course_title,
    'issued_at', issued_at,
    'verify_url', verify_url
  )
  from public.certificates
  where code = upper(trim(p_code))
  limit 1;
$$;

-- Replace signed_download_url without invalid storage.objects.signed_url column reference
create or replace function public.signed_download_url(p_entitlement_id uuid)
returns jsonb
language plpgsql
security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_path text;
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;

  select p.file_path into v_path
  from public.entitlements e
  join public.products p on p.id = e.product_id
  where e.id = p_entitlement_id and e.user_id = v_uid;

  if v_path is null then
    raise exception 'Entitlement not found or not owned';
  end if;

  return jsonb_build_object(
    'url', null,
    'path', v_path,
    'message', 'Use the signed-download Edge Function to generate a short-lived signed URL.'
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 2. Quiz security: hide correct_index from direct client table selects
-- ---------------------------------------------------------------------------
drop policy if exists quiz_questions_read on public.quiz_questions;
create policy quiz_questions_read on public.quiz_questions for select
  using (public.is_admin());

create or replace function public.get_quiz_questions(p_course_id uuid)
returns table (
  id uuid,
  question text,
  options jsonb,
  sort_order int
)
language sql
stable
security definer
set search_path = public
as $$
  select q.id, q.question, q.options, q.sort_order
  from public.quiz_questions q
  join public.courses c on c.id = q.course_id
  where q.course_id = p_course_id
    and (c.is_published = true or public.is_admin())
  order by q.sort_order;
$$;

-- Update submit_quiz_attempt to include explanations for review after grading
-- and enforce a sensible cooldown / attempt cap (max 10 attempts per course per day).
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

-- ---------------------------------------------------------------------------
-- 3. LMS Lessons & Trainer Portal tables
-- ---------------------------------------------------------------------------
create table if not exists public.course_lessons (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  module_index int not null default 1,
  title text not null,
  lesson_type text not null default 'video' check (lesson_type in ('video', 'pdf', 'reading', 'quiz')),
  duration_minutes int not null default 15,
  content_markdown text,
  video_url text,
  resource_path text,
  sort_order int not null default 0,
  created_at timestamptz not null default now()
);

create table if not exists public.course_trainers (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  trainer_id uuid not null references auth.users(id) on delete cascade,
  assigned_at timestamptz not null default now(),
  unique (course_id, trainer_id)
);

create table if not exists public.training_sessions (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  organization_id uuid references public.organizations(id) on delete set null,
  trainer_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  scheduled_at timestamptz not null,
  duration_minutes int not null default 90 check (duration_minutes > 0),
  meeting_url text,
  status text not null default 'scheduled' check (status in ('scheduled', 'completed', 'cancelled')),
  notes text,
  created_at timestamptz not null default now()
);

alter table public.course_lessons enable row level security;
alter table public.course_trainers enable row level security;
alter table public.training_sessions enable row level security;

drop policy if exists course_lessons_read on public.course_lessons;
create policy course_lessons_read on public.course_lessons for select
  using (
    public.is_admin()
    or exists (select 1 from public.enrollments e where e.course_id = course_lessons.course_id and e.user_id = auth.uid())
    or exists (select 1 from public.course_trainers ct where ct.course_id = course_lessons.course_id and ct.trainer_id = auth.uid())
  );

drop policy if exists course_lessons_admin on public.course_lessons;
create policy course_lessons_admin on public.course_lessons for all
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists course_trainers_read on public.course_trainers;
create policy course_trainers_read on public.course_trainers for select
  using (trainer_id = auth.uid() or public.is_admin());

drop policy if exists course_trainers_admin on public.course_trainers;
create policy course_trainers_admin on public.course_trainers for all
  using (public.is_admin()) with check (public.is_admin());

drop policy if exists training_sessions_trainer on public.training_sessions;
create policy training_sessions_trainer on public.training_sessions for all
  using (trainer_id = auth.uid() or public.is_admin())
  with check (trainer_id = auth.uid() or public.is_admin());

-- Trainer-scoped learner progress RPC (trainers only see learners in courses they are assigned to)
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
  where public.is_admin()
     or exists (
       select 1 from public.course_trainers ct
       where ct.course_id = e.course_id and ct.trainer_id = auth.uid()
     )
  order by e.enrolled_at desc;
$$;

-- ---------------------------------------------------------------------------
-- 4. Notifications & Email Outbox
-- ---------------------------------------------------------------------------
create table if not exists public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  title text not null,
  body text not null,
  category text not null default 'general',
  action_route text,
  is_read boolean not null default false,
  created_at timestamptz not null default now()
);

create table if not exists public.email_outbox (
  id uuid primary key default gen_random_uuid(),
  recipient_email text not null,
  template text not null,
  subject text not null,
  payload jsonb not null default '{}'::jsonb,
  status text not null default 'queued' check (status in ('queued', 'sent', 'failed', 'suppressed')),
  error_message text,
  created_at timestamptz not null default now(),
  sent_at timestamptz
);

alter table public.notifications enable row level security;
alter table public.email_outbox enable row level security;

drop policy if exists notifications_own on public.notifications;
create policy notifications_own on public.notifications for select
  using (user_id = auth.uid());

drop policy if exists notifications_update_own on public.notifications;
create policy notifications_update_own on public.notifications for update
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

drop policy if exists email_outbox_admin on public.email_outbox;
create policy email_outbox_admin on public.email_outbox for select
  using (public.is_admin());

-- ---------------------------------------------------------------------------
-- 5. Commerce, Payments & Idempotency
-- ---------------------------------------------------------------------------
alter table public.orders
  add column if not exists idempotency_key text unique;

create table if not exists public.payments (
  id uuid primary key default gen_random_uuid(),
  order_id uuid not null references public.orders(id) on delete cascade,
  user_id uuid references auth.users(id) on delete set null,
  provider text not null default 'sandbox',
  provider_ref text,
  idempotency_key text unique,
  amount numeric not null check (amount >= 0),
  currency text not null default 'MYR',
  status text not null default 'pending' check (status in ('pending', 'paid', 'failed', 'refunded')),
  sandbox boolean not null default true,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.payment_webhook_events (
  id uuid primary key default gen_random_uuid(),
  provider text not null,
  event_id text not null,
  order_id uuid references public.orders(id) on delete set null,
  payload jsonb not null default '{}'::jsonb,
  signature_valid boolean not null default false,
  processed_at timestamptz not null default now(),
  unique (provider, event_id)
);

alter table public.payments enable row level security;
alter table public.payment_webhook_events enable row level security;

drop policy if exists payments_own on public.payments;
create policy payments_own on public.payments for select
  using (user_id = auth.uid() or public.is_admin());

drop policy if exists webhook_events_admin on public.payment_webhook_events;
create policy webhook_events_admin on public.payment_webhook_events for select
  using (public.is_admin());

-- Drop 11-arg create_order from 0001_init.sql to avoid PostgREST PGRST203 overload ambiguity
drop function if exists public.create_order(text, text, text, numeric, numeric, numeric, numeric, numeric, text, text, jsonb);

-- Server-authoritative order creation: ignores client prices/discounts/status
-- and validates positive quantities, stock, coupons, and idempotency.
create or replace function public.create_order(
  p_customer_name text,
  p_customer_email text,
  p_coupon_code text,
  p_subtotal numeric,
  p_shipping numeric,
  p_tax numeric,
  p_discount numeric,
  p_amount numeric,
  p_currency text,
  p_status text,
  p_lines jsonb,
  p_idempotency_key text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
  v_display text;
  v_line jsonb;
  v_pid uuid;
  v_qty int;
  v_product record;
  v_has_phys boolean := false;
  v_names text[] := '{}';
  v_computed_lines jsonb := '[]'::jsonb;
  v_subtotal numeric := 0;
  v_shipping numeric := 0;
  v_discount numeric := 0;
  v_total numeric := 0;
  v_coupon record;
  v_existing jsonb;
  v_status text := 'pending';
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;
  if p_lines is null or jsonb_array_length(p_lines) = 0 then
    raise exception 'Cart is empty';
  end if;

  if p_idempotency_key is not null and length(trim(p_idempotency_key)) > 0 then
    select jsonb_build_object(
      'id', id,
      'display_id', display_id,
      'date', to_char(created_at, 'DD Mon YYYY'),
      'amount', amount,
      'status', status,
      'customer', customer_name,
      'type', type,
      'items', items,
      'lines', lines
    ) into v_existing
    from public.orders
    where idempotency_key = trim(p_idempotency_key)
      and user_id = v_uid;
    if v_existing is not null then
      return v_existing;
    end if;
  end if;

  for v_line in select * from jsonb_array_elements(p_lines)
  loop
    v_pid := (v_line->>'product_id')::uuid;
    v_qty := coalesce((v_line->>'qty')::int, 0);
    if v_qty <= 0 then
      raise exception 'Quantity must be positive';
    end if;

    select id, name, price, stock, is_digital into v_product
    from public.products
    where id = v_pid and is_active = true
    for update;

    if not found then
      raise exception 'Product unavailable';
    end if;
    if v_product.stock < v_qty then
      raise exception 'Insufficient stock for %', v_product.name;
    end if;
    if not v_product.is_digital then
      v_has_phys := true;
    end if;

    v_subtotal := v_subtotal + (v_product.price * v_qty);
    v_names := v_names || (v_product.name || ' x' || v_qty::text);
    v_computed_lines := v_computed_lines || jsonb_build_object(
      'product_id', v_product.id,
      'name', v_product.name,
      'qty', v_qty,
      'digital', v_product.is_digital,
      'price', v_product.price
    );

    update public.products set stock = stock - v_qty where id = v_pid;
  end loop;

  if v_has_phys then
    v_shipping := 15.0;
  end if;

  if p_coupon_code is not null and length(trim(p_coupon_code)) > 0 then
    select * into v_coupon
    from public.coupons
    where code = upper(trim(p_coupon_code))
      and is_active = true
      and (expires_at is null or expires_at > now());
    if not found then
      raise exception 'Coupon code is invalid or expired';
    end if;
    if v_subtotal < v_coupon.min_subtotal then
      raise exception 'Order subtotal does not meet coupon minimum';
    end if;
    if v_coupon.percent_off is not null then
      v_discount := round((v_subtotal * (v_coupon.percent_off / 100.0))::numeric, 2);
    else
      v_discount := v_coupon.fixed_off;
    end if;
    v_discount := least(v_subtotal, greatest(0, v_discount));
  end if;

  v_total := greatest(0, v_subtotal + v_shipping - v_discount);
  if v_total = 0 then
    v_status := 'paid';
  end if;

  v_id := gen_random_uuid();
  v_display := 'MA' || lpad(((extract(epoch from now())::bigint % 90000) + 10000)::text, 5, '0');

  insert into public.orders (
    id, display_id, user_id, customer_name, customer_email, status, type, items,
    lines, subtotal, shipping, tax, discount, amount, currency, coupon_code, idempotency_key
  ) values (
    v_id, v_display, v_uid, trim(p_customer_name), trim(p_customer_email),
    v_status,
    case when v_has_phys then 'physical' else 'digital' end,
    array_to_string(v_names, ', '),
    v_computed_lines, v_subtotal, v_shipping, 0, v_discount, v_total,
    coalesce(nullif(trim(p_currency), ''), 'MYR'),
    nullif(upper(trim(coalesce(p_coupon_code, ''))), ''),
    nullif(trim(coalesce(p_idempotency_key, '')), '')
  );

  if v_status = 'paid' then
    insert into public.entitlements (user_id, product_id, order_id, name, file_meta)
    select v_uid, (l->>'product_id')::uuid, v_id, l->>'name', 'Digital download'
    from jsonb_array_elements(v_computed_lines) l
    where (l->>'digital')::boolean = true
    on conflict (user_id, product_id) do nothing;
  end if;

  insert into public.notifications (user_id, title, body, category, action_route)
  values (
    v_uid,
    'Order ' || v_display || ' created',
    case when v_status = 'paid' then 'Your digital order is ready.' else 'Awaiting payment confirmation.' end,
    'commerce',
    '/orders'
  );

  return (
    select jsonb_build_object(
      'id', id,
      'display_id', display_id,
      'date', to_char(created_at, 'DD Mon YYYY'),
      'amount', amount,
      'status', status,
      'customer', customer_name,
      'type', type,
      'items', items,
      'lines', lines
    ) from public.orders where id = v_id
  );
end;
$$;

-- Sandbox payment completion RPC (never usable if payments_sandbox flag is false)
create or replace function public.record_sandbox_payment(
  p_order_id uuid,
  p_outcome text default 'paid'
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_order record;
  v_sandbox_allowed boolean;
  v_next_status text;
  v_pay_id uuid;
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;

  select coalesce((value #>> '{}')::boolean, true) into v_sandbox_allowed
  from public.feature_flags
  where key = 'payments_sandbox';
  if coalesce(v_sandbox_allowed, true) = false then
    raise exception 'Sandbox payments are disabled';
  end if;

  select * into v_order from public.orders where id = p_order_id and user_id = v_uid for update;
  if not found then
    raise exception 'Order not found';
  end if;
  if v_order.status <> 'pending' then
    raise exception 'Order is already %', v_order.status;
  end if;

  if p_outcome not in ('paid', 'failed') then
    raise exception 'Invalid sandbox outcome';
  end if;

  v_next_status := p_outcome;

  if v_next_status = 'failed' then
    -- Restore reserved stock on failed sandbox payment
    update public.products p
    set stock = p.stock + coalesce((l->>'qty')::int, 0)
    from jsonb_array_elements(v_order.lines) l
    where p.id = (l->>'product_id')::uuid;
  end if;

  insert into public.payments (order_id, user_id, provider, provider_ref, amount, currency, status, sandbox)
  values (v_order.id, v_uid, 'sandbox', 'SBX-' || substring(v_order.id::text from 1 for 8), v_order.amount, v_order.currency, v_next_status, true)
  returning id into v_pay_id;

  update public.orders
  set status = v_next_status,
      payment_provider = 'sandbox',
      payment_reference = v_pay_id::text,
      updated_at = now()
  where id = v_order.id;

  if v_next_status = 'paid' then
    insert into public.entitlements (user_id, product_id, order_id, name, file_meta)
    select v_uid, (l->>'product_id')::uuid, v_order.id, l->>'name', 'Digital download'
    from jsonb_array_elements(v_order.lines) l
    where (l->>'digital')::boolean = true
    on conflict (user_id, product_id) do nothing;

    insert into public.email_outbox (recipient_email, template, subject, payload)
    values (
      coalesce(v_order.customer_email, ''),
      'order_confirmation',
      'MT Alchemy Order ' || coalesce(v_order.display_id, ''),
      jsonb_build_object('order_id', v_order.id, 'amount', v_order.amount, 'sandbox', true)
    );
  end if;

  insert into public.audit_log (actor_id, action, target_id, detail)
  values (v_uid, 'sandbox_payment_' || v_next_status, v_order.id::text, jsonb_build_object('amount', v_order.amount));

  return (
    select jsonb_build_object(
      'id', id,
      'display_id', display_id,
      'date', to_char(created_at, 'DD Mon YYYY'),
      'amount', amount,
      'status', status,
      'customer', customer_name,
      'type', type,
      'items', items,
      'lines', lines
    ) from public.orders where id = v_order.id
  );
end;
$$;

-- ---------------------------------------------------------------------------
-- 6. Storage buckets & policies (guarded for Supabase Storage schema)
-- ---------------------------------------------------------------------------
do $$
begin
  if exists (select 1 from information_schema.tables where table_schema = 'storage' and table_name = 'buckets') then
    insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
    values
      ('avatars', 'avatars', false, 2097152, array['image/png', 'image/jpeg', 'image/webp']),
      ('course-materials', 'course-materials', false, 52428800, array['application/pdf', 'video/mp4', 'image/png', 'image/jpeg']),
      ('digital-products', 'digital-products', false, 52428800, array['application/pdf', 'application/zip']),
      ('certificates', 'certificates', false, 5242880, array['application/pdf', 'image/png']),
      ('public-assets', 'public-assets', true, 10485760, array['image/png', 'image/jpeg', 'image/webp', 'image/svg+xml'])
    on conflict (id) do nothing;
  end if;
exception when insufficient_privilege then
  null;
end $$;

do $$
begin
  if exists (select 1 from information_schema.tables where table_schema = 'storage' and table_name = 'objects') then
    drop policy if exists avatars_own_rw on storage.objects;
    create policy avatars_own_rw on storage.objects for all
      using (bucket_id = 'avatars' and auth.uid()::text = (storage.foldername(name))[1])
      with check (bucket_id = 'avatars' and auth.uid()::text = (storage.foldername(name))[1]);

    drop policy if exists public_assets_read on storage.objects;
    create policy public_assets_read on storage.objects for select
      using (bucket_id = 'public-assets');

    drop policy if exists public_assets_admin on storage.objects;
    create policy public_assets_admin on storage.objects for all
      using (bucket_id = 'public-assets' and public.is_admin())
      with check (bucket_id = 'public-assets' and public.is_admin());

    drop policy if exists course_materials_admin on storage.objects;
    create policy course_materials_admin on storage.objects for all
      using (bucket_id = 'course-materials' and public.is_admin())
      with check (bucket_id = 'course-materials' and public.is_admin());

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
            where (cl.video_url = name or cl.resource_path = name)
              and e.user_id = auth.uid()
          )
          or exists (
            select 1
            from public.course_lessons cl
            join public.course_trainers ct on ct.course_id = cl.course_id
            where (cl.video_url = name or cl.resource_path = name)
              and ct.trainer_id = auth.uid()
          )
        )
      );

    drop policy if exists digital_products_admin on storage.objects;
    create policy digital_products_admin on storage.objects for all
      using (bucket_id = 'digital-products' and public.is_admin())
      with check (bucket_id = 'digital-products' and public.is_admin());
  end if;
exception when insufficient_privilege then
  null;
end $$;

-- ---------------------------------------------------------------------------
-- 7. Indexes & Realtime publication
-- ---------------------------------------------------------------------------
create index if not exists idx_enrollments_user on public.enrollments(user_id);
create index if not exists idx_enrollments_course on public.enrollments(course_id);
create index if not exists idx_orders_user_created on public.orders(user_id, created_at desc);
create index if not exists idx_orders_org_created on public.orders(organization_id, created_at desc);
create index if not exists idx_employees_org on public.employees(organization_id);
create index if not exists idx_assignments_org on public.course_assignments(organization_id);
create index if not exists idx_notifications_user_unread on public.notifications(user_id, is_read, created_at desc);
create index if not exists idx_audit_log_created on public.audit_log(created_at desc);

insert into public.feature_flags (key, value, description) values
  ('payments_sandbox', 'true', 'Allow sandbox checkout completion in non-production'),
  ('realtime_enabled', 'true', 'Enable Supabase Realtime subscriptions')
on conflict (key) do nothing;

grant execute on function public.is_org_manager(uuid) to authenticated;
grant execute on function public.deactivate_own_account() to authenticated;
grant execute on function public.get_quiz_questions(uuid) to anon, authenticated;
grant execute on function public.verify_certificate(text) to anon, authenticated;
grant execute on function public.trainer_assigned_learners() to authenticated;
grant execute on function public.create_order(text, text, text, numeric, numeric, numeric, numeric, numeric, text, text, jsonb, text) to authenticated;
grant execute on function public.record_sandbox_payment(uuid, text) to authenticated;

do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    begin alter publication supabase_realtime add table public.enrollments; exception when duplicate_object then null; end;
    begin alter publication supabase_realtime add table public.orders; exception when duplicate_object then null; end;
    begin alter publication supabase_realtime add table public.notifications; exception when duplicate_object then null; end;
    begin alter publication supabase_realtime add table public.employees; exception when duplicate_object then null; end;
    begin alter publication supabase_realtime add table public.course_assignments; exception when duplicate_object then null; end;
  end if;
end $$;
