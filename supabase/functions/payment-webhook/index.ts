// GazDirect — aggregator callback (MTN MoMo / Orange Money).
//
// The provider (or the aggregator in front of it) POSTs the outcome of a
// collection. Requests must carry `x-payment-signature`: the hex HMAC-SHA256 of
// the raw body, keyed with the PAYMENT_WEBHOOK_SECRET secret. Until that secret
// is configured the endpoint refuses every call, because payments in that setup
// are still running in the sandbox and settle inside `initiate-payment`.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

function json(status: number, body: unknown): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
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

async function signature(secret: string, payload: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const bytes = await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(payload),
  );
  return Array.from(new Uint8Array(bytes))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

function sameSecret(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let diff = 0;
  for (let i = 0; i < a.length; i++) {
    diff |= a.charCodeAt(i) ^ b.charCodeAt(i);
  }
  return diff === 0;
}

/// Providers use different vocabularies for the same three outcomes.
function normalizeStatus(raw: unknown): "processing" | "paid" | "failed" | null {
  const value = String(raw ?? "").toUpperCase();
  if (["PAID", "SUCCESSFUL", "SUCCESS", "COMPLETED"].includes(value)) return "paid";
  if (["FAILED", "REJECTED", "CANCELLED", "EXPIRED", "DECLINED"].includes(value)) {
    return "failed";
  }
  if (["PENDING", "PROCESSING", "INITIATED"].includes(value)) return "processing";
  return null;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", {
      headers: {
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Headers":
          "authorization, x-client-info, apikey, content-type, x-payment-signature",
        "Access-Control-Allow-Methods": "POST, OPTIONS",
      },
    });
  }
  if (req.method !== "POST") return json(405, { error: "method_not_allowed" });

  const secret = Deno.env.get("PAYMENT_WEBHOOK_SECRET") ?? "";
  if (!secret) return json(503, { error: "webhook_not_configured" });

  const raw = await req.text();
  const provided = req.headers.get("x-payment-signature") ?? "";
  const expected = await signature(secret, raw);
  if (!sameSecret(provided, expected)) return json(401, { error: "bad_signature" });

  let body: Record<string, unknown>;
  try {
    body = JSON.parse(raw);
  } catch {
    return json(400, { error: "invalid_json" });
  }

  const reference = String(body.reference ?? body.provider_ref ?? "");
  const status = normalizeStatus(body.status);
  if (!reference) return json(400, { error: "missing_reference" });
  if (!status) return json(400, { error: "invalid_status" });

  const intentResponse = await rest(
    `payment_intents?provider_ref=eq.${encodeURIComponent(reference)}&select=id,order_id,status,provider`,
  );
  if (!intentResponse.ok) return json(502, { error: "intent_lookup_failed" });
  const intents = await intentResponse.json() as Array<Record<string, unknown>>;
  const intent = intents?.[0];
  if (!intent) return json(404, { error: "unknown_reference" });

  const orderId = String(intent.order_id);
  if (status === "processing" || intent.status === status) {
    return json(200, { reference, payment_status: intent.status });
  }

  const orderResponse = await rest(`orders?id=eq.${orderId}`, {
    method: "PATCH",
    body: JSON.stringify({ payment_status: status }),
  });
  if (!orderResponse.ok) {
    const detail = await orderResponse.text();
    return json(409, { error: "payment_state_rejected", detail });
  }

  await rest(`payment_intents?id=eq.${intent.id}`, {
    method: "PATCH",
    body: JSON.stringify({ status, updated_at: new Date().toISOString() }),
  });

  return json(200, { reference, order_id: orderId, payment_status: status });
});
