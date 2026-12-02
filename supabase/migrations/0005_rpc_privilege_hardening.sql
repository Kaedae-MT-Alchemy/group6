-- MT Alchemy (Alchemy360) — Phase 6 Strict RPC Execution Privilege Lockdown
-- Builds idempotently on 0001_init.sql through 0004_phase5_security_hardening.sql.
-- Explicitly revokes PostgreSQL default PUBLIC and anon execution privileges from
-- every sensitive RPC and trigger function so only intended roles may execute them.

-- ---------------------------------------------------------------------------
-- 1. Revoke ALL from PUBLIC & anon on authenticated-only RPCs
-- ---------------------------------------------------------------------------
revoke all on function public.is_admin() from public, anon;
revoke all on function public.is_org_manager(uuid) from public, anon;
revoke all on function public.is_assigned_trainer(uuid) from public, anon;
revoke all on function public.deactivate_own_account() from public, anon;
revoke all on function public.invite_employee(uuid, text, text, text, text) from public, anon;
revoke all on function public.signed_download_url(uuid) from public, anon;
revoke all on function public.submit_quiz_attempt(uuid, jsonb) from public, anon;
revoke all on function public.report_lesson_watch(uuid, text, numeric, int) from public, anon;
revoke all on function public.record_lesson_completion(uuid, text, numeric) from public, anon;
revoke all on function public.issue_certificate(uuid) from public, anon;
revoke all on function public.trainer_assigned_learners() from public, anon;
revoke all on function public.create_order(text, text, text, numeric, numeric, numeric, numeric, numeric, text, text, jsonb, text) from public, anon;
revoke all on function public.record_sandbox_payment(uuid, text) from public, anon;

grant execute on function public.is_admin() to authenticated;
grant execute on function public.is_org_manager(uuid) to authenticated;
grant execute on function public.is_assigned_trainer(uuid) to authenticated;
grant execute on function public.deactivate_own_account() to authenticated;
grant execute on function public.invite_employee(uuid, text, text, text, text) to authenticated;
grant execute on function public.signed_download_url(uuid) to authenticated;
grant execute on function public.submit_quiz_attempt(uuid, jsonb) to authenticated;
grant execute on function public.report_lesson_watch(uuid, text, numeric, int) to authenticated;
grant execute on function public.record_lesson_completion(uuid, text, numeric) to authenticated;
grant execute on function public.issue_certificate(uuid) to authenticated;
grant execute on function public.trainer_assigned_learners() to authenticated;
grant execute on function public.create_order(text, text, text, numeric, numeric, numeric, numeric, numeric, text, text, jsonb, text) to authenticated;
grant execute on function public.record_sandbox_payment(uuid, text) to authenticated;

-- ---------------------------------------------------------------------------
-- 2. Service-role-only & internal trigger functions: revoke from PUBLIC/anon/authenticated
-- ---------------------------------------------------------------------------
revoke all on function public.check_and_record_ai_usage(uuid, int, int, int, int, text) from public, anon, authenticated;
grant execute on function public.check_and_record_ai_usage(uuid, int, int, int, int, text) to service_role;

revoke all on function public.apply_payment_webhook(uuid, text, text, boolean, boolean, jsonb) from public, anon, authenticated;
grant execute on function public.apply_payment_webhook(uuid, text, text, boolean, boolean, jsonb) to service_role;

revoke all on function public.handle_new_user() from public, anon, authenticated;
revoke all on function public.sync_email_verified() from public, anon, authenticated;

-- ---------------------------------------------------------------------------
-- 3. Publicly safe read-only RPCs (strip PUBLIC, grant explicit anon + authenticated)
-- ---------------------------------------------------------------------------
revoke all on function public.get_quiz_questions(uuid) from public;
grant execute on function public.get_quiz_questions(uuid) to anon, authenticated;

revoke all on function public.verify_certificate(text) from public;
grant execute on function public.verify_certificate(text) to anon, authenticated;
