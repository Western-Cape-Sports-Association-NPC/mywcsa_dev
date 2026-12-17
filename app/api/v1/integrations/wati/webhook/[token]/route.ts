import { createHash, timingSafeEqual } from "node:crypto";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const MAX_BODY_BYTES = 64 * 1024;

function unauthorized() {
  return Response.json({ error: "Unauthorized webhook request." }, { status: 401 });
}

export async function POST(
  request: Request,
  context: { params: Promise<{ token: string }> },
) {
  const expectedToken = process.env.WATI_WEBHOOK_TOKEN;
  const { token } = await context.params;

  if (!expectedToken || !token || token.length !== expectedToken.length) {
    return unauthorized();
  }

  const supplied = Buffer.from(token);
  const expected = Buffer.from(expectedToken);
  if (!timingSafeEqual(supplied, expected)) return unauthorized();

  const contentType = request.headers.get("content-type") || "";
  if (!contentType.toLowerCase().includes("application/json")) {
    return Response.json({ error: "Content-Type must be application/json." }, { status: 415 });
  }

  const declaredLength = Number(request.headers.get("content-length") || 0);
  if (declaredLength > MAX_BODY_BYTES) {
    return Response.json({ error: "Webhook payload is too large." }, { status: 413 });
  }

  const rawBody = await request.text();
  if (Buffer.byteLength(rawBody, "utf8") > MAX_BODY_BYTES) {
    return Response.json({ error: "Webhook payload is too large." }, { status: 413 });
  }

  let payload: Record<string, unknown>;
  try {
    const parsed: unknown = JSON.parse(rawBody);
    if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
      return Response.json({ error: "Webhook body must be a JSON object." }, { status: 400 });
    }
    payload = parsed as Record<string, unknown>;
  } catch {
    return Response.json({ error: "Invalid JSON payload." }, { status: 400 });
  }

  const supabaseUrl = process.env.SUPABASE_URL || process.env.NEXT_PUBLIC_SUPABASE_URL;
  const supabaseKey = process.env.SUPABASE_SECRET_KEY ||
    process.env.SUPABASE_SERVICE_ROLE_KEY ||
    process.env.SUPABASE_SERVICE_ROLE_SECRET;

  if (!supabaseUrl || !supabaseKey) {
    return Response.json({ error: "Webhook storage is not configured." }, { status: 503 });
  }

  const eventType = String(payload.eventType || payload.type || "unknown").slice(0, 120);
  const eventId = String(
    payload.id || payload.localMessageId || payload.whatsappMessageId || "",
  ).slice(0, 200) || null;
  const eventFingerprint = createHash("sha256").update(rawBody).digest("hex");

  let supabaseResponse: Response;
  try {
    supabaseResponse = await fetch(
      `${supabaseUrl.replace(/\/$/, "")}/rest/v1/konnecthub_wati_events?on_conflict=event_fingerprint`,
      {
        method: "POST",
        headers: {
          apikey: supabaseKey,
          Authorization: `Bearer ${supabaseKey}`,
          "Content-Type": "application/json",
          Prefer: "resolution=ignore-duplicates,return=minimal",
        },
        body: JSON.stringify({
          event_fingerprint: eventFingerprint,
          event_type: eventType,
          event_id: eventId,
          payload,
        }),
        cache: "no-store",
        redirect: "error",
        signal: AbortSignal.timeout(10000),
      },
    );
  } catch {
    return Response.json({ error: "Could not persist webhook event. Wati may retry." }, { status: 503 });
  }

  if (!supabaseResponse.ok) {
    return Response.json({ error: "Could not persist webhook event. Wati may retry." }, { status: 503 });
  }

  return Response.json({
    received: true,
    duplicateSafe: true,
    eventType,
  }, { status: 200, headers: { "Cache-Control": "no-store" } });
}
