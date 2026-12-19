import { NextRequest, NextResponse } from "next/server";
import { randomBytes, createHash } from "node:crypto";
import { requireControlOperator, ControlAccessError } from "@/lib/control/centre";
import { supabaseConfig } from "@/lib/ams/supabase";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";
const allowedScopes = ["organisation:read","requests:read","requests:write","allocations:read","allocations:write","wati:events:read"] as const;
type Scope = typeof allowedScopes[number];
type AppRow = { id:string; slug:string; name:string; description:string; owner_email:string; status:string; scopes:Scope[]; redirect_uris:string[]; created_by:string; created_at:string; updated_at:string };
function response(body:unknown,status=200){return NextResponse.json(body,{status,headers:{"Cache-Control":"no-store, private","Vary":"Cookie"}});}
async function admin(){
 const op=await requireControlOperator();
 if(op.role!=="director") throw new ControlAccessError(403,"Director-level GovApps administration access is required.");
 return op;
}
async function db<T>(path:string,init?:RequestInit):Promise<T>{
 const c=supabaseConfig();
 const r=await fetch(c.origin+"/rest/v1/"+path,{...init,headers:{apikey:c.secret,Authorization:"Bearer "+c.secret,Prefer:"return=representation",...(init?.body?{"Content-Type":"application/json"}:{})},cache:"no-store",redirect:"error",signal:AbortSignal.timeout(12000)});
 const data=await r.json().catch(()=>null);
 if(!r.ok) throw new Error("GovApps API registry could not complete this operation.");
 return data as T;
}
function err(e:unknown){const status=e instanceof ControlAccessError?e.status:500;return response({ok:false,error:e instanceof Error?e.message:"Request failed."},status);}
export async function GET(){
 try{
  await admin();
  const apps=await db<AppRow[]>("govapps_api_apps?select=id,slug,name,description,owner_email,status,scopes,redirect_uris,created_by,created_at,updated_at&order=created_at.desc");
  const credentials=await db<Array<{id:string;app_id:string;label:string;key_prefix:string;scopes:Scope[];expires_at:string|null;last_used_at:string|null;revoked_at:string|null;created_by:string;created_at:string}>>("govapps_api_credentials?select=id,app_id,label,key_prefix,scopes,expires_at,last_used_at,revoked_at,created_by,created_at&order=created_at.desc");
  const audit=await db<Array<{id:number;actor_email:string;app_id:string|null;action:string;detail:Record<string,unknown>;happened_at:string}>>("govapps_api_audit?select=id,actor_email,app_id,action,detail,happened_at&order=happened_at.desc&limit=50");
  return response({ok:true,apps,credentials,audit,available_scopes:allowedScopes});
 }catch(e){return err(e);}
}
export async function POST(req:NextRequest){
 try{
  const op=await admin();
  const raw=await req.text();if(raw.length>12000)return response({ok:false,error:"Request too large."},413);
  let p:Record<string,unknown>;try{const v=JSON.parse(raw);if(!v||typeof v!=="object"||Array.isArray(v))throw new Error();p=v;}catch{return response({ok:false,error:"Valid JSON object required."},400);}
  const slug=typeof p.slug==="string"?p.slug.trim().toLowerCase():"";
  const name=typeof p.name==="string"?p.name.trim():"";
  const description=typeof p.description==="string"?p.description.trim():"";
  const owner=typeof p.owner_email==="string"?p.owner_email.trim().toLowerCase():"";
  const scopes=Array.isArray(p.scopes)?p.scopes.filter((s):s is Scope=>typeof s==="string"&&(allowedScopes as readonly string[]).includes(s)):[];
  const redirects=Array.isArray(p.redirect_uris)?p.redirect_uris.filter((u):u is string=>typeof u==="string"&&u.length<=500):[];
  if(!/^[a-z0-9][a-z0-9-]{2,59}$/.test(slug)||name.length<3||name.length>100||description.length>1000||!/^\S+@wcsports\.co\.za$/.test(owner)||!scopes.length||scopes.length!==(Array.isArray(p.scopes)?p.scopes.length:0)||redirects.length>10||redirects.some(u=>{try{const x=new URL(u);return x.protocol!=="https:"&&x.hostname!=="localhost";}catch{return true;}})) return response({ok:false,error:"Check app slug, name, WCSA owner email, scopes and HTTPS redirect URLs."},400);
  const created=await db<AppRow[]>("govapps_api_apps",{method:"POST",body:JSON.stringify({slug,name,description,owner_email:owner,status:"pending",scopes,redirect_uris:redirects,created_by:op.email})});
  const app=created[0];if(!app)return response({ok:false,error:"Application registration was not returned."},502);
  await db("govapps_api_audit",{method:"POST",body:JSON.stringify({actor_email:op.email,app_id:app.id,action:"app.registered",detail:{slug,name,scopes}})});
  return response({ok:true,app},201);
 }catch(e){return err(e);}
}
