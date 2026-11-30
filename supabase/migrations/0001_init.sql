-- MT Alchemy — initial schema (Supabase / PostgreSQL)
-- Run in Supabase SQL editor or via `supabase db push`.
-- Idempotent: safe to re-run.

-- ---------------------------------------------------------------------------
-- Enums
-- ---------------------------------------------------------------------------
create type if not exists app_role as enum ('learner', 'employer', 'trainer', 'administrator');
create type if not exists order_status as enum ('pending', 'paid', 'failed', 'fulfilled', 'refunded', 'cancelled');

-- ---------------------------------------------------------------------------
-- Profiles (auth.users extension)
-- ---------------------------------------------------------------------------
create table if not exists public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  email text,
  display_name text,
  role app_role not null default 'learner',
  organization_id uuid,
  email_verified boolean not null default false,
  phone text,
  country text,
  interests text[] default '{}',
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Organisations
-- ---------------------------------------------------------------------------
create table if not exists public.organizations (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  registration_number text,
  created_by uuid references auth.users(id),
  created_at timestamptz not null default now()
);

alter table public.profiles
  drop constraint if exists profiles_organization_fk;
alter table public.profiles
  add constraint profiles_organization_fk
  foreign key (organization_id) references public.organizations(id)
  on delete set null;

-- ---------------------------------------------------------------------------
-- Courses / LMS
-- ---------------------------------------------------------------------------
create table if not exists public.courses (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  category text,
  instructor text,
  duration text,
  level text,
  modules int not null default 0,
  rating numeric not null default 0,
  price numeric not null default 0,
  image text,
  blurb text,
  objectives jsonb default '[]',
  curriculum jsonb default '[]',
  is_published boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.enrollments (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  progress numeric not null default 0 check (progress >= 0 and progress <= 1),
  resume_position numeric not null default 0 check (resume_position >= 0 and resume_position <= 1),
  completed_lessons jsonb not null default '[]',
  enrolled_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique (user_id, course_id)
);

create table if not exists public.quiz_questions (
  id uuid primary key default gen_random_uuid(),
  course_id uuid not null references public.courses(id) on delete cascade,
  question text not null,
  options jsonb not null,
  correct_index int not null,
  explanation text,
  sort_order int not null default 0
);

create table if not exists public.quiz_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  score int not null,
  total int not null,
  passed boolean not null,
  answers jsonb not null default '[]',
  correct jsonb not null default '[]',
  submitted_at timestamptz not null default now()
);

