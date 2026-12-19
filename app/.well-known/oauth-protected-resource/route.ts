import { NextResponse } from "next/server";

export const dynamic = "force-dynamic";

export async function GET() {
  const tenant = process.env.GOVAPPS_ENTRA_TENANT_ID?.trim();
  if (!tenant) return NextResponse.json({ error: "GovApps Entra tenant is not configured." }, { status: 503 });
  return NextResponse.json({
    resource: "https://govapps.wcsports.co.za/api/mcp",
    authorization_servers: [`https://login.microsoftonline.com/${tenant}/v2.0`],
    scopes_supported: ["govapps.read", "govapps.write"],
    bearer_methods_supported: ["header"],
    resource_documentation: "https://govapps.wcsports.co.za",
  }, { headers: { "Cache-Control": "public, max-age=300" } });
}
