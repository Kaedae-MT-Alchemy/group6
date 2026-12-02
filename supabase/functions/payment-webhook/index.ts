// Supabase Edge Function: payment-webhook
// Verifies gateway HMAC signature (JSON x-signature OR Billplz x_signature),
// calls atomic apply_payment_webhook RPC (service_role only) for idempotent
// deduplication, entitlement unlocking, email queuing, and stock restoration on failure.
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

async function hmacSha256Hex(secret: string, payload: string): Promise<string> {
  const enc = new TextEncoder();
  const key = await crypto.subtle.importKey(
    'raw',
    enc.encode(secret),
    { name: 'HMAC', hash: 'SHA-256' },
    false,
    ['sign'],
  );
  const sigBuf = await crypto.subtle.sign('HMAC', key, enc.encode(payload));
  return Array.from(new Uint8Array(sigBuf))
    .map((b) => b.toString(16).padStart(2, '0'))
    .join('');
}

async function verifyRawSignature(
  secret: string,
  payload: string,
  signatureHex: string,
): Promise<boolean> {
  if (!secret || !signatureHex) return false;
  const computed = await hmacSha256Hex(secret, payload);
  return computed.toLowerCase() === signatureHex.trim().toLowerCase();
}

function buildBillplzSourceString(fields: Record<string, string>): string {
  return Object.keys(fields)
    .filter((k) => k !== 'x_signature')
    .sort()
    .map((k) => `${k}${fields[k] ?? ''}`)
    .join('|');
}

Deno.serve(async (req) => {
  if (req.method !== 'POST') {
    return new Response('Method Not Allowed', { status: 405 });
  }

  const webhookSecret = (Deno.env.get('PAYMENT_WEBHOOK_SECRET') ?? '').trim();
  const billplzXSigKey =
    (Deno.env.get('BILLPLZ_X_SIGNATURE_KEY') ?? '').trim() || webhookSecret;

  if (!webhookSecret && !billplzXSigKey) {
    return new Response(JSON.stringify({ error: 'Webhook secret not configured' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  const rawBody = await req.text();
  const contentType = (req.headers.get('content-type') ?? '').toLowerCase();
  const headerSig = req.headers.get('x-signature') ?? '';

  let provider = 'billplz';
  let eventId = '';
  let orderId = '';
  let paid = false;
  let sandbox = false;
  let payload: Record<string, unknown> = {};

  if (contentType.includes('application/x-www-form-urlencoded')) {
    const params = new URLSearchParams(rawBody);
    const fields: Record<string, string> = {};
    params.forEach((v, k) => {
      fields[k] = v;
    });
    const xSig = fields.x_signature ?? '';
    const sourceString = buildBillplzSourceString(fields);
    const ok = await verifyRawSignature(billplzXSigKey, sourceString, xSig);
    if (!ok) {
      return new Response(JSON.stringify({ error: 'Invalid Billplz signature' }), {
        status: 401,
        headers: { 'Content-Type': 'application/json' },
      });
    }
    provider = 'billplz';
    eventId = fields.id ?? fields.transaction_id ?? '';
    orderId = fields.reference_1 ?? fields.order_id ?? '';
    paid = fields.paid === 'true' || fields.state === 'paid' || fields.transaction_status === 'completed';
    sandbox = (Deno.env.get('BILLPLZ_SANDBOX') ?? 'true').toLowerCase() !== 'false';
    payload = fields;
  } else {
    const ok = await verifyRawSignature(webhookSecret, rawBody, headerSig);
    if (!ok) {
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
    provider = String(body.provider ?? 'billplz');
    eventId = String(body.event_id ?? body.id ?? '');
    orderId = String(body.order_id ?? body.reference_1 ?? '');
    paid = body.paid === true || body.paid === 'true' || body.status === 'paid' || body.state === 'paid';
    sandbox = Boolean(body.sandbox);
    payload = body;
  }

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

  const { data: result, error: rpcErr } = await admin.rpc(
    'apply_payment_webhook',
    {
      p_order_id: orderId,
      p_provider: provider,
      p_event_id: eventId,
      p_paid: paid,
      p_sandbox: sandbox,
      p_payload: payload,
    },
  );

  if (rpcErr || !result) {
    return new Response(JSON.stringify({ error: 'Could not apply webhook event' }), {
      status: 500,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  if (result.error === 'order_not_found') {
    return new Response(JSON.stringify({ error: 'Order not found' }), {
      status: 404,
      headers: { 'Content-Type': 'application/json' },
    });
  }

  return new Response(JSON.stringify(result), {
    status: 200,
    headers: { 'Content-Type': 'application/json' },
  });
});
