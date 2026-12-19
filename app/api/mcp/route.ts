import { NextRequest, NextResponse } from "next/server";
import { timingSafeEqual } from "node:crypto";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

const PROTOCOL_VERSION = "2025-03-26";
const MAX_BODY = 24_000;
const headers = {
  "Cache-Control": "no-store, private",
  "Vary": "Authorization",
  "MCP-Protocol-Version": PROTOCOL_VERSION,
};

type JsonRpc = { jsonrpc?: string; id?: string | number | null; method?: string; params?: Record<string, unknown> };
type ToolArgs = Record<string, unknown>;

function json(body: unknown, status = 200) {
  return NextResponse.json(body, { status, headers });
}
function rpc(id: JsonRpc["id"], result: unknown) {
  return json({ jsonrpc: "2.0", id: id ?? null, result });
}
function rpcError(id: JsonRpc["id"], code: number, message: string) {
  return json({ jsonrpc: "2.0", id: id ?? null, error: { code, message } }, 200);
}
function authorised(req: NextRequest) {
  const expected = process.env.GOVAPPS_API_KEY?.trim() || process.env.MYCO_GOVAPPS_API_KEY?.trim();
  const supplied = req.headers.get("authorization")?.match(/^Bearer\s+(.+)$/i)?.[1]?.trim();
  if (!expected || !supplied) return false;
  const a = Buffer.from(expected), b = Buffer.from(supplied);
  return a.length === b.length && timingSafeEqual(a, b);
}
function textResult(value: unknown, isError = false) {
  return { content: [{ type: "text", text: JSON.stringify(value, null, 2) }], isError };
}
const tools = [
  { name: "govapps_get_organisation", description: "Get the public Western Cape Sports Association NPC organisation profile.", inputSchema: { type: "object", properties: {}, additionalProperties: false } },
  { name: "govapps_get_capabilities", description: "Get the authenticated integration operator's role, permitted operations and data restrictions.", inputSchema: { type: "object", properties: {}, additionalProperties: false } },
  { name: "govapps_list_requests", description: "List up to 100 recent Command Centre service requests visible to the configured GovApps API operator.", inputSchema: { type: "object", properties: {}, additionalProperties: false } },
  { name: "govapps_get_request", description: "Get one Command Centre service request by numeric ID, subject to the operator's role and team scope.", inputSchema: { type: "object", properties: { id: { type: "integer", minimum: 1 } }, required: ["id"], additionalProperties: false } },
  { name: "govapps_list_allocations", description: "List up to 100 equipment/software/access allocations visible to the configured operator.", inputSchema: { type: "object", properties: {}, additionalProperties: false } },
  { name: "govapps_create_request", description: "Create a Command Centre request through existing GovApps validation, role checks and audit logging. Does not create accounts or grant access.", inputSchema: { type: "object", properties: { kind: { type: "string", enum: ["support","staff_account","business_partner","access","device","software","other"] }, title: { type: "string", minLength: 5, maxLength: 140 }, description: { type: "string", minLength: 10, maxLength: 4000 }, priority: { type: "string", enum: ["low","normal","high","critical"] }, target_email: { type: "string", maxLength: 254 }, wcsa_id: { type: "string", maxLength: 80 } }, required: ["kind","title","description"], additionalProperties: false } },
  { name: "govapps_update_request", description: "Update a request's status, assignment team, WCSA assignee and external confirmation reference through GovApps control RPCs and audit logging.", inputSchema: { type: "object", properties: { id: { type: "integer", minimum: 1 }, status: { type: "string", enum: ["new","triage","assigned","awaiting_approval","approved","in_progress","resolved","rejected","closed"] }, team: { type: "string", enum: ["servicedesk","einnovation","bit","ict"] }, assignee: { type: "string", maxLength: 254 }, external_reference: { type: "string", maxLength: 160 } }, required: ["id","status","team"], additionalProperties: false } },
  { name: "govapps_create_allocation", description: "Record an allocation through GovApps control RPCs and audit logging. This records an allocation; it does not remotely issue a device, licence or access permission.", inputSchema: { type: "object", properties: { category: { type: "string", enum: ["device","software","licence","access"] }, item_name: { type: "string", minLength: 3, maxLength: 140 }, recipient_email: { type: "string", maxLength: 254 }, asset_tag: { type: "string", maxLength: 100 }, note: { type: "string", maxLength: 1500 }, reference_request_id: { type: "integer", minimum: 1 } }, required: ["category","item_name","recipient_email"], additionalProperties: false } },
  { name: "govapps_update_allocation", description: "Update the lifecycle status of an existing allocation through GovApps control RPCs and audit logging.", inputSchema: { type: "object", properties: { id: { type: "integer", minimum: 1 }, status: { type: "string", enum: ["allocated","returned","retired","revoked"] } }, required: ["id","status"], additionalProperties: false } },
] as const;

