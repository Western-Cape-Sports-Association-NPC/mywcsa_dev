import { NextRequest, NextResponse } from "next/server";
import { createPublicKey, verify as verifySignature } from "node:crypto";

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
type EntraClaims = { aud?: string; iss?: string; tid?: string; exp?: number; nbf?: number; scp?: string; preferred_username?: string; upn?: string; email?: string };
type Jwk = { kid: string; n: string; e: string; kty: string; use?: string; alg?: string };
let jwksCache: { expires: number; keys: Jwk[] } | undefined;

function json(body: unknown, status = 200, extraHeaders: Record<string, string> = {}) {
  return NextResponse.json(body, { status, headers: { ...headers, ...extraHeaders } });
}
function rpc(id: JsonRpc["id"], result: unknown) {
  return json({ jsonrpc: "2.0", id: id ?? null, result });
}
function rpcError(id: JsonRpc["id"], code: number, message: string) {
  return json({ jsonrpc: "2.0", id: id ?? null, error: { code, message } }, 200);
}
function textResult(value: unknown, isError = false) {
  return { content: [{ type: "text", text: JSON.stringify(value, null, 2) }], isError };
}
function b64url(value: string) {
  return Buffer.from(value, "base64url");
}
async function getJwks(tenant: string): Promise<Jwk[]> {
  if (jwksCache && jwksCache.expires > Date.now()) return jwksCache.keys;
  const discovery = await fetch(`https://login.microsoftonline.com/${tenant}/v2.0/.well-known/openid-configuration`, { cache: "no-store", redirect: "error", signal: AbortSignal.timeout(8000) });
  if (!discovery.ok) throw new Error("Microsoft identity discovery is unavailable.");
  const metadata = await discovery.json() as { jwks_uri?: string };
  if (!metadata.jwks_uri) throw new Error("Microsoft identity signing keys are unavailable.");
  const response = await fetch(metadata.jwks_uri, { cache: "no-store", redirect: "error", signal: AbortSignal.timeout(8000) });
  if (!response.ok) throw new Error("Microsoft identity signing keys are unavailable.");
  const data = await response.json() as { keys?: Jwk[] };
  const keys = Array.isArray(data.keys) ? data.keys : [];
  jwksCache = { keys, expires: Date.now() + 60 * 60 * 1000 };
  return keys;
}
async function authenticate(req: NextRequest): Promise<{ claims: EntraClaims; scopes: Set<string> } | null> {
  const tenant = process.env.GOVAPPS_ENTRA_TENANT_ID?.trim();
  const audience = process.env.GOVAPPS_ENTRA_API_AUDIENCE?.trim();
  const token = req.headers.get("authorization")?.match(/^Bearer\s+(.+)$/i)?.[1]?.trim();
  if (!tenant || !audience || !token) return null;
  const parts = token.split(".");
  if (parts.length !== 3) return null;
  try {
    const header = JSON.parse(b64url(parts[0]).toString("utf8")) as { alg?: string; kid?: string };
    const claims = JSON.parse(b64url(parts[1]).toString("utf8")) as EntraClaims;
    if (header.alg !== "RS256" || !header.kid || claims.tid !== tenant || claims.aud !== audience ||
      claims.iss !== `https://login.microsoftonline.com/${tenant}/v2.0` ||
      !claims.exp || claims.exp <= Math.floor(Date.now() / 1000) ||
      (claims.nbf && claims.nbf > Math.floor(Date.now() / 1000))) return null;
    const jwk = (await getJwks(tenant)).find(key => key.kid === header.kid && key.kty === "RSA");
    if (!jwk) return null;
    const key = createPublicKey({ key: { kty: jwk.kty, n: jwk.n, e: jwk.e }, format: "jwk" });
    const signed = Buffer.from(parts[0] + "." + parts[1]);
    if (!verifySignature("RSA-SHA256", signed, key, b64url(parts[2]))) return null;
    const email = (claims.preferred_username || claims.upn || claims.email || "").toLowerCase();
    const allowed = (process.env.GOVAPPS_MCP_ALLOWED_EMAILS || process.env.GOVAPPS_API_ACTOR_EMAIL || "")
      .split(",").map(value => value.trim().toLowerCase()).filter(Boolean);
    if (!email.endsWith("@wcsports.co.za") || !allowed.includes(email)) return null;
    return { claims, scopes: new Set((claims.scp || "").split(/\s+/).filter(Boolean)) };
  } catch {
    return null;
  }
}
const tools = [
  { name: "govapps_get_organisation", description: "Get the public Western Cape Sports Association NPC organisation profile.", inputSchema: { type: "object", properties: {}, additionalProperties: false }, scope: "govapps.read" },
  { name: "govapps_get_capabilities", description: "Get the authenticated integration operator's role, permitted operations and data restrictions.", inputSchema: { type: "object", properties: {}, additionalProperties: false }, scope: "govapps.read" },
  { name: "govapps_list_requests", description: "List Command Centre service requests visible to the configured GovApps API operator.", inputSchema: { type: "object", properties: {}, additionalProperties: false }, scope: "govapps.read" },
  { name: "govapps_get_request", description: "Get one Command Centre service request by numeric ID, subject to role and team scope.", inputSchema: { type: "object", properties: { id: { type: "integer", minimum: 1 } }, required: ["id"], additionalProperties: false }, scope: "govapps.read" },
  { name: "govapps_list_allocations", description: "List equipment/software/access allocations visible to the configured operator.", inputSchema: { type: "object", properties: {}, additionalProperties: false }, scope: "govapps.read" },
  { name: "govapps_create_request", description: "Create a Command Centre request through existing GovApps validation, role checks and audit logging.", inputSchema: { type: "object", properties: { kind: { type: "string", enum: ["support","staff_account","business_partner","access","device","software","other"] }, title: { type: "string", minLength: 5, maxLength: 140 }, description: { type: "string", minLength: 10, maxLength: 4000 }, priority: { type: "string", enum: ["low","normal","high","critical"] }, target_email: { type: "string", maxLength: 254 }, wcsa_id: { type: "string", maxLength: 80 } }, required: ["kind","title","description"], additionalProperties: false }, scope: "govapps.write" },
  { name: "govapps_update_request", description: "Update request status, assignment team, assignee and confirmation reference through GovApps control RPCs.", inputSchema: { type: "object", properties: { id: { type: "integer", minimum: 1 }, status: { type: "string", enum: ["new","triage","assigned","awaiting_approval","approved","in_progress","resolved","rejected","closed"] }, team: { type: "string", enum: ["servicedesk","einnovation","bit","ict"] }, assignee: { type: "string", maxLength: 254 }, external_reference: { type: "string", maxLength: 160 } }, required: ["id","status","team"], additionalProperties: false }, scope: "govapps.write" },
  { name: "govapps_create_allocation", description: "Record an allocation through GovApps control RPCs and audit logging.", inputSchema: { type: "object", properties: { category: { type: "string", enum: ["device","software","licence","access"] }, item_name: { type: "string", minLength: 3, maxLength: 140 }, recipient_email: { type: "string", maxLength: 254 }, asset_tag: { type: "string", maxLength: 100 }, note: { type: "string", maxLength: 1500 }, reference_request_id: { type: "integer", minimum: 1 } }, required: ["category","item_name","recipient_email"], additionalProperties: false }, scope: "govapps.write" },
  { name: "govapps_update_allocation", description: "Update the lifecycle status of an existing allocation through GovApps control RPCs and audit logging.", inputSchema: { type: "object", properties: { id: { type: "integer", minimum: 1 }, status: { type: "string", enum: ["allocated","returned","retired","revoked"] } }, required: ["id","status"], additionalProperties: false }, scope: "govapps.write" },
] as const;

