import { NextRequest, NextResponse } from "next/server";
import { db, rpc, randomOpaqueToken, sha256, challengeS256 } from "@/lib/mcp/oauth";
export const runtime = "nodejs";
export const dynamic = "force-dynamic";
type Client={client_id:string};
type CodeRow={email:string;scope:string;code_challenge:string};
type RefreshRow={email:string;scope:string};
function response(body:unknown,status=200){return NextResponse.json(body,{status,headers:{"Cache-Control":"no-store",Pragma:"no-cache"}});}
export async function POST(request:NextRequest){
  const form=await request.formData().catch(()=>null);
  if(!form)return response({error:"invalid_request"},400);
  const grant=String(form.get("grant_type")||""),clientId=String(form.get("client_id")||"");
  if(!clientId)return response({error:"invalid_client"},401);
  const clients=await db<Client[]>("govapps_mcp_oauth_clients?select=client_id&client_id=eq."+encodeURIComponent(clientId));
  if(!clients.length)return response({error:"invalid_client"},401);
  let identity: {email:string;scope:string}|undefined;
  if(grant==="authorization_code"){
    const code=String(form.get("code")||""),redirectUri=String(form.get("redirect_uri")||""),verifier=String(form.get("code_verifier")||"");
    if(!code||!redirectUri||!/^[A-Za-z0-9._~-]{43,128}$/.test(verifier))return response({error:"invalid_grant"},400);
    const rows=await db<CodeRow[]>("govapps_mcp_authorization_codes?select=email,scope,code_challenge&code_hash=eq."+sha256(code)+"&client_id=eq."+encodeURIComponent(clientId)+"&redirect_uri=eq."+encodeURIComponent(redirectUri)+"&expires_at=gt."+encodeURIComponent(new Date().toISOString()));
    const row=rows[0];if(!row||challengeS256(verifier)!==row.code_challenge)return response({error:"invalid_grant"},400);
    const consumed=await rpc<CodeRow[]>("govapps_mcp_consume_code",{p_code_hash:sha256(code),p_client_id:clientId,p_redirect_uri:redirectUri});
    if(!consumed?.length)return response({error:"invalid_grant"},400);
    identity={email:consumed[0].email,scope:consumed[0].scope};
  } else if(grant==="refresh_token"){
    const refresh=String(form.get("refresh_token")||"");if(!refresh)return response({error:"invalid_grant"},400);
    const rows=await rpc<RefreshRow[]>("govapps_mcp_consume_refresh",{p_token_hash:sha256(refresh),p_client_id:clientId});
    if(!rows?.length)return response({error:"invalid_grant"},400);
    identity={email:rows[0].email,scope:rows[0].scope};
  } else return response({error:"unsupported_grant_type"},400);
  const access=randomOpaqueToken(),refresh=randomOpaqueToken();
  await db("govapps_mcp_tokens",{method:"POST",headers:{Prefer:"return=minimal"},body:JSON.stringify([
    {token_hash:sha256(access),token_type:"access",client_id:clientId,email:identity.email,scope:identity.scope,expires_at:new Date(Date.now()+30*60*1000).toISOString()},
    {token_hash:sha256(refresh),token_type:"refresh",client_id:clientId,email:identity.email,scope:identity.scope,expires_at:new Date(Date.now()+8*60*60*1000).toISOString()}
  ])});
  return response({access_token:access,token_type:"Bearer",expires_in:1800,refresh_token:refresh,scope:identity.scope});
}
