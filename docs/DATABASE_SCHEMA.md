# Alchemy360 — Database Schema & Migrations

Migrations live in `supabase/migrations/`:
- `0001_init.sql`: initial schema, enums (`app_role`, `order_status`), RLS, triggers, and RPCs.
- `0002_hardening_and_features.sql`: security hardening, quiz answer isolation, LMS lessons, trainer portal, payments, notifications, email outbox, storage buckets, indexes, and Realtime publication.

## Tables

| Domain | Tables |
|---|---|
| Identity & Orgs | `profiles`, `organizations`, `employees`, `course_assignments` |
| LMS & Trainer | `courses`, `course_lessons`, `enrollments`, `quiz_questions`, `quiz_attempts`, `certificates`, `course_trainers`, `training_sessions` |
| Commerce & Payments | `products`, `orders`, `entitlements`, `coupons`, `product_reviews`, `payments`, `payment_webhook_events` |
| Marketing & Comms | `enquiries`, `newsletter_subscribers`, `insights`, `notifications`, `email_outbox` |
| Admin & Ops | `feature_flags`, `audit_log` |

## Key RPCs (`SECURITY DEFINER`)

- `get_quiz_questions(p_course_id)`: returns questions/options without `correct_index`.
- `submit_quiz_attempt(p_course_id, p_answers)`: server-side grading, daily attempt limit (10/24h), updates progress & creates notification.
- `record_lesson_completion(p_course_id, p_lesson_id)`: idempotent progress recalculation.
- `issue_certificate(p_course_id)`: verifies `progress >= 1`, generates unique `MTA-...` code.
- `create_order(...)`: validates `qty > 0`, locks stock `FOR UPDATE`, recomputes subtotal/shipping/coupon/total server-side, supports `p_idempotency_key`.
- `record_sandbox_payment(p_order_id, p_outcome)`: sandbox-only payment transition gated by `feature_flags.payments_sandbox`.
- `invite_employee(...)`, `trainer_assigned_learners()`, `deactivate_own_account()`, `verify_certificate(p_code)`, `signed_download_url(p_entitlement_id)`.
- Storage buckets & `storage.objects` RLS policies for `avatars`, `course-materials`, `digital-products`, `certificates`, and `public-assets`.
