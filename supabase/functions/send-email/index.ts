// Supabase Edge Function: send-email
// Processes queued rows from email_outbox when RESEND_API_KEY is configured.
// Requires an administrator JWT or internal worker secret (`x-worker-secret`).
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

function escapeHtml(value: string): string {
  return value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;')
    .replaceAll("'", '&#39;');
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') {
    return new Response('Method Not Allowed', { status: 405 });
  }

  const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
  const anonKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
  const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
  const workerSecret = Deno.env.get('EMAIL_WORKER_SECRET') ?? '';

  const providedSecret = req.headers.get('x-worker-secret') ?? '';
  const authHeader = req.headers.get('Authorization') ?? '';

  const admin = createClient(supabaseUrl, serviceKey);

  let authorized = Boolean(workerSecret && providedSecret === workerSecret);
  if (!authorized && authHeader) {
    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: { user } } = await userClient.auth.getUser();
    if (user) {
      const { data: profile } = await admin
        .from('profiles')
        .select('role')
        .eq('id', user.id)
        .maybeSingle();
      authorized = profile?.role === 'administrator';
    }
  }

  if (!authorized) {
    return new Response(JSON.stringify({ error: 'Forbidden' }), {
      status: 403,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const apiKey = Deno.env.get('RESEND_API_KEY') ?? '';
  const fromEmail = Deno.env.get('EMAIL_FROM') ?? 'MT Alchemy <no-reply@mtalchemy.my>';

  const { data: queued, error } = await admin
    .from('email_outbox')
    .select('*')
    .eq('status', 'queued')
    .order('created_at', { ascending: true })
    .limit(20);

  if (error) {
    return new Response(JSON.stringify({ error: error.message }), { status: 500 });
  }

  if (!apiKey) {
    return new Response(
      JSON.stringify({
        ok: false,
        message: 'RESEND_API_KEY not configured; queued emails left pending.',
        pending: queued?.length ?? 0,
      }),
      { status: 200, headers: { 'Content-Type': 'application/json' } },
    );
  }

  let sent = 0;
  for (const row of queued ?? []) {
    const subject = String(row.subject ?? '');
    const safeSubject = escapeHtml(subject);
    const safePayload = escapeHtml(JSON.stringify(row.payload ?? {}));
    const res = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        from: fromEmail,
        to: [row.recipient_email],
        subject,
        html: `<p>${safeSubject}</p><pre>${safePayload}</pre>`,
      }),
    });
    await admin.from('email_outbox').update({
      status: res.ok ? 'sent' : 'failed',
      sent_at: res.ok ? new Date().toISOString() : null,
      error_message: res.ok ? null : `HTTP ${res.status}`,
    }).eq('id', row.id);
    if (res.ok) sent++;
  }

  return new Response(JSON.stringify({ ok: true, sent }), {
    status: 200,
    headers: { 'Content-Type': 'application/json' },
  });
});
