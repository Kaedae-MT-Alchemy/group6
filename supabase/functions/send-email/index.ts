// Supabase Edge Function: send-email
// Processes queued rows from email_outbox when EMAIL_PROVIDER_API_KEY is
// configured on the server; otherwise leaves rows queued/suppressed safely.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

Deno.serve(async (req) => {
  if (req.method !== 'POST') {
    return new Response('Method Not Allowed', { status: 405 });
  }

  const apiKey = Deno.env.get('RESEND_API_KEY') ?? '';
  const fromEmail = Deno.env.get('EMAIL_FROM') ?? 'MT Alchemy <no-reply@mtalchemy.my>';
  const admin = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );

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
    const res = await fetch('https://api.resend.com/emails', {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${apiKey}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({
        from: fromEmail,
        to: [row.recipient_email],
        subject: row.subject,
        html: `<p>${row.subject}</p><pre>${JSON.stringify(row.payload)}</pre>`,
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
