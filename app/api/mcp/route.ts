import { NextRequest, NextResponse } from "next/server";
import { db, sha256 } from "@/lib/mcp/oauth";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
const PROTOCOL_VERSION = "2025-03-26";
const MAX_BODY = 32_000;
const headers = { "Cache-Control": "no-store, private", Vary: "Authorization", "MCP-Protocol-Version": PROTOCOL_VERSION };
type Rpc = { jsonrpc?: string; id?: string | number | null; method?: string; params?: Record<string, unknown> };
type Args = Record<string, unknown>;
function json(body: unknown, status = 200, extra: Record<string,string> = {}) { return NextResponse.json(body,{status,headers:{...headers,...extra}}); }
function rpc(id: Rpc["id"], result: unknown) { return json({jsonrpc:"2.0",id:id??null,result}); }
function rpcError(id: Rpc["id"], code: number, message: string) { return json({jsonrpc:"2.0",id:id??null,error:{code,message}},200); }
function result(value: unknown, isError = false) { return {content:[{type:"text",text:JSON.stringify(value,null,2)}],isError}; }

async function authenticate(req:NextRequest): Promise<{email:string;scopes:Set<string>}|null> {
  try {
    const header=req.headers.get("authorization")||"";
    const match=header.match(/^Bearer ([A-Za-z0-9_-]{32,})$/);
    if(!match)return null;
    const rows=await db<Array<{email:string;scope:string}>>("govapps_mcp_tokens?select=email,scope,expires_at&token_type=eq.access&token_hash=eq."+sha256(match[1])+"&expires_at=gt."+encodeURIComponent(new Date().toISOString()));
    const token=rows[0];
    if(!token || !["wcsa.developers@westerncape.gov.za","ega.einnovation@westerncape.gov.za"].includes(token.email))return null;
    const accounts=await db<Array<{email:string}>>("govapps_staff_password_accounts?select=email&email=eq."+encodeURIComponent(token.email)+"&enabled=eq.true&must_change=eq.false&limit=1");
    if(!accounts.length)return null;
    const scopes=new Set(token.scope.split(/\s+/).filter(Boolean));
    return {email:token.email,scopes};
  } catch { return null; }
}

const toolDefinitions = [
  {name:"govapps_get_organisation",description:"Read the public WCSA organisation profile.",inputSchema:{type:"object",properties:{},additionalProperties:false},scope:"govapps.read",readOnly:true},
  {name:"govapps_get_capabilities",description:"Read the current operator's GovApps API permissions and security restrictions.",inputSchema:{type:"object",properties:{},additionalProperties:false},scope:"govapps.read",readOnly:true},
  {name:"govapps_list_apps",description:"List active GovApps launcher applications and their published metadata. This catalogue does not grant access to an application.",inputSchema:{type:"object",properties:{},additionalProperties:false},scope:"govapps.read",readOnly:true},
  {name:"govapps_get_app",description:"Get one active GovApps application by slug, including its route and availability label. This does not grant access.",inputSchema:{type:"object",properties:{slug:{type:"string",pattern:"^[a-z0-9-]+$"}},required:["slug"],additionalProperties:false},scope:"govapps.read",readOnly:true},
  {name:"govapps_list_requests",description:"List Command Centre requests visible to the signed-in and authorised WCSA operator.",inputSchema:{type:"object",properties:{},additionalProperties:false},scope:"govapps.read",readOnly:true},
  {name:"govapps_get_request",description:"Read one Command Centre request by ID, subject to operator and team permissions.",inputSchema:{type:"object",properties:{id:{type:"integer",minimum:1}},required:["id"],additionalProperties:false},scope:"govapps.read",readOnly:true},
  {name:"govapps_list_allocations",description:"List Command Centre allocations visible to the signed-in and authorised WCSA operator.",inputSchema:{type:"object",properties:{},additionalProperties:false},scope:"govapps.read",readOnly:true},
  {name:"govapps_create_request",description:"Create a Command Centre request using existing validation, role enforcement and database audit logging.",inputSchema:{type:"object",properties:{kind:{type:"string",enum:["support","staff_account","business_partner","access","device","software","other"]},title:{type:"string",minLength:5,maxLength:140},description:{type:"string",minLength:10,maxLength:4000},priority:{type:"string",enum:["low","normal","high","critical"]},target_email:{type:"string",maxLength:254},wcsa_id:{type:"string",maxLength:80}},required:["kind","title","description"],additionalProperties:false},scope:"govapps.write",readOnly:false},
  {name:"govapps_update_request",description:"Update an existing Command Centre request through the existing role-checked control RPC.",inputSchema:{type:"object",properties:{id:{type:"integer",minimum:1},status:{type:"string",enum:["new","triage","assigned","awaiting_approval","approved","in_progress","resolved","rejected","closed"]},team:{type:"string",enum:["servicedesk","einnovation","bit","ict"]},assignee:{type:"string",maxLength:254},external_reference:{type:"string",maxLength:160}},required:["id","status","team"],additionalProperties:false},scope:"govapps.write",readOnly:false},
  {name:"govapps_create_allocation",description:"Create a Command Centre device, software, licence or access allocation through audited control RPCs.",inputSchema:{type:"object",properties:{category:{type:"string",enum:["device","software","licence","access"]},item_name:{type:"string",minLength:3,maxLength:140},recipient_email:{type:"string",maxLength:254},asset_tag:{type:"string",maxLength:100},note:{type:"string",maxLength:1500},reference_request_id:{type:"integer",minimum:1}},required:["category","item_name","recipient_email"],additionalProperties:false},scope:"govapps.write",readOnly:false},
  {name:"govapps_update_allocation",description:"Update an allocation's status through the existing audited control RPC.",inputSchema:{type:"object",properties:{id:{type:"integer",minimum:1},status:{type:"string",enum:["allocated","returned","retired","revoked"]}},required:["id","status"],additionalProperties:false},scope:"govapps.write",readOnly:false}
] as const;