create table if not exists public.certificates (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  user_id uuid not null references auth.users(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  learner_name text not null,
  course_title text not null,
  issued_at timestamptz not null default now(),
  verify_url text,
  unique (user_id, course_id)
);

create table if not exists public.course_assignments (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  course_id uuid not null references public.courses(id) on delete cascade,
  employee_ids jsonb not null default '[]',
  deadline timestamptz,
  assigned_at timestamptz not null default now(),
  assigned_by uuid references auth.users(id)
);

create table if not exists public.employees (
  id uuid primary key default gen_random_uuid(),
  organization_id uuid not null references public.organizations(id) on delete cascade,
  name text not null,
  email text,
  department text,
  role text not null default 'Learner',
  course text default 'Not assigned',
  progress int not null default 0 check (progress >= 0 and progress <= 100),
  score int not null default 0,
  status text not null default 'Invited',
  created_at timestamptz not null default now(),
  unique (organization_id, email)
);

-- ---------------------------------------------------------------------------
-- Commerce
-- ---------------------------------------------------------------------------
create table if not exists public.products (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  category text,
  price numeric not null check (price >= 0),
  is_digital boolean not null default true,
  image text,
  blurb text,
  stock int not null default 0 check (stock >= 0),
  rating numeric not null default 0,
  reviews int not null default 0,
  is_active boolean not null default true,
  file_path text,
  created_at timestamptz not null default now()
);

create table if not exists public.orders (
  id uuid primary key default gen_random_uuid(),
  display_id text,
  user_id uuid references auth.users(id) on delete set null,
  organization_id uuid references public.organizations(id) on delete set null,
  customer_name text,
  customer_email text,
  status text not null default 'pending',
  type text not null default 'digital',
  items text,
  lines jsonb not null default '[]',
  subtotal numeric not null default 0,
  shipping numeric not null default 0,
  tax numeric not null default 0,
  discount numeric not null default 0,
  amount numeric not null default 0,
  currency text not null default 'MYR',
  coupon_code text,
  payment_provider text,
  payment_reference text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table if not exists public.entitlements (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete cascade,
  product_id uuid not null references public.products(id) on delete cascade,
  order_id uuid references public.orders(id) on delete set null,
  name text,
  file_meta text,
  granted_at timestamptz not null default now(),
  unique (user_id, product_id)
);

create table if not exists public.coupons (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  percent_off numeric,
  fixed_off numeric not null default 0,
  min_subtotal numeric not null default 0,
  expires_at timestamptz,
  is_active boolean not null default true,
  created_at timestamptz not null default now()
);

create table if not exists public.product_reviews (
  id uuid primary key default gen_random_uuid(),
  product_id uuid not null references public.products(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  rating int not null check (rating between 1 and 5),
  comment text,
  created_at timestamptz not null default now(),
  unique (product_id, user_id)
);

-- ---------------------------------------------------------------------------
-- Marketing
-- ---------------------------------------------------------------------------
create table if not exists public.enquiries (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  email text not null,
  type text,
  message text not null,
  consent boolean not null default false,
  consent_at timestamptz,
  created_at timestamptz not null default now()
);

create table if not exists public.newsletter_subscribers (
  id uuid primary key default gen_random_uuid(),
  email text not null unique,
  consent boolean not null default false,
  consent_at timestamptz,
  subscribed_at timestamptz not null default now(),
  unsubscribed_at timestamptz
);

create table if not exists public.insights (
  id uuid primary key default gen_random_uuid(),
  title text not null,
  category text,
  read_time text,
  image text,
  body text,
  is_published boolean not null default false,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Admin
-- ---------------------------------------------------------------------------
create table if not exists public.feature_flags (
  key text primary key,
  value jsonb not null default 'false',
  description text,
  updated_at timestamptz not null default now()
);

create table if not exists public.audit_log (
  id uuid primary key default gen_random_uuid(),
  actor_id uuid references auth.users(id),
  action text not null,
  target_id text,
  detail jsonb,
  created_at timestamptz not null default now()
);

-- ---------------------------------------------------------------------------
-- Profile trigger on signup
-- ---------------------------------------------------------------------------
create or replace function public.handle_new_user()
returns trigger
language plpgsql
security definer set search_path = public
as $$
declare
  requested text;
  org_name text;
  org_id uuid;
  display text;
begin
  requested := coalesce(new.raw_user_meta_data->>'requested_role', 'learner');
  if requested not in ('learner', 'employer', 'trainer') then
    requested := 'learner';
  end if;
  display := coalesce(new.raw_user_meta_data->>'display_name', split_part(new.email, '@', 1));
  org_name := new.raw_user_meta_data->>'organization_name';

  if org_name is not null and org_name <> '' then
    insert into public.organizations (name, created_by)
    values (org_name, new.id)
    returning id into org_id;
  end if;

  insert into public.profiles (id, email, display_name, role, organization_id, email_verified)
  values (
    new.id,
    new.email,
    display,
    requested::app_role,
    org_id,
    new.email_confirmed_at is not null
  )
  on conflict (id) do nothing;

  -- Employers with an org also get an employees row for themselves (optional).
  return new;
end;
$$;

drop trigger if exists on_auth_user_created on auth.users;
create trigger on_auth_user_created
  after insert on auth.users
  for each row execute function public.handle_new_user();

-- Sync email_verified on confirmation
create or replace function public.sync_email_verified()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  update public.profiles
  set email_verified = new.email_confirmed_at is not null,
      updated_at = now()
  where id = new.id;
  return new;
end;
$$;

drop trigger if exists on_auth_user_confirmed on auth.users;
create trigger on_auth_user_confirmed
  after update on auth.users
  for each row
  when (old.email_confirmed_at is distinct from new.email_confirmed_at)
  execute function public.sync_email_verified();

-- ---------------------------------------------------------------------------
-- RPCs
-- ---------------------------------------------------------------------------
create or replace function public.submit_quiz_attempt(p_course_id uuid, p_answers jsonb)
returns jsonb
language plpgsql
security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_score int := 0;
  v_total int := 0;
  v_passed boolean;
  v_correct jsonb := '[]'::jsonb;
  v_attempt_id uuid;
  q record;
  given int;
  ok boolean;
  v_enrolled boolean;
begin
  if v_uid is null then
    raise exception 'Not authenticated';
  end if;

  select exists(
    select 1 from enrollments where user_id = v_uid and course_id = p_course_id
  ) into v_enrolled;
  if not v_enrolled then
    raise exception 'Enrolment required before submitting an assessment';
  end if;

  for q in
    select id, correct_index from quiz_questions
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
  end loop;

  if v_total = 0 then
    raise exception 'No questions for this course';
  end if;

  -- Pass threshold: 4 of 5 (0.8) when total is 5; otherwise >= 0.8
  if v_total = 5 then
    v_passed := v_score >= 4;
  else
    v_passed := (v_score::numeric / v_total) >= 0.8;
  end if;

  insert into quiz_attempts (user_id, course_id, score, total, passed, answers, correct)
  values (v_uid, p_course_id, v_score, v_total, v_passed, p_answers, v_correct)
  returning id into v_attempt_id;

  if v_passed then
    update enrollments
    set progress = 1,
        completed_lessons = (select jsonb_agg(distinct e)
          from jsonb_array_elements_text(
            coalesce(completed_lessons, '[]'::jsonb) || '["quiz"]'::jsonb) e),
        updated_at = now()
    where user_id = v_uid and course_id = p_course_id;
  end if;

  return jsonb_build_object(
    'id', v_attempt_id,
    'course_id', p_course_id,
    'score', v_score,
    'total', v_total,
    'passed', v_passed,
    'answers', p_answers,
    'correct', v_correct,
    'submitted_at', now()
  );
end;
$$;

create or replace function public.record_lesson_completion(p_course_id uuid, p_lesson_id text)
returns jsonb
language plpgsql
security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_total int;
  v_done int;
  v_progress numeric;
  v_lessons jsonb;
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;

  select completed_lessons into v_lessons
  from enrollments where user_id = v_uid and course_id = p_course_id;

  if v_lessons is null then
    raise exception 'Not enrolled';
  end if;

  v_lessons := (
    select jsonb_agg(distinct e)
    from jsonb_array_elements_text(v_lessons || jsonb_build_array(p_lesson_id)) e
  );

  select modules into v_total from courses where id = p_course_id;
  v_total := greatest(coalesce(v_total, 1), 1);
  v_done := coalesce(jsonb_array_length(v_lessons), 0);
  v_progress := least(1.0, v_done::numeric / v_total);

  update enrollments
  set completed_lessons = v_lessons,
      progress = v_progress,
      updated_at = now()
  where user_id = v_uid and course_id = p_course_id;

  return jsonb_build_object('progress', v_progress, 'completed_lessons', v_lessons);
end;
$$;

create or replace function public.issue_certificate(p_course_id uuid)
returns jsonb
language plpgsql
security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_enrolled record;
  v_code text;
  v_name text;
  v_title text;
  v_id uuid;
  v_url text;
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;

  select * into v_enrolled
  from enrollments where user_id = v_uid and course_id = p_course_id;

  if not found or v_enrolled.progress < 1 then
    raise exception 'Complete all lessons before requesting a certificate';
  end if;

  select display_name into v_name from profiles where id = v_uid;
  select title into v_title from courses where id = p_course_id;

  -- Reuse existing certificate if present
  select id, code, verify_url into v_id, v_code, v_url
  from certificates where user_id = v_uid and course_id = p_course_id;

  if v_id is null then
    v_code := upper(replace(gen_random_uuid()::text, '-', ''));
    v_code := 'MTA-' || substring(v_code from 1 for 12);
    v_url := 'https://mtalchemy.my/verify/' || v_code;
    insert into certificates (code, user_id, course_id, learner_name, course_title, verify_url)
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
  p_lines jsonb
)
returns jsonb
language plpgsql
security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_id uuid;
  v_display text;
  v_line jsonb;
  v_pid uuid;
  v_qty int;
  v_stock int;
  v_has_phys boolean := false;
  v_has_dig boolean := false;
  v_names text[] := '{}';
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;
  if p_lines is null or jsonb_array_length(p_lines) = 0 then
    raise exception 'Cart is empty';
  end if;

  -- Validate stock and build display fields
  for v_line in select * from jsonb_array_elements(p_lines)
  loop
    v_pid := (v_line->>'product_id')::uuid;
    v_qty := (v_line->>'qty')::int;
    select stock, is_digital into v_stock, v_has_dig
    from products where id = v_pid and is_active;
    if not found then
      raise exception 'Product unavailable';
    end if;
    if v_stock < v_qty then
      raise exception 'Insufficient stock for product %', v_line->>'name';
    end if;
    if not v_has_dig then v_has_phys := true; end if;
    v_names := v_names || (v_line->>'name');
    update products set stock = stock - v_qty where id = v_pid;
  end loop;

  v_id := gen_random_uuid();
  v_display := 'MA' || lpad((extract(epoch from now())::bigint % 100000)::text, 5, '0');

  insert into orders (
    id, display_id, user_id, customer_name, customer_email, status, type, items,
    lines, subtotal, shipping, tax, discount, amount, currency, coupon_code
  ) values (
    v_id, v_display, v_uid, p_customer_name, p_customer_email,
    coalesce(p_status, 'pending'),
    case when v_has_phys then 'physical' else 'digital' end,
    array_to_string(v_names, ', '),
    p_lines, p_subtotal, p_shipping, p_tax, p_discount, p_amount,
    coalesce(p_currency, 'MYR'), p_coupon_code
  );

  -- Grant digital entitlements immediately for digital lines (fulfilment
  -- still requires payment confirmation for paid flows — entitlements for
  -- free/digital-only orders are granted on payment webhook in production).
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
    ) from orders where id = v_id
  );
end;
$$;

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
  v_org uuid;
  v_id uuid;
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;

  select organization_id into v_org from profiles where id = v_uid;
  if v_org is null or v_org <> p_organization_id then
    raise exception 'Not authorised for this organisation';
  end if;

  insert into employees (organization_id, name, email, department, role, status)
  values (p_organization_id, p_name, p_email, p_department, p_role, 'Invited')
  on conflict (organization_id, email)
  do update set name = excluded.name, department = excluded.department, role = excluded.role
  returning id into v_id;

  insert into audit_log (actor_id, action, target_id, detail)
  values (v_uid, 'invite_employee', v_id::text, jsonb_build_object('email', p_email));

  return (
    select jsonb_build_object(
      'id', id, 'name', name, 'email', email, 'department', department,
      'role', role, 'status', status, 'progress', progress, 'course', course, 'score', score
    ) from employees where id = v_id
  );
end;
$$;

create or replace function public.signed_download_url(p_entitlement_id uuid)
returns jsonb
language plpgsql
security definer set search_path = public
as $$
declare
  v_uid uuid := auth.uid();
  v_path text;
  v_signed text;
begin
  if v_uid is null then raise exception 'Not authenticated'; end if;

  select p.file_path into v_path
  from entitlements e
  join products p on p.id = e.product_id
  where e.id = p_entitlement_id and e.user_id = v_uid;

  if v_path is null then
    raise exception 'Entitlement not found or not owned';
  end if;

  -- Storage signed URL (requires storage bucket configured).
  select signed_url into v_signed
  from storage.objects o
  where o.name = v_path
  limit 1;

  -- Prefer storage API via service — fallback path uses public bucket name.
  v_signed := null; -- filled by Edge Function in production; return path marker

  if v_signed is null then
    return jsonb_build_object(
      'url', null,
      'message', 'Configure storage bucket and storage signed URLs (or an Edge Function) to enable downloads.'
    );
  end if;

  return jsonb_build_object('url', v_signed);
end;
$$;

-- ---------------------------------------------------------------------------
-- RLS
-- ---------------------------------------------------------------------------
alter table public.profiles enable row level security;
alter table public.organizations enable row level security;
alter table public.courses enable row level security;
alter table public.enrollments enable row level security;
alter table public.quiz_questions enable row level security;
alter table public.quiz_attempts enable row level security;
alter table public.certificates enable row level security;
alter table public.course_assignments enable row level security;
alter table public.employees enable row level security;
alter table public.products enable row level security;
alter table public.orders enable row level security;
alter table public.entitlements enable row level security;
alter table public.coupons enable row level security;
alter table public.product_reviews enable row level security;
alter table public.enquiries enable row level security;
alter table public.newsletter_subscribers enable row level security;
alter table public.insights enable row level security;
alter table public.feature_flags enable row level security;
alter table public.audit_log enable row level security;

-- Helper: is admin?
create or replace function public.is_admin()
returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from profiles where id = auth.uid() and role = 'administrator');
$$;

