import { NextRequest, NextResponse } from "next/server";
import { timingSafeEqual } from "node:crypto";
import { supabaseConfig } from "@/lib/ams/supabase";
import { controlRpc, type ControlRole } from "@/lib/control/centre";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
const headers = { "Cache-Control": "no-store, private", "Vary": "Authorization" };
const roles: ControlRole[] = ["director","einnovation","servicedesk","bit","ict","viewer"];
const kinds = ["support","staff_account","business_partner","access","device","software","other"];
const statuses = ["new","triage","assigned","awaiting_approval","approved","in_progress","resolved","rejected","closed"];
const teams = ["servicedesk","einnovation","bit","ict"];
const priorities = ["low","normal","high","critical"];
const categories = ["device","software","licence","access"];
const allocationStatuses = ["allocated","returned","retired","revoked"];
type Payload = Record<string, unknown>;
const val = (p:Payload,k:string) => typeof p[k] === "string" ? String(p[k]).trim() : "";
function json(body:unknown,status=200){ return NextResponse.json(body,{status,headers}); }
function fail(status:number,message:string):never{ throw Object.assign(new Error(message),{status}); }
function positiveId(v:unknown){ return Number.isSafeInteger(Number(v)) && Number(v)>0 ? Number(v) : null; }
function authorised(req:NextRequest){
 const expected=(process.env.GOVAPPS_API_KEY || process.env.MYCO_GOVAPPS_API_KEY)?.trim();
 const supplied=req.headers.get("authorization")?.match(/^Bearer\s+(.+)$/i)?.[1]?.trim();
 if(!expected||!supplied)return false;
 const a=Buffer.from(expected),b=Buffer.from(supplied);
 return a.length===b.length&&timingSafeEqual(a,b);
}
async function db<T>(path:string):Promise<T>{
 const c=supabaseConfig();
 const r=await fetch(c.origin+"/rest/v1/"+path,{headers:{apikey:c.secret,Authorization:"Bearer "+c.secret},cache:"no-store",redirect:"error",signal:AbortSignal.timeout(10000)});
 if(!r.ok)throw new Error("GovApps operational data is temporarily unavailable.");
 return r.json() as Promise<T>;
}
async function operator(req:NextRequest){
 const email=(req.headers.get("x-govapps-actor-email") || process.env.GOVAPPS_API_ACTOR_EMAIL || process.env.MYCO_GOVAPPS_ACTOR_EMAIL)?.trim().toLowerCase();
 if(!email||!/^[^\s@]+@wcsports\.co\.za$/.test(email))fail(503,"The GovApps API operator has not been configured.");
 const rows=await db<Array<{email:string;role:ControlRole;active:boolean}>>("govapps_control_operators?select=email,role,active&email=eq."+encodeURIComponent(email)+"&active=eq.true&limit=1");
 const op=rows[0];
 if(!op||!roles.includes(op.role))fail(403,"The GovApps API operator is not active or authorised.");
 if(req.headers.get("x-govapps-integration")==="eic-mcp" && !["einnovation","ict"].includes(op.role))fail(403,"The GovApps MCP integration is restricted to active EIC operators and the ICT Directorate leadership responsible for the EIC.");
 return op;
}
function errorResponse(e:unknown){
 const status=typeof e==="object"&&e&&"status" in e?Number((e as {status:unknown}).status):500;
 return json({ok:false,error:e instanceof Error?e.message:"The GovApps API command could not be completed."},status>=400&&status<=599?status:500);
}
export async function GET(req:NextRequest,ctx:{params:Promise<{resource?:string[]}>}){
 try{
  const {resource=[]}=await ctx.params;const key=resource.join("/").toLowerCase();
  // Public health/index and public organisation profile: these routes intentionally do not require a bearer token.
  if(!key)return json({ok:true,service:"WCSA GovApps API",version:"v1",status:"online",authentication:"Bearer token required for protected endpoints",endpoints:["GET /api/myco/v1/organisation","GET /api/myco/v1/capabilities","GET /api/myco/v1/apps","GET /api/myco/v1/apps/{slug}","GET /api/myco/v1/requests","GET /api/myco/v1/requests/{id}","GET /api/myco/v1/allocations","POST /api/myco/v1/commands"]});
  if(key==="organisation")return json({ok:true,organisation:{legal_name:"Western Cape Sports Association NPC",abbreviation:"WCSA",registration_number:"2026/693831/08",website:"https://wcsports.co.za",govapps_url:"https://govapps.wcsports.co.za",public_email:"enquiries@wcsports.co.za",public_telephone:"+27 21 869 9021",public_address:"7 Bree Street, Touchstone House, Cape Town, South Africa",slogan:"United. Empowered. Excelling"},source:"WCSA public organisational profile"});
  if(!authorised(req))return json({ok:false,error:"Unauthorised"},401);
  const op=await operator(req);
  if(key==="capabilities")return json({integration:"GovApps",operator_role:op.role,read:["organisation_profile","application_catalogue","command_centre_requests","command_centre_allocations"],write:op.role==="viewer"?[]:["create_service_request","update_service_request","create_allocation","update_allocation"],restrictions:["No operator grants or credential management","No payroll, HR, PERSAL, medical/wellness or youth personal records","Database role checks and audit logging remain enabled"]});
  if(key==="apps"||/^apps\/[a-z0-9-]+$/.test(key)){
   const slug=key.split("/")[1];
   const q=new URLSearchParams({select:"slug,title,description,href,category,icon,status,featured,sort_order",is_active:"eq.true",order:"sort_order.asc",limit:"100"});
   if(slug)q.set("slug","eq."+slug);
   const rows=await db<Payload[]>("govapps_launcher_apps?"+q.toString());
   if(slug&&!rows.length)return json({ok:false,error:"Application not found"},404);
   return json(slug?{app:rows[0]}:{count:rows.length,apps:rows});
  }
  const team=op.role==="bit"||op.role==="ict"?op.role:null;
  if(key==="requests"||/^requests\/[1-9]\d*$/.test(key)){
   const id=key.split("/")[1];
   const q=new URLSearchParams({select:"id,kind,title,description,priority,team,status,assignee,external_reference,created_at,updated_at",order:"created_at.desc",limit:id?"1":"100"});
   if(id)q.set("id","eq."+id);if(team)q.set("team","eq."+team);
   const rows=await db<Payload[]>("govapps_control_requests?"+q.toString());
   if(id&&!rows.length)return json({ok:false,error:"Request not found"},404);
   const safe=rows.map(x=>op.role==="viewer"?{id:x.id,kind:x.kind,title:x.title,priority:x.priority,team:x.team,status:x.status,assignee:x.assignee,created_at:x.created_at,updated_at:x.updated_at}:x);
   return json(id?{request:safe[0]}:{count:safe.length,requests:safe});
  }
  if(key==="allocations"){
   const q=new URLSearchParams({select:"id,category,item_name,team,status,reference_request_id,assigned_at,updated_at",order:"assigned_at.desc",limit:"100"});
   if(team)q.set("team","eq."+team);
   const rows=await db<Payload[]>("govapps_control_allocations?"+q.toString());
   return json({count:rows.length,allocations:rows});
  }
  return json({ok:false,error:"Resource not found"},404);
 }catch(e){return errorResponse(e);}
}
export async function POST(req:NextRequest){
 try{
  if(!authorised(req))return json({ok:false,error:"Unauthorised"},401);
  const op=await operator(req);if(op.role==="viewer")fail(403,"The GovApps API operator has read-only access.");
  const raw=await req.text();if(raw.length>10000)fail(413,"Command is too large.");
  let p:Payload;try{const v:unknown=JSON.parse(raw);if(!v||typeof v!=="object"||Array.isArray(v))fail(400,"Enter a valid JSON object.");p=v as Payload;}catch(e){if(typeof e==="object"&&e&&"status" in e)throw e;fail(400,"Enter valid JSON.");}
  const action=val(p,"action"),actor=op.email;let result:unknown;
  if(action==="create_request"){
   const kind=val(p,"kind"),title=val(p,"title"),description=val(p,"description"),priority=val(p,"priority")||"normal",target=val(p,"target_email").toLowerCase(),wcsaId=val(p,"wcsa_id");
   if(!kinds.includes(kind)||title.length<5||title.length>140||description.length<10||description.length>4000||!priorities.includes(priority)||(target&&(!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(target)||target.length>254))||wcsaId.length>80)fail(400,"Review the request type, title, details and target information.");
   if((kind==="staff_account"||kind==="business_partner")&&!target)fail(400,"An email address is required for account requests.");
   result=await controlRpc("govapps_control_create_request",{p_actor:actor,p_kind:kind,p_title:title,p_description:description,p_target_email:target||null,p_wcsa_id:wcsaId||null,p_priority:priority});
  }else if(action==="update_request"){
   const id=positiveId(p.id),status=val(p,"status"),team=val(p,"team"),assignee=val(p,"assignee").toLowerCase(),external=val(p,"external_reference");
   if(!id||!statuses.includes(status)||!teams.includes(team)||(assignee&&!/^[^\s@]+@wcsports\.co\.za$/i.test(assignee))||external.length>160)fail(400,"Check the request ID, status, team, assignee and confirmation reference.");
   result=await controlRpc("govapps_control_update_request",{p_actor:actor,p_request_id:id,p_status:status,p_team:team,p_assignee:assignee||null,p_external_reference:external||null});
  }else if(action==="create_allocation"){
   const category=val(p,"category"),item=val(p,"item_name"),recipient=val(p,"recipient_email").toLowerCase(),tag=val(p,"asset_tag"),note=val(p,"note"),linked=p.reference_request_id?positiveId(p.reference_request_id):null;
   if(!categories.includes(category)||item.length<3||item.length>140||!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(recipient)||recipient.length>254||tag.length>100||note.length>1500||(p.reference_request_id&&!linked))fail(400,"Check the allocation category, item, recipient and reference details.");
   result=await controlRpc("govapps_control_create_allocation",{p_actor:actor,p_category:category,p_item_name:item,p_recipient_email:recipient,p_asset_tag:tag||null,p_note:note,p_request_id:linked});
  }else if(action==="update_allocation"){
   const id=positiveId(p.id),status=val(p,"status");if(!id||!allocationStatuses.includes(status))fail(400,"Invalid allocation ID or status.");
   result=await controlRpc("govapps_control_update_allocation",{p_actor:actor,p_id:id,p_status:status});
  }else fail(400,"Unknown or unsupported command.");
  return json({ok:true,action,result});
 }catch(e){return errorResponse(e);}
}
