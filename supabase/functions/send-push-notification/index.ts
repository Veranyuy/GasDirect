// GazDirect — localized order pushes through Firebase Cloud Messaging (v1).
//
// The `orders_push_notify` trigger calls this function through pg_net on the
// transitions a customer cares about: depot accepted, depot declined, rider
// picked up, out for delivery, delivered. Only `order_id` is needed: the copy
// and the recipients are read from the database, so a caller can never choose
// the words or the audience.
//
// Duplicates are impossible by construction: `push_deliveries` has one row per
// (order, event), so a replayed call is answered with `skipped: duplicate`
// before any message is sent.
//
// Without the FIREBASE_SERVICE_ACCOUNT_JSON secret the function answers 503
// `push_not_configured` and changes nothing. The order flow is never blocked:
// the trigger ignores the failure.
//
// Secret: FIREBASE_SERVICE_ACCOUNT_JSON — the service-account key downloaded
// from Firebase Console → Project settings → Service accounts → Generate new
// private key. `supabase secrets set FIREBASE_SERVICE_ACCOUNT_JSON="$(cat key.json)"`.
import "jsr:@supabase/functions-js/edge-runtime.d.ts";
import { createClient } from "jsr:@supabase/supabase-js@2";

type ServiceAccount = {
  project_id: string;
  client_email: string;
  private_key: string;
};

type Order = {
  id: string;
  order_status: string | null;
  decline_code: string | null;
  decline_note: string | null;
  customer_id: string | null;
  guest_id: string | null;
  distributor_id: string | null;
};

type Copy = { title: string; body: string };

const EVENT_FOR_STATUS: Record<string, string> = {
  confirmed: "accepted",
  picked_up: "picked_up",
  en_route: "on_the_way",
  on_the_way: "on_the_way",
  in_transit: "on_the_way",
  delivered: "delivered",
};

const DECLINE_REASONS: Record<string, { en: string; fr: string }> = {
  out_of_stock: {
    en: "out of that cylinder brand/size",
    fr: "marque ou format de bouteille épuisé",
  },
  closing_soon: {
    en: "the depot was closing",
    fr: "le dépôt fermait",
  },
  no_rider: {
    en: "no rider available",
    fr: "aucun livreur disponible",
  },
};

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json", "Cache-Control": "no-store" },
  });
}

/// `GD-ABC123`, exactly like the app shows it.
function orderCode(id: string): string {
  const compact = id.replace(/-/g, "");
  return `GD-${compact.slice(0, 6).toUpperCase()}`;
}

/// The event this order is in right now, or null when it is not a push event.
function eventFor(order: Order): string | null {
  if (order.order_status === "cancelled") {
    return order.decline_code ? "declined" : null;
  }
  return EVENT_FOR_STATUS[order.order_status ?? ""] ?? null;
}

function copyFor(event: string, order: Order, locale: "en" | "fr"): Copy {
  const code = orderCode(order.id);
  if (event === "declined") {
    const known = DECLINE_REASONS[order.decline_code ?? ""];
    const reason = known
      ? known[locale]
      : (order.decline_note ?? "").trim() ||
        (locale === "fr" ? "aucun motif indiqué" : "no reason given");
    return locale === "fr"
      ? {
        title: "Le dépôt a refusé votre commande",
        body:
          `La commande ${code} a été refusée : ${reason}. Commandez dans un autre dépôt — cela ne prend qu'une minute.`,
      }
      : {
        title: "The depot declined your order",
        body:
          `Order ${code} was declined: ${reason}. Order from another depot — it only takes a minute.`,
      };
  }

  const copies: Record<string, Record<"en" | "fr", Copy>> = {
    accepted: {
      en: {
        title: "Depot accepted your order",
        body: `Order ${code} is confirmed. A rider will pick it up shortly.`,
      },
      fr: {
        title: "Le dépôt a accepté votre commande",
        body: `La commande ${code} est confirmée. Un livreur la récupérera bientôt.`,
      },
    },
    picked_up: {
      en: {
        title: "Your cylinder is picked up",
        body: `The rider collected order ${code} and is heading to you.`,
      },
      fr: {
        title: "Votre bouteille est récupérée",
        body: `Le livreur a récupéré la commande ${code} et arrive vers vous.`,
      },
    },
    on_the_way: {
      en: {
        title: "Your gas is on the way",
        body: `Order ${code} is out for delivery.`,
      },
      fr: {
        title: "Votre gaz est en route",
        body: `La commande ${code} est en cours de livraison.`,
      },
    },
    delivered: {
      en: {
        title: "Order delivered",
        body: `Order ${code} is delivered. Enjoy your gas!`,
      },
      fr: {
        title: "Commande livrée",
        body: `La commande ${code} est livrée. Profitez de votre gaz !`,
      },
    },
  };

  return copies[event]?.[locale] ?? {
    title: locale === "fr" ? "Mise à jour de commande" : "Order update",
    body: locale === "fr" ? `Commande ${code} mise à jour.` : `Order ${code} updated.`,
  };
}