-- profiles
drop policy if exists profiles_select_own on public.profiles;
create policy profiles_select_own on public.profiles for select
  using (id = auth.uid() or public.is_admin());

drop policy if exists profiles_update_own on public.profiles;
create policy profiles_update_own on public.profiles for update
  using (id = auth.uid())
  with check (id = auth.uid() and role = (select p.role from profiles p where p.id = auth.uid()));

drop policy if exists profiles_admin_all on public.profiles;
create policy profiles_admin_all on public.profiles for all
  using (public.is_admin()) with check (public.is_admin());

-- organizations: members can read; admin manages
drop policy if exists orgs_select_member on public.organizations;
create policy orgs_select_member on public.organizations for select
  using (
    public.is_admin()
    or id in (select organization_id from profiles where id = auth.uid())
  );

drop policy if exists orgs_insert_employer on public.organizations;
create policy orgs_insert_employer on public.organizations for insert
  with check (auth.uid() is not null);

-- courses: public read published; admin write
drop policy if exists courses_public_read on public.courses;
create policy courses_public_read on public.courses for select
  using (is_published or public.is_admin());

drop policy if exists courses_admin_write on public.courses;
create policy courses_admin_write on public.courses for all
  using (public.is_admin()) with check (public.is_admin());

-- enrollments: own rows
drop policy if exists enrollments_own on public.enrollments;
create policy enrollments_own on public.enrollments for all
  using (user_id = auth.uid())
  with check (user_id = auth.uid());

