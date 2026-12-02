// Supabase Edge Function: create-payment-checkout
// Creates an authoritative Billplz Malaysia FPX/Card payment bill for a pending
// order owned by the authenticated caller. Supports both sandbox
// (billplz-sandbox.com) and production (billplz.com) modes via server secrets.
//
// Required server secrets:
//   BILLPLZ_API_KEY       - Billplz secret API key (server-side only)
//   BILLPLZ_COLLECTION_ID - Billplz collection ID
// Optional server secrets:
//   BILLPLZ_SANDBOX       - 'true' (default) | 'false'
//   BILLPLZ_REDIRECT_URL  - Browser redirect URL after payment
//   BILLPLZ_CALLBACK_URL  - Defaults to <SUPABASE_URL>/functions/v1/payment-webhook
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';

const corsHeaders = {
  'Access-Control-Allow-Origin': '*',
  'Access-Control-Allow-Headers':
    'authorization, x-client-info, apikey, content-type',
  'Access-Control-Allow-Methods': 'POST, OPTIONS',
};

function jsonResponse(body: Record<string, unknown>, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, 'Content-Type': 'application/json' },
  });
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') {
    return new Response('ok', { headers: corsHeaders });
  }
  if (req.method !== 'POST') {
    return jsonResponse({ error: 'METHOD_NOT_ALLOWED', message: 'Use POST.' }, 405);
  }

  try {
    const authHeader = req.headers.get('Authorization') ?? '';
    if (!authHeader) {
      return jsonResponse({ error: 'UNAUTHORIZED', message: 'Sign in to pay for your order.' }, 401);
    }

    const supabaseUrl = Deno.env.get('SUPABASE_URL') ?? '';
    const anonKey = Deno.env.get('SUPABASE_ANON_KEY') ?? '';
    const serviceKey = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY') ?? '';
    if (!supabaseUrl || !anonKey || !serviceKey) {
      return jsonResponse({ error: 'BACKEND_UNCONFIGURED', message: 'Supabase configuration missing.' }, 503);
    }

    const userClient = createClient(supabaseUrl, anonKey, {
      global: { headers: { Authorization: authHeader } },
    });
    const { data: { user }, error: userErr } = await userClient.auth.getUser();
    if (userErr || !user) {
      return jsonResponse({ error: 'UNAUTHORIZED', message: 'Session invalid or expired.' }, 401);
    }

    const body = await req.json().catch(() => null);
    const orderId = typeof body?.orderId === 'string' ? body.orderId.trim() : '';
    if (!orderId) {
      return jsonResponse({ error: 'INVALID_INPUT', message: 'orderId is required.' }, 400);
    }

    const billplzKey = (Deno.env.get('BILLPLZ_API_KEY') ?? '').trim();
    const collectionId = (Deno.env.get('BILLPLZ_COLLECTION_ID') ?? '').trim();
    if (!billplzKey || !collectionId) {
      return jsonResponse(
        {
          error: 'GATEWAY_UNCONFIGURED',
          message:
            'Billplz gateway secrets (BILLPLZ_API_KEY, BILLPLZ_COLLECTION_ID) are not configured on the server yet.',
        },
        503,
      );
    }

    const admin = createClient(supabaseUrl, serviceKey);
    const { data: order, error: orderErr } = await admin
      .from('orders')
      .select('id, display_id, user_id, customer_name, customer_email, amount, currency, status, items')
      .eq('id', orderId)
      .maybeSingle();

    if (orderErr || !order) {
      return jsonResponse({ error: 'NOT_FOUND', message: 'Order not found.' }, 404);
    }
    if (order.user_id !== user.id) {
      return jsonResponse({ error: 'FORBIDDEN', message: 'You cannot pay for another user order.' }, 403);
    }
    if (order.status !== 'pending') {
      return jsonResponse(
        { error: 'CONFLICT', message: `Order is already ${order.status}.` },
        409,
      );
    }

    const amountSen = Math.round(Number(order.amount ?? 0) * 100);
    if (amountSen <= 0) {
      return jsonResponse(
        { error: 'INVALID_AMOUNT', message: 'Zero-amount orders do not require gateway checkout.' },
        400,
      );
    }

    const isSandbox = (Deno.env.get('BILLPLZ_SANDBOX') ?? 'true').toLowerCase() !== 'false';
    const apiBase = isSandbox
      ? 'https://www.billplz-sandbox.com/api/v3'
      : 'https://www.billplz.com/api/v3';
    const callbackUrl =
      (Deno.env.get('BILLPLZ_CALLBACK_URL') ?? '').trim() ||
      `${supabaseUrl.replace(/\/$/, '')}/functions/v1/payment-webhook`;
    const redirectUrl = (Deno.env.get('BILLPLZ_REDIRECT_URL') ?? '').trim();

    const params = new URLSearchParams({
      collection_id: collectionId,
      email: String(order.customer_email || user.email || 'customer@mtalchemy.my'),
      name: String(order.customer_name || 'MT Alchemy Customer').slice(0, 120),
      amount: String(amountSen),
      callback_url: callbackUrl,
      description: `Order ${order.display_id ?? order.id}`.slice(0, 200),
      reference_1_label: 'order_id',
      reference_1: String(order.id),
    });
    if (redirectUrl) {
      params.set('redirect_url', redirectUrl);
    }

    const controller = new AbortController();
    const timer = setTimeout(() => controller.abort(), 15_000);
    let billJson: Record<string, unknown>;
    try {
      const resp = await fetch(`${apiBase}/bills`, {
        method: 'POST',
        signal: controller.signal,
        headers: {
          Authorization: `Basic ${btoa(`${billplzKey}:`)}`,
          'Content-Type': 'application/x-www-form-urlencoded',
        },
        body: params.toString(),
      });
      billJson = (await resp.json()) as Record<string, unknown>;
      if (!resp.ok || typeof billJson.url !== 'string') {
        return jsonResponse(
          {
            error: 'GATEWAY_ERROR',
            message: 'Could not create Billplz payment session.',
          },
          502,
        );
      }
    } finally {
      clearTimeout(timer);
    }

    const billId = String(billJson.id ?? '');
    await admin
      .from('orders')
      .update({
        payment_provider: 'billplz',
        payment_reference: billId,
        updated_at: new Date().toISOString(),
      })
      .eq('id', order.id);

    await admin.from('payments').insert({
      order_id: order.id,
      user_id: order.user_id,
      provider: 'billplz',
      provider_ref: billId,
      idempotency_key: `billplz-init:${billId}`,
      amount: order.amount,
      currency: order.currency ?? 'MYR',
      status: 'pending',
      sandbox: isSandbox,
      metadata: { bill_url: billJson.url },
    });

    return jsonResponse({
      paymentUrl: billJson.url,
      billId,
      provider: 'billplz',
      sandbox: isSandbox,
    });
  } catch {
    return jsonResponse(
      { error: 'CHECKOUT_ERROR', message: 'Could not initialize payment session.' },
      502,
    );
  }
});