async function callGovApps(req: NextRequest, path: string, method = "GET", body?: ToolArgs) {
  const internalKey = process.env.GOVAPPS_API_KEY?.trim() || process.env.MYCO_GOVAPPS_API_KEY?.trim();
  if (!internalKey) throw new Error("GovApps internal API credential is not configured.");
  const url = new URL("/api/myco/v1/" + path, req.nextUrl.origin);
  const response = await fetch(url, {
    method,
    headers: { Authorization: "Bearer " + internalKey, ...(body ? { "Content-Type": "application/json" } : {}) },
    ...(body ? { body: JSON.stringify(body) } : {}),
    cache: "no-store", redirect: "error", signal: AbortSignal.timeout(12_000),
  });
  const data: unknown = await response.json().catch(() => ({ error: "GovApps returned an unreadable response." }));
  return { ok: response.ok, status: response.status, data };
}
async function handleTool(req: NextRequest, name: string, args: ToolArgs) {
  const routes: Record<string, { path: string; method?: string; body?: ToolArgs }> = {
    govapps_get_organisation: { path: "organisation" }, govapps_get_capabilities: { path: "capabilities" },
    govapps_list_requests: { path: "requests" }, govapps_get_request: { path: "requests/" + encodeURIComponent(String(args.id)) },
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
  const identity = await authenticate(req);
  if (!identity) return json({ error: "Unauthorised", error_description: "A valid WCSA Microsoft Entra access token with the required GovApps audience is required." }, 401, {
    "WWW-Authenticate": 'Bearer authorization_uri="https://login.microsoftonline.com/organizations/oauth2/v2.0/authorize", resource_metadata="https://govapps.wcsports.co.za/.well-known/oauth-protected-resource"',
  });
  const raw = await req.text();
  if (raw.length > MAX_BODY) return json({ error: "Request too large" }, 413);
  let message: JsonRpc;
  try { message = JSON.parse(raw) as JsonRpc; } catch { return json({ error: "Invalid JSON" }, 400); }
  if (message.jsonrpc !== "2.0" || typeof message.method !== "string") return rpcError(message.id, -32600, "Invalid JSON-RPC request.");
  const params = message.params ?? {};
  if (message.method === "notifications/initialized" || message.method.startsWith("notifications/")) return new NextResponse(null, { status: 202, headers });
  if (message.method === "initialize") return rpc(message.id, {
    protocolVersion: PROTOCOL_VERSION, capabilities: { tools: { listChanged: false } },
    serverInfo: { name: "wcsa-govapps-mcp", version: "1.1.0" },
    instructions: "WCSA GovApps MCP protected by Microsoft Entra OAuth access tokens. Requires govapps.read for read tools and govapps.write for write tools. Existing GovApps operator roles, team restrictions, validation and audit logging remain authoritative.",
  });
  if (message.method === "ping") return rpc(message.id, {});
  if (message.method === "tools/list") return rpc(message.id, { tools: tools.map(({ scope, ...tool }) => ({ ...tool, annotations: { readOnlyHint: scope === "govapps.read", destructiveHint: false, openWorldHint: false } })) });
  if (message.method === "tools/call") {
    const name = typeof params.name === "string" ? params.name : "";
    const args = params.arguments && typeof params.arguments === "object" && !Array.isArray(params.arguments) ? params.arguments as ToolArgs : {};
    const tool = tools.find(item => item.name === name);
    if (!tool) return rpcError(message.id, -32602, "Unknown GovApps tool.");
    if (!identity.scopes.has(tool.scope)) return rpc(message.id, textResult({ error: "Insufficient OAuth scope.", required_scope: tool.scope }, true));
    try { return rpc(message.id, await handleTool(req, name, args)); }
    catch { return rpc(message.id, textResult({ error: "GovApps is temporarily unavailable. Try again shortly." }, true)); }
  }
  return rpcError(message.id, -32601, "Method not found.");
}
export async function GET() {
  return json({ error: "MCP uses Streamable HTTP POST. OAuth-protected resource metadata is available at /.well-known/oauth-protected-resource." }, 405);
}
export async function DELETE() {
  return json({ error: "This stateless MCP endpoint does not create sessions." }, 405);
}