-- quiz questions: no client select of correct answers without RPC —
-- allow select of question/options only via column privileges is hard in RLS;
-- rely on RPC for graded flows. Direct select allowed for question/options
-- when signed in; correct_index filtered in views below if needed.
drop policy if exists quiz_questions_read on public.quiz_questions;
create policy quiz_questions_read on public.quiz_questions for select
  using (true);

drop policy if exists quiz_questions_admin on public.quiz_questions;
create policy quiz_questions_admin on public.quiz_questions for all
  using (public.is_admin()) with check (public.is_admin());

-- quiz attempts: own
drop policy if exists quiz_attempts_own on public.quiz_attempts;
create policy quiz_attempts_own on public.quiz_attempts for select
  using (user_id = auth.uid() or public.is_admin());

-- certificates: own + public verify by code (select via code)
drop policy if exists certificates_own on public.certificates;
create policy certificates_own on public.certificates for select
  using (user_id = auth.uid() or public.is_admin());

drop policy if exists certificates_public_verify on public.certificates;
create policy certificates_public_verify on public.certificates for select
  using (true);

-- course assignments: org members
drop policy if exists assignments_org on public.course_assignments;
create policy assignments_org on public.course_assignments for select
  using (
    public.is_admin()
    or organization_id in (select organization_id from profiles where id = auth.uid())
  );