async function callApi(req:NextRequest,email:string,path:string,method="GET",body?:Args) {
  const key=process.env.GOVAPPS_API_KEY?.trim()||process.env.MYCO_GOVAPPS_API_KEY?.trim();
  if(!key) throw new Error("GovApps internal API credential is not configured.");
  const response=await fetch(new URL("/api/myco/v1/"+path,req.nextUrl.origin),{
    method,headers:{Authorization:"Bearer "+key,"X-GovApps-Actor-Email":"ebranch@wcsports.co.za","X-GovApps-Principal-Email":email,"X-GovApps-Integration":"eic-mcp",...(body?{"Content-Type":"application/json"}:{})},
    ...(body?{body:JSON.stringify(body)}:{}),cache:"no-store",redirect:"error",signal:AbortSignal.timeout(12000)
  });
  const data:unknown=await response.json().catch(()=>({error:"GovApps returned an unreadable response."}));
  return {ok:response.ok,status:response.status,data};
}
async function execute(req:NextRequest,email:string,name:string,args:Args) {
  const routes:Record<string,{path:string;method?:string;body?:Args}> = {
    govapps_get_organisation:{path:"organisation"},govapps_get_capabilities:{path:"capabilities"},
    govapps_list_apps:{path:"apps"},govapps_get_app:{path:"apps/"+encodeURIComponent(String(args.slug))},
    govapps_list_requests:{path:"requests"},govapps_get_request:{path:"requests/"+encodeURIComponent(String(args.id))},
    govapps_list_allocations:{path:"allocations"},
    govapps_create_request:{path:"commands",method:"POST",body:{...args,action:"create_request"}},
    govapps_update_request:{path:"commands",method:"POST",body:{...args,action:"update_request"}},
    govapps_create_allocation:{path:"commands",method:"POST",body:{...args,action:"create_allocation"}},
    govapps_update_allocation:{path:"commands",method:"POST",body:{...args,action:"update_allocation"}}
  };
  const route=routes[name];
  if(!route) return result({error:"Unknown GovApps tool."},true);
  const response=await callApi(req,email,route.path,route.method,route.body);
  return result(response.data,!response.ok);
}
export async function POST(req:NextRequest) {
  const identity=await authenticate(req);
  if(!identity) return json({error:"unauthorized",error_description:"Obtain an access token from the GovApps OAuth authorization server. Microsoft Entra tokens are not accepted."},401,{"WWW-Authenticate":`Bearer resource_metadata="${req.nextUrl.origin}/.well-known/oauth-protected-resource/api/mcp"`});
  // EIC-only gate: check the verified caller against the live operator registry before handling any MCP method, including initialize and discovery.
  try {
    const gate=await callApi(req,identity.email,"capabilities");
    const data=gate.data as {operator_role?:string};
    if(!gate.ok || !["ict","einnovation"].includes(String(data?.operator_role||""))) return json({error:"forbidden",error_description:"This MCP server is restricted to active EIC operators and the ICT Directorate leadership responsible for the EIC."},403);
  } catch { return json({error:"service_unavailable",error_description:"The EIC operator authorization service is unavailable."},503); }
  const raw=await req.text();
  if(raw.length>MAX_BODY) return json({error:"Request too large"},413);
  let message:Rpc;
  try {message=JSON.parse(raw) as Rpc;} catch {return json({error:"Invalid JSON"},400);}
  if(message.jsonrpc!=="2.0"||typeof message.method!=="string") return rpcError(message.id,-32600,"Invalid JSON-RPC request.");
  const params=message.params??{};
  if(message.method.startsWith("notifications/")) return new NextResponse(null,{status:202,headers});
  if(message.method==="initialize") return rpc(message.id,{
    protocolVersion:PROTOCOL_VERSION,capabilities:{tools:{listChanged:false}},
    serverInfo:{name:"wcsa-govapps-mcp",version:"2.0.0"},
    instructions:"WCSA GovApps MCP. Every request requires an authenticated native GovApps staff-password session. Microsoft Entra, business-partner and external-user sessions are not accepted by this MCP endpoint. The authenticated staff principal is recorded separately; privileged GovApps operations are attributed to eBranch and checked against its active ICT operator role on every API call; application-level permissions, team restrictions, database RPC checks and audit logging remain authoritative. App catalogue entries are navigation metadata, not grants. The EIC operates under the ICT Directorate. Active ICT Directorate leadership and active EIC operators are admitted at the MCP boundary; underlying module permissions remain authoritative. Only exposed operations are available; do not infer access to a module from its presence in the catalogue."
  });
  if(message.method==="ping") return rpc(message.id,{});
  if(message.method==="resources/list") return rpc(message.id,{resources:[
    {uri:"govapps://organisation",name:"WCSA organisation profile",description:"Public legal and contact profile.",mimeType:"application/json"},
    {uri:"govapps://applications",name:"GovApps application catalogue",description:"Active launcher metadata; catalogue visibility is not an access grant.",mimeType:"application/json"},
    {uri:"govapps://capabilities",name:"Current GovApps operator capabilities",description:"The signed-in operator's role and API restrictions.",mimeType:"application/json"}
  ]});
  if(message.method==="resources/read"){
    if(!identity.scopes.has("govapps.read")) return rpc(message.id,result({error:"Insufficient OAuth scope.",required_scope:"govapps.read"},true));
    const uri=typeof params.uri==="string"?params.uri:"";
    const map:Record<string,string>={"govapps://organisation":"organisation","govapps://applications":"apps","govapps://capabilities":"capabilities"};
    const path=map[uri];
    if(!path) return rpcError(message.id,-32602,"Unknown GovApps resource URI.");
    try {
      const response=await callApi(req,identity.email,path);
      return rpc(message.id,{contents:[{uri,mimeType:"application/json",text:JSON.stringify(response.data,null,2)}]});
    } catch {return rpc(message.id,result({error:"GovApps is temporarily unavailable."},true));}
  }
  if(message.method==="tools/list") return rpc(message.id,{tools:toolDefinitions.map(({scope,readOnly,...tool})=>({...tool,annotations:{readOnlyHint:readOnly,destructiveHint:false,openWorldHint:false}}))});
  if(message.method==="tools/call") {
    const name=typeof params.name==="string"?params.name:"";
    const args=params.arguments&&typeof params.arguments==="object"&&!Array.isArray(params.arguments)?params.arguments as Args:{};
    const tool=toolDefinitions.find(item=>item.name===name);
    if(!tool) return rpcError(message.id,-32602,"Unknown GovApps tool.");
    if(!identity.scopes.has(tool.scope)) return rpc(message.id,result({error:"Insufficient OAuth scope.",required_scope:tool.scope},true));
    try {return rpc(message.id,await execute(req,identity.email,name,args));}
    catch {return rpc(message.id,result({error:"GovApps is temporarily unavailable. Try again shortly."},true));}
  }
  return rpcError(message.id,-32601,"Method not found.");
}
export async function GET() {return json({error:"Use MCP Streamable HTTP POST. Protected-resource metadata is published under /.well-known/oauth-protected-resource."},405);}
export async function DELETE() {return json({error:"This stateless MCP endpoint does not create sessions."},405);}
