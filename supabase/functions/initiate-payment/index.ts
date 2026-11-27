// GazDirect — start a Mobile Money collection (MTN MoMo / Orange Money).
//
// Called by the anonymous customer app, so it runs with the service role and
// proves ownership with the same `x-guest-id` header the customer's RLS rules
// use. No aggregator secret ever reaches the Flutter client: credentials live in
// Supabase → Edge Functions → Secrets.
//
// Live credentials (all optional; without them the function runs in sandbox):
//   MTN_MOMO_SUBSCRIPTION_KEY, MTN_MOMO_API_USER, MTN_MOMO_API_KEY,
//   MTN_MOMO_TARGET_ENV (mtncameroon | sandbox), MTN_MOMO_BASE_URL
//   ORANGE_MONEY_CLIENT_ID, ORANGE_MONEY_CLIENT_SECRET,
//   ORANGE_MONEY_MERCHANT_KEY, ORANGE_MONEY_BASE_URL
//   PAYMENT_CALLBACK_URL, PAYMENT_RETURN_URL, PAYMENT_CANCEL_URL
import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type, x-guest-id",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

type Method = "mtn_momo" | "orange_money";

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
  });
}

function rest(path: string, init: RequestInit = {}): Promise<Response> {
  return fetch(`${SUPABASE_URL}/rest/v1/${path}`, {
    ...init,
    headers: {
      apikey: SERVICE_KEY,
      Authorization: `Bearer ${SERVICE_KEY}`,
      "Content-Type": "application/json",
      Prefer: "return=representation",
      ...(init.headers ?? {}),
    },
  });
}

/** `+237 6 71 23 45 67` → `671234567`. */
function normalizePhone(raw: unknown): string {
  let digits = String(raw ?? "").replace(/\D/g, "");
  if (digits.startsWith("00237")) digits = digits.slice(5);
  else if (digits.startsWith("237") && digits.length > 9) digits = digits.slice(3);
  return digits;
}

/** MTN 67, 650–654, 680–684 · Orange 69, 655–659, 685–689. */
function validPhone(method: Method, phone: string): boolean {
  if (phone.length !== 9 || !phone.startsWith("6")) return false;
  const prefix = Number(phone.slice(0, 3));
  const between = (min: number, max: number) => prefix >= min && prefix <= max;
  return method === "mtn_momo"
    ? phone.startsWith("67") || between(650, 654) || between(680, 684)
    : phone.startsWith("69") || between(655, 659) || between(685, 689);
}

/** Live provider when its secrets are present, otherwise the sandbox. */
function providerFor(method: Method): "mock" | Method {
  if (
    method === "mtn_momo" &&
    Deno.env.get("MTN_MOMO_SUBSCRIPTION_KEY") &&
    Deno.env.get("MTN_MOMO_API_USER") &&
    Deno.env.get("MTN_MOMO_API_KEY")
  ) {
    return "mtn_momo";
  }
  if (
    method === "orange_money" &&
    Deno.env.get("ORANGE_MONEY_CLIENT_ID") &&
    Deno.env.get("ORANGE_MONEY_CLIENT_SECRET")
  ) {
    return "orange_money";
  }
  return "mock";
}

/// MTN MoMo Collections: token, then a RequestToPay push on the payer's phone.
async function startMtn(
  phone: string,
  amountFcfa: number,
  reference: string,
): Promise<void> {
  const base = Deno.env.get("MTN_MOMO_BASE_URL") ?? "https://proxy.momoapi.mtn.com";
  const target = Deno.env.get("MTN_MOMO_TARGET_ENV") ?? "mtncameroon";
  const subscriptionKey = Deno.env.get("MTN_MOMO_SUBSCRIPTION_KEY") ?? "";
  const basic = btoa(
    `${Deno.env.get("MTN_MOMO_API_USER")}:${Deno.env.get("MTN_MOMO_API_KEY")}`,
  );

  const tokenResponse = await fetch(`${base}/collection/token/`, {
    method: "POST",
    headers: {
      Authorization: `Basic ${basic}`,
      "Ocp-Apim-Subscription-Key": subscriptionKey,
    },
  });
  if (!tokenResponse.ok) throw new Error(`mtn_token_${tokenResponse.status}`);
  const token = (await tokenResponse.json()).access_token as string;

  const response = await fetch(`${base}/collection/v1_0/requesttopay`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "X-Reference-Id": reference,
      "X-Target-Environment": target,
      "Ocp-Apim-Subscription-Key": subscriptionKey,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      amount: String(amountFcfa),
      currency: "XAF",
      externalId: reference,
      payer: { partyIdType: "MSISDN", partyId: phone },
      payerMessage: "GazDirect gas refill",
      payeeNote: "GazDirect order",
    }),
  });
  if (response.status !== 202) throw new Error(`mtn_requesttopay_${response.status}`);
}