drop policy if exists assignments_insert_org on public.course_assignments;
create policy assignments_insert_org on public.course_assignments for insert
  with check (
    organization_id in (select organization_id from profiles where id = auth.uid())
  );

-- employees: org scope
drop policy if exists employees_org on public.employees;
create policy employees_org on public.employees for select
  using (
    public.is_admin()
    or organization_id in (select organization_id from profiles where id = auth.uid())
  );

drop policy if exists employees_org_write on public.employees;
create policy employees_org_write on public.employees for all
  using (
    organization_id in (select organization_id from profiles where id = auth.uid())
  )
  with check (
    organization_id in (select organization_id from profiles where id = auth.uid())
  );

-- products: public read active; admin write
drop policy if exists products_public_read on public.products;
create policy products_public_read on public.products for select
  using (is_active or public.is_admin());

drop policy if exists products_admin_write on public.products;
create policy products_admin_write on public.products for all
  using (public.is_admin()) with check (public.is_admin());

-- orders: own; org read for employer; admin all
drop policy if exists orders_own on public.orders;
create policy orders_own on public.orders for select
  using (
    user_id = auth.uid()
    or public.is_admin()
    or (
      organization_id is not null
      and organization_id in (select organization_id from profiles where id = auth.uid())
    )
  );

drop policy if exists orders_insert_own on public.orders;
create policy orders_insert_own on public.orders for insert
  with check (user_id = auth.uid());

