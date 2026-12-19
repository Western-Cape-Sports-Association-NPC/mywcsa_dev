import { NextRequest, NextResponse } from "next/server";
import { publicOrigin } from "@/lib/mcp/oauth";
export const dynamic = "force-dynamic";
export async function GET(request: NextRequest) {
  const origin = publicOrigin(request);
  return NextResponse.json({
    resource: origin + "/api/mcp",
    authorization_servers: [origin],
    bearer_methods_supported: ["header"],
    scopes_supported: ["govapps.read", "govapps.write"],
    resource_documentation: origin + "/docs/integrations/govapps-mcp-server"
  }, { headers: { "Cache-Control": "public, max-age=300" } });
}
