import { NextRequest, NextResponse } from "next/server";
import { publicOrigin } from "@/lib/mcp/oauth";
export const dynamic = "force-dynamic";
export async function GET(request: NextRequest) {
  const origin = publicOrigin(request);
  return NextResponse.json({
    issuer: origin,
    authorization_endpoint: origin + "/api/mcp/oauth/authorize",
    token_endpoint: origin + "/api/mcp/oauth/token",
    registration_endpoint: origin + "/api/mcp/oauth/register",
    response_types_supported: ["code"],
    grant_types_supported: ["authorization_code", "refresh_token"],
    code_challenge_methods_supported: ["S256"],
    token_endpoint_auth_methods_supported: ["none"],
    scopes_supported: ["govapps.read", "govapps.write"],
    authorization_response_iss_parameter_supported: true
  }, { headers: { "Cache-Control": "public, max-age=300" } });
}