function base64Url(bytes: Uint8Array): string {
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}

function base64UrlText(text: string): string {
  return base64Url(new TextEncoder().encode(text));
}

/// PKCS#8 PEM → DER bytes, the form WebCrypto imports.
function pemToBytes(pem: string): Uint8Array {
  const body = pem
    .replace(/-----BEGIN PRIVATE KEY-----/, "")
    .replace(/-----END PRIVATE KEY-----/, "")
    .replace(/\s+/g, "");
  const raw = atob(body);
  const bytes = new Uint8Array(raw.length);
  for (let i = 0; i < raw.length; i++) bytes[i] = raw.charCodeAt(i);
  return bytes;
}

/// Google OAuth 2.0: sign a JWT with the service-account key and exchange it
/// for a short-lived access token scoped to FCM.
async function accessToken(account: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  const unsigned = `${base64UrlText(JSON.stringify({ alg: "RS256", typ: "JWT" }))}.${
    base64UrlText(
      JSON.stringify({
        iss: account.client_email,
        scope: "https://www.googleapis.com/auth/firebase.messaging",
        aud: "https://oauth2.googleapis.com/token",
        iat: now,
        exp: now + 3600,
      }),
    )
  }`;

  const key = await crypto.subtle.importKey(
    "pkcs8",
    pemToBytes(account.private_key),
    { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign(
    "RSASSA-PKCS1-v1_5",
    key,
    new TextEncoder().encode(unsigned),
  );
  const assertion = `${unsigned}.${base64Url(new Uint8Array(signature))}`;

  const response = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion,
    }),
  });
  if (!response.ok) {
    throw new Error(`fcm token ${response.status}`);
  }
  const payload = await response.json() as { access_token?: string };
  if (!payload.access_token) throw new Error("fcm token missing");
  return payload.access_token;
}

