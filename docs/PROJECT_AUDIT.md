# Alchemy360 — Project Audit (Phase Three Stage 1)

## Pre-Deployment SQL, Edge Function & Repository Audit Findings Resolved

1. **Invalid PostgreSQL `CREATE TYPE IF NOT EXISTS` (`0001_init.sql`)**:
   - PostgreSQL does not support `CREATE TYPE IF NOT EXISTS`; wrapped `app_role` and `order_status` creation in `do $$ ... exception when duplicate_object then null; end $$;`.
2. **Invalid `storage.objects.signed_url` Reference (`0001_init.sql` & `0002_hardening_and_features.sql`)**:
   - `signed_download_url` queried a non-existent `signed_url` column on `storage.objects`. Replaced cleanly without referencing `storage.objects.signed_url`; real signed URLs are issued by the `signed-download` Edge Function.
3. **PostgREST Function Overload Ambiguity on `create_order` (`0002_hardening_and_features.sql`)**:
   - Adding a 12th parameter (`p_idempotency_key`) without dropping the 11-argument signature from `0001_init.sql` risked `PGRST203` overload resolution errors. Explicitly dropped the 11-arg overload first.
4. **Certificate Bulk Enumeration Risk (`0001_init.sql` → `0002_hardening_and_features.sql` + `CertificateRepository`)**:
   - Replaced `certificates_public_verify` (`using (true)`) with `verify_certificate(p_code text)` `SECURITY DEFINER` RPC returning only the matched certificate's public verification fields.
5. **Non-Manager `invite_employee` Gap (`0001_init.sql` → `0002_hardening_and_features.sql`)**:
   - Tightened `invite_employee` RPC to require `public.is_org_manager(p_organization_id)` rather than mere org membership.
6. **Sandbox Payment Idempotency, Stock Restoration & PG Version Compatibility (`0002_hardening_and_features.sql`)**:
   - Guarded `record_sandbox_payment` against non-`pending` orders, restored product stock when outcome is `'failed'`, and switched `(value)::boolean` to PG12–17-compatible `(value #>> '{}')::boolean`.
7. **Missing `storage.objects` RLS Policies (`0002_hardening_and_features.sql`)**:
   - Added guarded `storage.objects` policies for `avatars` (user-folder scoped), `public-assets`, `course-materials`, and `digital-products`.
8. **Edge Function Hardening (`payment-webhook`, `send-email`)**:
   - Added malformed JSON handling, order existence check, and `payments` insert in `payment-webhook`; added administrator/worker-secret authorization and HTML escaping in `send-email`.
