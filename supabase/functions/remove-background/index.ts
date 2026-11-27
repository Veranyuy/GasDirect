// GazDirect — cut the background out of an uploaded photo with ApyHub.
//
// The customer app posts a multipart upload (field `image`) here; this function
// forwards the same bytes to ApyHub's documented remove-background endpoint and
// streams ApyHub's transparent PNG back as `image/png`. APY_TOKEN stays a
// Supabase Edge Function secret: it is never bundled into the Flutter client.
//
// Nothing is persisted. The upload is validated, passed on and dropped, so a
// failed or rejected call leaves the customer's original photo untouched in the
// app. ApyHub's cutouts are good, not perfect: hair, thin straps and glossy
// bottle shoulders can keep a faint fringe.
//
// Secret: APY_TOKEN — `supabase secrets set APY_TOKEN=...` in production, or
// `supabase/functions/.env` for `supabase functions serve` (see .env.example).
import "jsr:@supabase/functions-js/edge-runtime.d.ts";

const CORS_HEADERS = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers":
    "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

/// Multipart upload in, binary PNG download out — ApyHub's documented pairing.
const APY_ENDPOINT =
  "https://api.eu.apyhub.com/apyhub/remove-background-from-images/multi-part/download";

/// One phone photo in memory, not a video or a scan bundle.
const MAX_BYTES = 10 * 1024 * 1024;

const PNG_MAGIC = [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a];

function json(status: number, body: Record<string, unknown>): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...CORS_HEADERS, "Content-Type": "application/json" },
  });
}

function startsWith(bytes: Uint8Array, magic: readonly number[]): boolean {
  if (bytes.length < magic.length) return false;
  return magic.every((value, index) => bytes[index] === value);
}

/// Sniff the format rather than trusting a client-supplied MIME type.
function sniff(bytes: Uint8Array): { ext: string; mime: string } | null {
  if (startsWith(bytes, PNG_MAGIC)) return { ext: "png", mime: "image/png" };
  if (startsWith(bytes, [0xff, 0xd8, 0xff])) {
    return { ext: "jpg", mime: "image/jpeg" };
  }
  if (
    startsWith(bytes, [0x52, 0x49, 0x46, 0x46]) &&
    startsWith(bytes.subarray(8), [0x57, 0x45, 0x42, 0x50])
  ) {
    return { ext: "webp", mime: "image/webp" };
  }
  return null;
}

Deno.serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: CORS_HEADERS });
  }
  if (req.method !== "POST") return json(405, { error: "method_not_allowed" });

  const token = (Deno.env.get("APY_TOKEN") ?? "").trim();
  if (!token) return json(503, { error: "background_removal_not_configured" });

  const contentType = (req.headers.get("content-type") ?? "").toLowerCase();
  if (!contentType.startsWith("multipart/form-data")) {
    return json(415, { error: "multipart_required" });
  }

  let upload: FormDataEntryValue | null;
  try {
    upload = (await req.formData()).get("image");
  } catch {
    return json(400, { error: "invalid_upload" });
  }
  if (!(upload instanceof File)) return json(400, { error: "missing_image" });
  if (upload.size === 0) return json(400, { error: "empty_image" });
  if (upload.size > MAX_BYTES) return json(413, { error: "image_too_large" });

  const bytes = new Uint8Array(await upload.arrayBuffer());
  const kind = sniff(bytes);
  if (!kind) return json(415, { error: "unsupported_image" });

  const form = new FormData();
  form.append(
    "image",
    new File([bytes], `upload.${kind.ext}`, { type: kind.mime }),
  );

  let upstream: Response;
  try {
    upstream = await fetch(APY_ENDPOINT, {
      method: "POST",
      headers: { "apy-token": token },
      body: form,
    });
  } catch (error) {
    console.error("apyhub unreachable", error);
    return json(502, { error: "background_removal_unreachable" });
  }

  if (!upstream.ok) {
    // ApyHub's error text stays in the logs; the app only needs the code.
    const detail = await upstream.text();
    console.error(`apyhub ${upstream.status}`, detail.slice(0, 500));
    return json(502, {
      error: upstream.status === 401 || upstream.status === 403
        ? "background_removal_unauthorized"
        : "background_removal_failed",
    });
  }

  const png = new Uint8Array(await upstream.arrayBuffer());
  if (!startsWith(png, PNG_MAGIC)) {
    console.error("apyhub returned a payload without a PNG header");
    return json(502, { error: "background_removal_failed" });
  }

  return new Response(png, {
    headers: {
      ...CORS_HEADERS,
      "Content-Type": "image/png",
      "Content-Disposition": 'attachment; filename="gazdirect-cutout.png"',
      "Cache-Control": "no-store",
    },
  });
});