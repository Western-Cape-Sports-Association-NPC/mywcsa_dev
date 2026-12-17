import { NextRequest, NextResponse } from "next/server";
import { createHash, timingSafeEqual } from "node:crypto";
import { supabaseConfig } from "@/lib/ams/supabase";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const responseHeaders = { "Cache-Control": "no-store, private" };
type Payload = Record<string, unknown>;

function stringValue(value: unknown, max = 500): string {
  return typeof value === "string" ? value.trim().slice(0, max) : "";
}

function firstString(payload: Payload, keys: string[], max = 500): string {
  for (const key of keys) {
    const value = stringValue(payload[key], max);
    if (value) return value;
  }
  return "";
}

function matchesSecret(candidate: string, expected: string): boolean {
  const left = Buffer.from(candidate);
  const right = Buffer.from(expected);
  return left.length === right.length && timingSafeEqual(left, right);
}

function jsonError(message: string, status: number) {
  return NextResponse.json({ ok: false, error: message }, { status, headers: responseHeaders });
}

export async function GET() {
  return NextResponse.json(
    { service: "MyWCSA GovApps Wati webhook", status: "online", method: "POST" },
    { headers: responseHeaders },
  );
}

export async function POST(
  request: NextRequest,
  context: { params: Promise<{ secret: string }> },
) {
  const configuredSecret = process.env.WATI_WEBHOOK_SECRET?.trim();
  const { secret } = await context.params;

  if (!configuredSecret || !matchesSecret(secret, configuredSecret)) {
    return jsonError("Unauthorised webhook request.", 401);
  }

  const rawBody = await request.text();
  if (!rawBody || rawBody.length > 20000) {
    return jsonError("Invalid webhook payload size.", 413);
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(rawBody);
  } catch {
    return jsonError("Webhook payload must be valid JSON.", 400);
  }
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    return jsonError("Webhook payload must be a JSON object.", 400);
  }

  const payload = parsed as Payload;
  const eventType = firstString(payload, ["eventType", "event_type", "type"], 100) || "unknown";
  const messageText = firstString(payload, ["text", "message", "messageText"], 4000);
  const senderPhone = firstString(payload, ["waId", "whatsappNumber", "senderPhone", "phone", "from"], 40);
  const senderName = firstString(payload, ["senderName", "username", "name", "contactName"], 160);
  const conversationId = firstString(payload, ["conversationId", "ticketId", "conversation_id"], 160);
  const providerMessageId = firstString(
    payload,
    ["whatsappMessageId", "id", "messageId", "localMessageId"],
    180,
  );
  const eventId = providerMessageId || createHash("sha256").update(rawBody).digest("hex");
  const eventTypeLower = eventType.toLowerCase();
  const direction =
    eventTypeLower.includes("received") ||
    eventTypeLower.includes("newcontactmessage") ||
    eventTypeLower === "message"
      ? "inbound"
      : eventTypeLower.includes("sent") || eventTypeLower.includes("delivered") || eventTypeLower.includes("read")
        ? "outbound_status"
        : "event";

  let providerTimestamp: string | null = null;
  const timestamp = payload.timestamp;
  if (typeof timestamp === "number" || (typeof timestamp === "string" && /^\d{10,13}$/.test(timestamp))) {
    const numeric = Number(timestamp);
    const milliseconds = numeric < 100000000000 ? numeric * 1000 : numeric;
    const date = new Date(milliseconds);
    if (Number.isFinite(date.getTime())) providerTimestamp = date.toISOString();
  }

  try {
    const config = supabaseConfig();
    const result = await fetch(
      `${config.origin}/rest/v1/govapps_wati_events?on_conflict=event_id`,
      {
        method: "POST",
        headers: {
          apikey: config.secret,
          Authorization: `Bearer ${config.secret}`,
          "Content-Type": "application/json",
          Prefer: "resolution=ignore-duplicates,return=minimal",
        },
        body: JSON.stringify([{
          event_id: eventId,
          event_type: eventType,
          direction,
          sender_phone: senderPhone || null,
          sender_name: senderName || null,
          message_text: messageText || null,
          conversation_id: conversationId || null,
          provider_timestamp: providerTimestamp,
        }]),
        cache: "no-store",
        redirect: "error",
        signal: AbortSignal.timeout(10000),
      },
    );

    if (!result.ok) {
      // A non-200 response asks Wati to retry; do not acknowledge an event
      // until Supabase has durably accepted it.
      return jsonError("GovApps could not persist the Wati event.", 503);
    }

    return NextResponse.json(
      { ok: true, accepted: true, eventId },
      { status: 200, headers: responseHeaders },
    );
  } catch {
    return jsonError("GovApps webhook storage is temporarily unavailable.", 503);
  }
}
