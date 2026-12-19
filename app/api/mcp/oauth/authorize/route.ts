import { NextRequest, NextResponse } from "next/server";
import { auth } from "@/auth";
import { db, randomOpaqueToken, sha256, publicOrigin, validRedirectUri, MCP_SCOPES } from "@/lib/mcp/oauth";
export const runtime = "nodejs";
export const dynamic = "force-dynamic";
type Client = { client_id:string; redirect_uris:string[] };
async function operatorAllowed(origin:string,email:string) {
  const key=process.env.GOVAPPS_API_KEY?.trim()||process.env.MYCO_GOVAPPS_API_KEY?.trim();
  if(!key) return false;
  const response=await fetch(origin+"/api/myco/v1/capabilities",{headers:{Authorization:"Bearer "+key,"X-GovApps-Actor-Email":"ebranch@wcsports.co.za","X-GovApps-Principal-Email":email,"X-GovApps-Integration":"eic-mcp"},cache:"no-store",redirect:"error",signal:AbortSignal.timeout(10000)});
  if(!response.ok)return false;
  const data=await response.json() as {operator_role?:string};
  return ["ict","einnovation"].includes(String(data.operator_role||""));
}
export async function GET(request:NextRequest) {
  const q=request.nextUrl.searchParams;
  const responseType=q.get("response_type")||"", clientId=q.get("client_id")||"", redirectUri=q.get("redirect_uri")||"", challenge=q.get("code_challenge")||"", method=q.get("code_challenge_method")||"", state=q.get("state")||"", resource=q.get("resource");
  const fail=(error:string)=>NextResponse.json({error},{status:400});
  if(responseType!=="code"||!clientId||!redirectUri||!challenge||method!=="S256"||!state||state.length>512||!/^[A-Za-z0-9_-]{43,128}$/.test(challenge))return fail("invalid_request");
  const clients=await db<Client[]>("govapps_mcp_oauth_clients?select=client_id,redirect_uris&client_id=eq."+encodeURIComponent(clientId));
  const client=clients[0];
  if(!client||!client.redirect_uris.includes(redirectUri)||!validRedirectUri(redirectUri))return fail("invalid_client_or_redirect_uri");
  const session=await auth();
  const user=session?.user as ({email?:string|null;authProvider?:string;staffMustChange?:boolean}|undefined);
  const email=String(user?.email||"").trim().toLowerCase();
  if(!user||user.authProvider!=="staff-password"||!email){const login=new URL("/login/mcp",publicOrigin(request));login.searchParams.set("returnTo",request.nextUrl.pathname+request.nextUrl.search);return NextResponse.redirect(login);}
  const origin=publicOrigin(request);
  if(user?.staffMustChange)return NextResponse.redirect(new URL("/staff/password",origin));
  if(resource && resource!==origin+"/api/mcp")return fail("invalid_target");
  if(!["wcsa.developers@westerncape.gov.za","ega.einnovation@westerncape.gov.za"].includes(email))return fail("access_denied");
  if(!await operatorAllowed(origin,email))return fail("access_denied");
  const scope=(q.get("scope")||"govapps.read govapps.write").split(/\s+/).filter(Boolean);
  if(scope.some(s=>!(MCP_SCOPES as readonly string[]).includes(s)))return fail("invalid_scope");
  const code=randomOpaqueToken(32);
  await db("govapps_mcp_authorization_codes",{method:"POST",headers:{Prefer:"return=minimal"},body:JSON.stringify({code_hash:sha256(code),client_id:clientId,redirect_uri:redirectUri,email,code_challenge:challenge,code_challenge_method:"S256",scope:scope.join(" "),expires_at:new Date(Date.now()+5*60*1000).toISOString()})});
  const target=new URL(redirectUri);target.searchParams.set("code",code);target.searchParams.set("state",state);target.searchParams.set("iss",origin);
  return NextResponse.redirect(target,{headers:{"Cache-Control":"no-store"}});
}