/// Orange Money Web Payment: OAuth token, then a payment request.
/// Confirm the amount unit (FCFA vs. centimes) with your merchant contract.
async function startOrange(
  amountFcfa: number,
  reference: string,
): Promise<void> {
  const base = Deno.env.get("ORANGE_MONEY_BASE_URL") ?? "https://api.orange.com";
  const basic = btoa(
    `${Deno.env.get("ORANGE_MONEY_CLIENT_ID")}:${
      Deno.env.get("ORANGE_MONEY_CLIENT_SECRET")
    }`,
  );

  const tokenResponse = await fetch(`${base}/oauth/v3/token`, {
    method: "POST",
    headers: {
      Authorization: `Basic ${basic}`,
      "Content-Type": "application/x-www-form-urlencoded",
    },
    body: "grant_type=client_credentials",
  });
  if (!tokenResponse.ok) throw new Error(`orange_token_${tokenResponse.status}`);
  const token = (await tokenResponse.json()).access_token as string;

  const response = await fetch(`${base}/orange-money-webpay/cm/v1/webpayment`, {
    method: "POST",
    headers: {
      Authorization: `Bearer ${token}`,
      "Content-Type": "application/json",
    },
    body: JSON.stringify({
      merchant_key: Deno.env.get("ORANGE_MONEY_MERCHANT_KEY") ?? "",
      currency: "XAF",
      order_id: reference,
      amount: amountFcfa,
      reference: "GazDirect",
      lang: "fr",
      notif_url: Deno.env.get("PAYMENT_CALLBACK_URL") ?? "",
      return_url: Deno.env.get("PAYMENT_RETURN_URL") ?? "",
      cancel_url: Deno.env.get("PAYMENT_CANCEL_URL") ?? "",
    }),
  });
  if (!response.ok) {
    throw new Error(`orange_webpayment_${response.status}`);
  }
}

/// Sandbox settlement: the order sits in `processing` for a few seconds, then
/// flips to `paid` (or `failed` for a number ending in 0000). Numbers ending in
/// 0000 are declined on purpose so the failure path is testable.
async function settleSandbox(
  orderId: string,
  intentId: string,
  declined: boolean,
): Promise<void> {
  await new Promise((resolve) => setTimeout(resolve, 4000));
  const status = declined ? "failed" : "paid";
  try {
    await rest(`orders?id=eq.${orderId}`, {
      method: "PATCH",
      body: JSON.stringify({ payment_status: status }),
    });
    await rest(`payment_intents?id=eq.${intentId}`, {
      method: "PATCH",
      body: JSON.stringify({
        status,
        error: declined ? "sandbox_declined" : null,
        updated_at: new Date().toISOString(),
      }),
    });
  } catch (error) {
    console.error("sandbox settlement failed", error);
  }
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }
  if (req.method !== "POST") return json(405, { error: "method_not_allowed" });

  let body: Record<string, unknown>;
  try {
    body = await req.json();
  } catch {
    return json(400, { error: "invalid_json" });
  }

  const orderId = String(body.order_id ?? "");
  const method = String(body.method ?? "");
  const phone = normalizePhone(body.phone);
  const guestId = req.headers.get("x-guest-id") ?? "";

  if (!/^[0-9a-f-]{36}$/i.test(orderId)) {
    return json(400, { error: "invalid_order_id" });
  }
  if (!guestId) return json(401, { error: "missing_guest" });
  if (method !== "mtn_momo" && method !== "orange_money") {
    return json(400, { error: "invalid_method" });
  }

  const orderResponse = await rest(
    `orders?id=eq.${orderId}&select=id,guest_id,payment_method,payment_status,total_fcfa`,
  );
  if (!orderResponse.ok) return json(502, { error: "order_lookup_failed" });

  const rows = await orderResponse.json() as Array<Record<string, unknown>>;
  const order = rows[0];
  if (!order) return json(404, { error: "order_not_found" });
  if (order.guest_id !== guestId) return json(403, { error: "not_your_order" });
  if (String(order.payment_method) !== method) {
    return json(409, { error: "payment_method_mismatch" });
  }

  // A retry of the same request is idempotent while it is in flight or settled.
  const currentStatus = String(order.payment_status);
  if (currentStatus === "paid" || currentStatus === "processing") {
    return json(200, { order_id: orderId, payment_status: currentStatus });
  }
  if (!validPhone(method, phone)) return json(422, { error: "invalid_phone" });

  const provider = providerFor(method);
  const reference = crypto.randomUUID();

  // Record the request before contacting the provider so the webhook can always
  // resolve a provider reference back to an order.
  const intentResponse = await rest("payment_intents", {
    method: "POST",
    body: JSON.stringify({
      order_id: orderId,
      method,
      phone,
      provider,
      provider_ref: reference,
      status: "processing",
    }),
  });
  if (!intentResponse.ok) return json(502, { error: "payment_intent_failed" });
  const intents = await intentResponse.json() as Array<Record<string, unknown>>;
  const intentId = String(intents[0]?.id ?? "");

  const patchResponse = await rest(`orders?id=eq.${orderId}`, {
    method: "PATCH",
    body: JSON.stringify({ payment_status: "processing", customer_phone: phone }),
  });
  if (!patchResponse.ok) {
    await rest(`payment_intents?id=eq.${intentId}`, { method: "DELETE" });
    return json(502, { error: "payment_state_failed" });
  }

  try {
    if (provider === "mtn_momo") {
      await startMtn(phone, Number(order.total_fcfa), reference);
    } else if (provider === "orange_money") {
      await startOrange(Number(order.total_fcfa), reference);
    } else {
      const task = settleSandbox(orderId, intentId, phone.endsWith("0000"));
      const runtime = (globalThis as {
        EdgeRuntime?: { waitUntil(p: Promise<unknown>): void };
      }).EdgeRuntime;
      if (runtime?.waitUntil) runtime.waitUntil(task);
      else await task;
    }
  } catch (error) {
    await rest(`orders?id=eq.${orderId}`, {
      method: "PATCH",
      body: JSON.stringify({ payment_status: "failed" }),
    });
    await rest(`payment_intents?id=eq.${intentId}`, {
      method: "PATCH",
      body: JSON.stringify({
        status: "failed",
        error: String(error),
        updated_at: new Date().toISOString(),
      }),
    });
    return json(502, { error: "provider_unavailable" });
  }

  return json(200, { order_id: orderId, payment_status: "processing" });
});