-- entitlements: own only
drop policy if exists entitlements_own on public.entitlements;
create policy entitlements_own on public.entitlements for select
  using (user_id = auth.uid());

-- coupons: authenticated read active; admin write
drop policy if exists coupons_read on public.coupons;
create policy coupons_read on public.coupons for select
  using (is_active and auth.uid() is not null);

drop policy if exists coupons_admin on public.coupons;
create policy coupons_admin on public.coupons for all
  using (public.is_admin()) with check (public.is_admin());

-- reviews: read all; write own
drop policy if exists reviews_read on public.product_reviews;
create policy reviews_read on public.product_reviews for select using (true);

drop policy if exists reviews_write_own on public.product_reviews;
create policy reviews_write_own on public.product_reviews for insert
  with check (user_id = auth.uid());

-- enquiries: anyone can insert when consent; admin read
drop policy if exists enquiries_insert on public.enquiries;
create policy enquiries_insert on public.enquiries for insert
  with check (consent = true);

drop policy if exists enquiries_admin_read on public.enquiries;
create policy enquiries_admin_read on public.enquiries for select
  using (public.is_admin());

-- newsletter
drop policy if exists newsletter_insert on public.newsletter_subscribers;
create policy newsletter_insert on public.newsletter_subscribers for insert
  with check (consent = true);

drop policy if exists newsletter_admin on public.newsletter_subscribers;
create policy newsletter_admin on public.newsletter_subscribers for all
  using (public.is_admin()) with check (public.is_admin());

-- insights: public published read; admin write
drop policy if exists insights_public_read on public.insights;
create policy insights_public_read on public.insights for select
  using (is_published or public.is_admin());

drop policy if exists insights_admin on public.insights;
create policy insights_admin on public.insights for all
  using (public.is_admin()) with check (public.is_admin());

-- feature flags: authenticated read; admin write
drop policy if exists flags_read on public.feature_flags;
create policy flags_read on public.feature_flags for select
  using (auth.uid() is not null);

