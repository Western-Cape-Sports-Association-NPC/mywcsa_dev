import { NextRequest, NextResponse } from "next/server";
import { randomOpaqueToken, db, validRedirectUri } from "@/lib/mcp/oauth";
export const runtime = "nodejs";
export const dynamic = "force-dynamic";
export async function POST(request: NextRequest) {
  let body: { redirect_uris?: unknown; client_name?: unknown };
  try { body = await request.json(); } catch { return NextResponse.json({error:"invalid_client_metadata"}, {status:400}); }
  const uris = Array.isArray(body.redirect_uris) ? body.redirect_uris.filter((v): v is string => typeof v === "string") : [];
  if (!uris.length || uris.length !== (body.redirect_uris as unknown[]).length || uris.some(uri => !validRedirectUri(uri)))
    return NextResponse.json({error:"invalid_redirect_uri",error_description:"Only HTTPS callbacks or localhost loopback callbacks are allowed."},{status:400});
  const client_id = randomOpaqueToken(24);
  await db("govapps_mcp_oauth_clients", {method:"POST",headers:{Prefer:"return=minimal"},body:JSON.stringify({client_id,redirect_uris:uris,client_name:typeof body.client_name==="string"?body.client_name.slice(0,120):null})});
  return NextResponse.json({client_id,client_name:typeof body.client_name==="string"?body.client_name.slice(0,120):"GovApps MCP client",redirect_uris:uris,token_endpoint_auth_method:"none",grant_types:["authorization_code","refresh_token"],response_types:["code"]},{status:201,headers:{"Cache-Control":"no-store"}});
}
