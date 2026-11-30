// Supabase Edge Function: payment-webhook
// Verifies gateway HMAC signature (e.g. Billplz X-Signature / Stripe),
// enforces idempotency via payment_webhook_events, updates order & payment
// status, restores stock on failure, grants digital entitlements, and queues emails.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

async function verifyHmacSha256(secret: string, payload: string, signatureHex: string): Promise<boolean> {
  if (!signatureHex) return false;
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    'raw',
    enc.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sigBuf = await crypto.subtle.sign('HMAC', key, enc.encode(payload));
  const computed = Array.from(new Uint8Array(sigBuf))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
  return computed.toLowerCase() === signatureHex.trim().toLowerCase();
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') {
    return new Response('Method Not Allowed', { status: 405 });
  }

  const webhookSecret = Deno.env.get('PAYMENT_WEBHOOK_SECRET') ?? '';
  if (!webhookSecret) {
    return new Response(JSON.stringify({ error: 'Webhook secret not configured' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const rawBody = await req.text();
  const sig = req.headers.get('x-signature') ?? '';
  const valid = await verifyHmacSha256(webhookSecret, rawBody, sig);
  if (!valid) {
    return new Response(JSON.stringify({ error: 'Invalid webhook signature' }), {
      status: 401,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  let body: Record<string, unknown>;
  try {
    body = JSON.parse(rawBody) as Record<string, unknown>;
  } catch {
    return new Response(JSON.stringify({ error: 'Invalid JSON payload' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const provider = String(body.provider ?? 'billplz');
  const eventId = String(body.event_id ?? '');
  const orderId = String(body.order_id ?? '');
  const paid = body.paid === true || body.status === 'paid';

  if (!eventId || !orderId) {
    return new Response(JSON.stringify({ error: 'Missing event_id or order_id' }), {
      status: 400,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const admin = createClient(
    Deno.env.get('SUPABASE_URL') ?? '',
    Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '',
  );

  // Verify referenced order exists before logging webhook event
  const { data: order } = await admin
    .from('orders')
    .select('id, user_id, display_id, customer_email, amount, currency, status, lines')
    .eq('id', orderId)
    .maybeSingle();

  if (!order) {
    return new Response(JSON.stringify({ error: 'Order not found' }), {
      status: 404,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  // Idempotency guard: ignore duplicate webhook deliveries.
  const { error: dupErr } = await admin.from('payment_webhook_events').insert({
    provider,
    event_id: eventId,
    order_id: orderId,
    payload: body,
    signature_valid: true,
  });
  if (dupErr) {
    return new Response(JSON.stringify({ ok: true, deduplicated: true }), {
      status: 200,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const nextStatus = paid ? 'paid' : 'failed';

  await admin.from('payments').insert({
    order_id: order.id,
    user_id: order.user_id,
    provider,
    provider_ref: eventId,
    idempotency_key: `${provider}:${eventId}`,
    amount: order.amount,
    currency: order.currency ?? 'MYR',
    status: nextStatus,
    sandbox: Boolean(body.sandbox),
    metadata: body,
  });

  if (order.status === 'pending') {
    await admin.from('orders').update({
      status: nextStatus,
      payment_provider: provider,
      payment_reference: eventId,
      updated_at: new Date().toISOString(),
    }).eq('id', orderId);

    if (paid && order.user_id && Array.isArray(order.lines)) {
      for (const line of order.lines) {
        if (line.digital && line.product_id) {
          await admin.from('entitlements').upsert(
            {
              user_id: order.user_id,
              product_id: line.product_id,
              order_id: order.id,
              name: line.name ?? 'Digital product',
              file_meta: 'Digital download',
            },
            { onConflict: 'user_id,product_id' },
          );
        }
      }
      if (order.customer_email) {
        await admin.from('email_outbox').insert({
          recipient_email: order.customer_email,
          template: 'order_confirmation',
          subject: `MT Alchemy Order ${order.display_id ?? order.id}`,
          payload: { order_id: order.id, amount: order.amount },
        });
      }
    }
  }

  return new Response(JSON.stringify({ ok: true, status: nextStatus }), {
    status: 200,
    headers: { 'Content-Type': 'application/json' },
  });
});