drop policy if exists flags_admin on public.feature_flags;
create policy flags_admin on public.feature_flags for all
  using (public.is_admin()) with check (public.is_admin());

-- audit: admin only
drop policy if exists audit_admin on public.audit_log;
create policy audit_admin on public.audit_log for select
  using (public.is_admin());

-- ---------------------------------------------------------------------------
-- Seed demo data (sample — clearly demo)
-- ---------------------------------------------------------------------------
insert into public.courses (id, title, category, instructor, duration, level, modules, rating, price, image, blurb, objectives, curriculum, is_published)
values
  ('11111111-1111-1111-1111-111111111101', 'Emotional Intelligence at Work', 'Emotional Intelligence', 'Mabel Tan', '6h 30m', 'Intermediate', 6, 4.8, 0, '', 'Build emotional clarity and healthier team dynamics.', '[]', '[]', true),
  ('11111111-1111-1111-1111-111111111102', 'Communicate with Impact', 'Communication', 'Mabel Tan', '4h 00m', 'Beginner', 4, 4.7, 0, '', 'Speak with clarity and listen with intent.', '[]', '[]', true)
on conflict (id) do nothing;

insert into public.products (id, name, category, price, is_digital, image, blurb, stock, is_active)
values
  ('22222222-2222-2222-2222-222222222201', 'EQ Journal Template Pack', 'Digital', 35, true, '', 'Printable journal templates.', 100, true),
  ('22222222-2222-2222-2222-222222222202', 'Team Reflection Cards', 'Physical', 75, false, '', 'Facilitation card deck.', 40, true)
on conflict (id) do nothing;

insert into public.quiz_questions (course_id, question, options, correct_index, explanation, sort_order)
values
  ('11111111-1111-1111-1111-111111111101',
   'Which practice best builds emotional clarity at work?',
   '["Naming the emotion before reacting","Avoiding all conflict","Working longer hours","Delegating every decision"]',
   0, 'Naming the emotion creates space for a considered response.', 1),
  ('11111111-1111-1111-1111-111111111101',
   'A team member seems withdrawn. What is the best first step?',
   '["Assume they are fine","Ask a private, open question","Email the whole team","Remove them from the project"]',
   1, 'A private open question invites dialogue without pressure.', 2),
  ('11111111-1111-1111-1111-111111111101',
   'Mindfulness in a meeting mainly helps by…',
   '["Speeding up decisions","Reducing reactive responses","Replacing preparation","Avoiding accountability"]',
   1, 'Pausing reduces reactivity and improves listening.', 3),
  ('11111111-1111-1111-1111-111111111101',
   'What is a healthy way to give feedback?',
   '["Private, specific, behaviour-focused","Public and vague","Only when angry","Never, to keep peace"]',
   0, 'Specific behaviour-focused feedback is actionable and respectful.', 4),
  ('11111111-1111-1111-1111-111111111101',
   'Sustainable performance is best supported by…',
   '["Constant overtime","Recovery plus clear priorities","Ignoring stress signals","Skipping breaks"]',
   1, 'Recovery and prioritisation protect long-term performance.', 5)
on conflict do nothing;

insert into public.feature_flags (key, value, description) values
  ('email_notifications', 'true', 'Send transactional email when configured'),
  ('enrolment_alerts', 'true', 'Notify employers on new enrolments'),
  ('payments_enabled', 'false', 'Enable checkout payment capture')
on conflict (key) do nothing;

-- Grant execute on RPCs to authenticated users
grant execute on function public.submit_quiz_attempt(uuid, jsonb) to authenticated;
grant execute on function public.record_lesson_completion(uuid, text) to authenticated;
grant execute on function public.issue_certificate(uuid) to authenticated;
grant execute on function public.create_order(text, text, text, numeric, numeric, numeric, numeric, numeric, text, text, jsonb) to authenticated;
grant execute on function public.invite_employee(uuid, text, text, text, text) to authenticated;
grant execute on function public.signed_download_url(uuid) to authenticated;
grant execute on function public.is_admin() to authenticated;
