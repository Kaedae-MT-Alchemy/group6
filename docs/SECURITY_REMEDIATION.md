# Alchemy360 — Security Remediation Summary

| Area | Remediation | Artifact |
|---|---|---|
| Quiz answers | Admin-only table SELECT + `get_quiz_questions` RPC | `supabase/migrations/0002_hardening_and_features.sql`, `lib/repositories/learning_repository.dart` |
| Order pricing & stock | Server recomputation + `v_qty > 0` + `idempotency_key` | `supabase/migrations/0002_hardening_and_features.sql`, `lib/repositories/order_repository.dart` |
| Payment webhook | HMAC SHA-256 verification + `payment_webhook_events` deduplication | `supabase/functions/payment-webhook/index.ts` |
| Digital downloads | Ownership check + 60s signed URL Edge Function | `supabase/functions/signed-download/index.ts` |
| Org isolation | `is_org_manager` RLS check + `trainer_assigned_learners` RPC | `supabase/migrations/0002_hardening_and_features.sql` |
| Upload validation | Max byte size + allowed extension checks | `lib/repositories/storage_repository.dart` |
| Route guards | RBAC enforcement for `/dashboard`, `/employer/*`, `/trainer`, `/admin` | `lib/routes.dart`, `test/auth_guards_test.dart` |