async function callGovApps(req: NextRequest, path: string, method = "GET", body?: ToolArgs) {
  const url = new URL("/api/myco/v1/" + path, req.nextUrl.origin);
  const response = await fetch(url, {
    method,
    headers: {
      Authorization: req.headers.get("authorization") ?? "",
      ...(body ? { "Content-Type": "application/json" } : {}),
    },
    ...(body ? { body: JSON.stringify(body) } : {}),
    cache: "no-store",
    redirect: "error",
    signal: AbortSignal.timeout(12_000),
  });
  const data: unknown = await response.json().catch(() => ({ error: "GovApps returned an unreadable response." }));
  return { ok: response.ok, status: response.status, data };
}

async function handleTool(req: NextRequest, name: string, args: ToolArgs) {
  const routes: Record<string, { path: string; method?: string; body?: ToolArgs }> = {
    govapps_get_organisation: { path: "organisation" },
    govapps_get_capabilities: { path: "capabilities" },
    govapps_list_requests: { path: "requests" },
    govapps_get_request: { path: "requests/" + encodeURIComponent(String(args.id)) },
    govapps_list_allocations: { path: "allocations" },
    govapps_create_request: { path: "commands", method: "POST", body: { ...args, action: "create_request" } },
    govapps_update_request: { path: "commands", method: "POST", body: { ...args, action: "update_request" } },
    govapps_create_allocation: { path: "commands", method: "POST", body: { ...args, action: "create_allocation" } },
    govapps_update_allocation: { path: "commands", method: "POST", body: { ...args, action: "update_allocation" } },
  };
  const route = routes[name];
  if (!route) return textResult({ error: "Unknown GovApps tool." }, true);
  const result = await callGovApps(req, route.path, route.method, route.body);
  return textResult(result.data, !result.ok);
}

export async function POST(req: NextRequest) {
  if (!authorised(req)) return json({ error: "Unauthorised" }, 401);
  const raw = await req.text();
  if (raw.length > MAX_BODY) return json({ error: "Request too large" }, 413);
  let message: JsonRpc;
  try {
    message = JSON.parse(raw) as JsonRpc;
  } catch {
    return json({ error: "Invalid JSON" }, 400);
  }
  if (message.jsonrpc !== "2.0" || typeof message.method !== "string") {
    return rpcError(message.id, -32600, "Invalid JSON-RPC request.");
  }
  const params = message.params ?? {};
  if (message.method === "notifications/initialized" || message.method.startsWith("notifications/")) {
    return new NextResponse(null, { status: 202, headers });
  }
  if (message.method === "initialize") {
    return rpc(message.id, {
      protocolVersion: PROTOCOL_VERSION,
      capabilities: { tools: { listChanged: false } },
      serverInfo: { name: "wcsa-govapps-mcp", version: "1.0.0" },
      instructions: "WCSA GovApps MCP server. All tools run through the existing GovApps API operator identity, role/team restrictions, control RPCs and audit logging. Restricted HR, payroll, PERSAL, medical/wellness and youth personal records are not available.",
    });
  }
  if (message.method === "ping") return rpc(message.id, {});
  if (message.method === "tools/list") return rpc(message.id, { tools });
  if (message.method === "tools/call") {
    const name = typeof params.name === "string" ? params.name : "";
    const args = params.arguments && typeof params.arguments === "object" && !Array.isArray(params.arguments)
      ? params.arguments as ToolArgs : {};
    const known = tools.some(tool => tool.name === name);
    if (!known) return rpcError(message.id, -32602, "Unknown GovApps tool.");
    try {
      return rpc(message.id, await handleTool(req, name, args));
    } catch {
      return rpc(message.id, textResult({ error: "GovApps is temporarily unavailable. Try again shortly." }, true));
    }
  }
  return rpcError(message.id, -32601, "Method not found.");
}

export async function GET(req: NextRequest) {
  if (!authorised(req)) return json({ error: "Unauthorised" }, 401);
  return json({ error: "This MCP endpoint uses Streamable HTTP POST. GET event streams are not enabled." }, 405);
}

export async function DELETE(req: NextRequest) {
  if (!authorised(req)) return json({ error: "Unauthorised" }, 401);
  return json({ error: "This stateless MCP endpoint does not create sessions." }, 405);
}