Deno.serve(async (req: Request) => {
  if (req.method !== "POST") {
    return json(405, { error: "method_not_allowed" });
  }

  let orderId = "";
  try {
    const body = await req.json() as { order_id?: string };
    orderId = (body.order_id ?? "").trim();
  } catch {
    return json(400, { error: "invalid_json" });
  }
  if (!orderId) return json(400, { error: "missing_order_id" });

  const rawAccount = (Deno.env.get("FIREBASE_SERVICE_ACCOUNT_JSON") ?? "").trim();
  if (!rawAccount) {
    // Not configured yet: the app and the order flow keep working.
    console.warn("send-push-notification: FIREBASE_SERVICE_ACCOUNT_JSON missing");
    return json(503, { error: "push_not_configured" });
  }

  let account: ServiceAccount;
  try {
    account = JSON.parse(rawAccount) as ServiceAccount;
  } catch {
    console.error("send-push-notification: service account is not valid JSON");
    return json(503, { error: "push_not_configured" });
  }
  if (!account.project_id || !account.client_email || !account.private_key) {
    console.error("send-push-notification: service account is incomplete");
    return json(503, { error: "push_not_configured" });
  }

  const supabase = createClient(
    Deno.env.get("SUPABASE_URL") ?? "",
    Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "",
    { auth: { persistSession: false } },
  );

  // Critical failures land in the same table the app reports to, so production
  // can be inspected in one place. Logging never blocks the push path.
  const logFailure = async (message: string, detail?: unknown) => {
    try {
      await supabase.from("app_error_logs").insert({
        message: message.slice(0, 1000),
        stack: detail ? String(detail).slice(0, 2000) : null,
        platform: "edge",
        context: "send-push-notification",
      });
    } catch (error) {
      console.error("send-push-notification: error log failed", error);
    }
  };

  const { data: order, error: orderError } = await supabase
    .from("orders")
    .select(
      "id, order_status, decline_code, decline_note, customer_id, guest_id, distributor_id",
    )
    .eq("id", orderId)
    .maybeSingle<Order>();

  if (orderError) {
    console.error("send-push-notification: order lookup failed", orderError.message);
    await logFailure("send-push-notification: order lookup failed", orderError);
    return json(500, { error: "order_lookup_failed" });
  }
  if (!order) return json(404, { error: "order_not_found" });

  const event = eventFor(order);
  if (!event) return json(200, { skipped: "not_a_push_event" });

  // One delivery per event: a replayed trigger never doubles a notification.
  const { error: claimError } = await supabase
    .from("push_deliveries")
    .insert({ order_id: order.id, event });

  if (claimError) {
    if (claimError.code === "23505") {
      return json(200, { skipped: "duplicate" });
    }
    console.error("send-push-notification: claim failed", claimError.message);
    await logFailure("send-push-notification: claim failed", claimError);
    return json(500, { error: "claim_failed" });
  }

  let tokensQuery = supabase
    .from("device_push_tokens")
    .select("token, locale");

  tokensQuery = order.customer_id
    ? tokensQuery.eq("user_id", order.customer_id)
    : tokensQuery.eq("guest_id", order.guest_id ?? "");

  const { data: devices, error: tokenError } = await tokensQuery;
  if (tokenError) {
    console.error("send-push-notification: token lookup failed", tokenError.message);
    await logFailure("send-push-notification: token lookup failed", tokenError);
    return json(500, { error: "token_lookup_failed" });
  }
  if (!devices || devices.length === 0) {
    return json(200, { sent: 0, failed: 0, reason: "no_devices" });
  }

  let bearer: string;
  try {
    bearer = await accessToken(account);
  } catch (error) {
    console.error("send-push-notification: FCM auth failed", error);
    await logFailure("send-push-notification: FCM auth failed", error);
    return json(502, { error: "fcm_auth_failed" });
  }

  let sent = 0;
  let failed = 0;
  const stale: string[] = [];

  for (const device of devices) {
    const locale = device.locale === "fr" ? "fr" : "en";
    const copy = copyFor(event, order, locale);
    const message = {
      message: {
        // `token` stores the Firebase Installation ID the client registers.
        fid: device.token,
        notification: { title: copy.title, body: copy.body },
        data: { type: "order", order_id: order.id, event },
        android: {
          priority: "high",
          notification: { channel_id: "gazdirect_orders", sound: "default" },
        },
        apns: {
          payload: {
            aps: { sound: "default", "thread-id": "gazdirect_orders" },
          },
        },
        webpush: {
          notification: {
            icon: "/GasDirect/icons/Icon-192.png",
            tag: `order-${order.id}`,
          },
        },
      },
    };

    try {
      const response = await fetch(
        `https://fcm.googleapis.com/v1/projects/${account.project_id}/messages:send`,
        {
          method: "POST",
          headers: {
            Authorization: `Bearer ${bearer}`,
            "Content-Type": "application/json",
          },
          body: JSON.stringify(message),
        },
      );

      if (response.ok) {
        sent++;
        continue;
      }

      failed++;
      const detail = await response.text();
      if (response.status === 404 || detail.includes("UNREGISTERED")) {
        stale.push(device.token);
      } else {
        console.error(`fcm ${response.status}`, detail.slice(0, 300));
      }
    } catch (error) {
      failed++;
      console.error("fcm unreachable", error);
    }
  }

  if (stale.length > 0) {
    // The device uninstalled or rotated: drop the dead token.
    const { error } = await supabase
      .from("device_push_tokens")
      .delete()
      .in("token", stale);
    if (error) {
      console.error("send-push-notification: stale cleanup failed", error.message);
    }
  }

  await supabase
    .from("push_deliveries")
    .update({ sent, failed })
    .eq("order_id", order.id)
    .eq("event", event);

  return json(200, { sent, failed });
});
