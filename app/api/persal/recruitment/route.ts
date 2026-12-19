import { NextRequest, NextResponse } from "next/server";
import { getPersalOfficial } from "@/lib/persal/server";
import { supabaseConfig } from "@/lib/ams/supabase";

export const dynamic = "force-dynamic";
const BUCKET = "konnecthub-vacancies";
const vacancyFields = ["title","organisation","organisation_id","department","type","area","age_group","min_requirement","description","stipend","positions","closing_date","status","enquiries_title","enquiries_initials","enquiries_first_name","enquiries_surname","enquiries_cell"] as const;
const applicationStatuses = new Set(["received","shortlisted","interview","successful","unsuccessful"]);
const vacancyStatuses = new Set(["open","closed","draft","filled"]);

function fail(message:string,status=400){return NextResponse.json({error:message},{status,headers:{"Cache-Control":"no-store"}});}
function sameOrigin(req:NextRequest){return req.headers.get("origin")===req.nextUrl.origin;}
async function admin(){
 const official=await getPersalOfficial();
 return official && official.workspaces.includes("personnel") ? official : null;
}
function config(){return supabaseConfig();}
async function db(path:string,method="GET",body?:unknown,prefer?:string){
 const c=config();
 const response=await fetch(c.origin+"/rest/v1/"+path,{
  method,
  headers:{apikey:c.secret,Authorization:"Bearer "+c.secret,"Content-Type":"application/json",...(prefer?{Prefer:prefer}:{})},
  ...(body===undefined?{}:{body:JSON.stringify(body)}),
  cache:"no-store",redirect:"error",signal:AbortSignal.timeout(12000)
 });
 const text=await response.text();
 const data=text?JSON.parse(text):null;
 if(!response.ok)throw new Error(typeof data?.message==="string"?data.message:"Database request failed");
 return data;
}
async function audit(actor:string,event:string,entity:string,detail:Record<string,unknown>){
 try{await db("persal_audit_events","POST",{actor_access_id:actor,event_type:event,entity_type:"konnecthub_"+entity,entity_id:String(detail.id||""),detail});}catch{/* audit failures must be visible in operational logs, not leak record data */}
}
function cleanVacancy(raw:Record<string,unknown>){
 const out:Record<string,unknown>={};
 for(const key of vacancyFields)if(raw[key]!==undefined)out[key]=raw[key];
 if(typeof out.title==="string")out.title=out.title.trim().slice(0,180);
 if(typeof out.department==="string")out.department=out.department.trim().slice(0,120);
 if(typeof out.organisation==="string")out.organisation=out.organisation.trim().toUpperCase();
 if(typeof out.description==="string")out.description=out.description.trim().slice(0,12000);
 if(typeof out.stipend==="string")out.stipend=out.stipend.trim().slice(0,120);
 if(out.closing_date==="")out.closing_date=null;
 if(out.closing_date!==undefined&&out.closing_date!==null&&!/^\d{4}-\d{2}-\d{2}$/.test(String(out.closing_date)))throw new Error("Enter a valid closing date.");
 if(typeof out.positions==="string")out.positions=Number(out.positions);
 if(out.positions!==undefined&&(!Number.isInteger(out.positions)||Number(out.positions)<1||Number(out.positions)>500))throw new Error("Positions must be a whole number from 1 to 500.");
 if(out.status!==undefined&&!vacancyStatuses.has(String(out.status)))throw new Error("Invalid vacancy status.");
 if(out.age_group!==undefined&&!["16-18","18-25","26-35","35+"].includes(String(out.age_group)))throw new Error("Invalid age group.");
 if(out.min_requirement!==undefined&&!["None","Grade 10","Matric","Certificate/Diploma","Degree"].includes(String(out.min_requirement)))throw new Error("Invalid minimum requirement.");
 if(out.organisation_id===undefined||typeof out.organisation_id!=="string")throw new Error("Select an organisation.");
 if(!out.title)throw new Error("Vacancy title is required.");
 if(!out.department)throw new Error("Department is required.");
 return out;
}
async function signedCv(applicationId:string){
 const rows=await db("konnecthub_vacancy_applications?select=id,cv_url&id=eq."+encodeURIComponent(applicationId)+"&limit=1");
 const row=Array.isArray(rows)?rows[0]:null;
 if(!row?.cv_url||typeof row.cv_url!=="string")throw new Error("No CV is attached to this application.");
 let path=row.cv_url.replace(/^\/+/, "");
 if(path.startsWith(BUCKET+"/"))path=path.slice(BUCKET.length+1);
 if(/^https?:\/\//i.test(path)||path.split("/").some((part:string)=>!part||part==="."||part===".."))throw new Error("The CV record is not a valid private storage object path.");
 const c=config();
 const response=await fetch(c.origin+"/storage/v1/object/sign/"+BUCKET+"/"+path.split("/").map(encodeURIComponent).join("/"),{
  method:"POST",headers:{apikey:c.secret,Authorization:"Bearer "+c.secret,"Content-Type":"application/json"},
  body:JSON.stringify({expiresIn:120}),cache:"no-store",redirect:"error",signal:AbortSignal.timeout(10000)
 });
 const data=await response.json().catch(()=>({}));
 if(!response.ok||!(data.signedURL||data.signedUrl))throw new Error("A private CV link could not be generated.");
 const signed=String(data.signedURL||data.signedUrl);
 return signed.startsWith("http")?signed:c.origin+"/storage/v1"+signed;
}
export async function GET(req:NextRequest){
 const official=await admin();if(!official)return fail("Verified PERSAL Personnel administrator access required.",403);
 try{
  const p=req.nextUrl.searchParams;
  const cv=p.get("cv");
  if(cv){const url=await signedCv(cv);return NextResponse.json({url,expires_in:120},{headers:{"Cache-Control":"no-store","Referrer-Policy":"no-referrer"}});}
  const vacancyId=p.get("vacancy_id");
  if(vacancyId){
   const apps=await db("konnecthub_vacancy_applications?select=id,vacancy_id,wa_id,name,age,area,status,ticket_number,created_at,cv_url&vacancy_id=eq."+encodeURIComponent(vacancyId)+"&order=created_at.desc");
   return NextResponse.json({applications:(apps||[]).map((a:Record<string,unknown>)=>({...a,has_cv:Boolean(a.cv_url),cv_url:undefined}))},{headers:{"Cache-Control":"no-store"}});
  }
  const [vacancies,organisations]=await Promise.all([
   db("konnecthub_vacancies?select=id,ref,title,organisation,organisation_id,department,type,area,age_group,min_requirement,description,stipend,positions,closing_date,status,enquiries_title,enquiries_initials,enquiries_first_name,enquiries_surname,enquiries_cell,created_at,updated_at&order=created_at.desc"),
   db("konnecthub_organisations?select=id,code,name,active&order=code.asc")
  ]);
  return NextResponse.json({vacancies,organisations},{headers:{"Cache-Control":"no-store"}});
 }catch(e){return fail(e instanceof Error?e.message:"Unable to retrieve recruitment records.",502);}
}
export async function POST(req:NextRequest){
 if(!sameOrigin(req))return fail("Origin check failed.",403);
 if(!req.headers.get("content-type")?.startsWith("application/json"))return fail("JSON is required.",415);
 const official=await admin();if(!official)return fail("Verified PERSAL Personnel administrator access required.",403);
 try{
  const raw=await req.text();if(raw.length>30000)return fail("Request is too large.",413);
  const body=JSON.parse(raw) as Record<string,unknown>;
  const action=String(body.action||"");
  if(action==="download_pdf"){
   const c=config();
   const response=await fetch(c.origin+"/functions/v1/konnecthub-vacancies-pdf",{
    method:"POST",headers:{apikey:c.secret,Authorization:"Bearer "+c.secret,"Content-Type":"application/json"},
    body:JSON.stringify({organisation:body.organisation||"",department:body.department||"",age_group:body.age_group||"",min_requirement:body.min_requirement||""}),
    cache:"no-store",redirect:"error",signal:AbortSignal.timeout(25000)
   });
   const data=await response.json().catch(()=>({}));
   if(!response.ok||!data.ok||!data.url)return fail("The vacancy PDF service could not create a download.",502);
   await audit(official.id,"recruitment.pdf.generated","vacancy_pdf",{count:data.count,filters:data.filters});
   return NextResponse.json({url:data.url,count:data.count,expires_in:data.expires_in||900},{headers:{"Cache-Control":"no-store","Referrer-Policy":"no-referrer"}});
  }
  if(action==="create_organisation"){
   const code=String(body.code||"").trim().toUpperCase();
   const name=String(body.name||"").trim();
   if(!/^[A-Z0-9-]{2,24}$/.test(code)||name.length<2||name.length>180)return fail("Enter a valid organisation code and name.");
   const rows=await db("konnecthub_organisations","POST",{code,name,active:true},"return=representation");
   await audit(official.id,"recruitment.organisation.created","organisation",{id:rows?.[0]?.id,code});
   return NextResponse.json({organisation:rows?.[0]},{status:201});
  }
  if(action==="create"||action==="update"||action==="duplicate"){
   const values=cleanVacancy(body.vacancy&&typeof body.vacancy==="object"?body.vacancy as Record<string,unknown>:body);
   let rows:any[];
   if(action==="update"){
    const id=String(body.id||"");
    if(!/^[0-9a-f-]{36}$/i.test(id))return fail("Invalid vacancy identifier.");
    rows=await db("konnecthub_vacancies?id=eq."+encodeURIComponent(id),"PATCH",values,"return=representation");
   }else{
    if(action==="duplicate"){
     const id=String(body.id||"");
     if(!/^[0-9a-f-]{36}$/i.test(id))return fail("Invalid vacancy identifier.");
     const existing=await db("konnecthub_vacancies?select=*&id=eq."+encodeURIComponent(id)+"&limit=1");
     if(!existing?.[0])return fail("Vacancy not found.",404);
     const original=existing[0];for(const k of ["id","ref","created_at","updated_at"])delete original[k];
     Object.assign(values,original,{...values,status:"draft"});
    }
    rows=await db("konnecthub_vacancies","POST",values,"return=representation");
   }
   const row=rows?.[0];if(!row)return fail("Vacancy was not saved.",502);
   await audit(official.id,"recruitment.vacancy."+action,"vacancy",{id:row.id,ref:row.ref,status:row.status});
   return NextResponse.json({vacancy:row},{status:action==="update"?200:201});
  }
  if(action==="vacancy_status"){
   const id=String(body.id||""),status=String(body.status||"");
   if(!/^[0-9a-f-]{36}$/i.test(id)||!vacancyStatuses.has(status))return fail("Invalid vacancy or status.");
   const rows=await db("konnecthub_vacancies?id=eq."+encodeURIComponent(id),"PATCH",{status},"return=representation");
   if(!rows?.[0])return fail("Vacancy not found.",404);
   await audit(official.id,"recruitment.vacancy.status","vacancy",{id,ref:rows[0].ref,status});
   return NextResponse.json({vacancy:rows[0]});
  }
  if(action==="application_status"){
   const id=String(body.id||""),status=String(body.status||"");
   if(!/^[0-9a-f-]{36}$/i.test(id)||!applicationStatuses.has(status))return fail("Invalid application or status.");
   const rows=await db("konnecthub_vacancy_applications?id=eq."+encodeURIComponent(id),"PATCH",{status},"return=representation");
   if(!rows?.[0])return fail("Application not found.",404);
   await audit(official.id,"recruitment.application.status","application",{id,status});
   return NextResponse.json({application:{id:rows[0].id,status:rows[0].status}});
  }
  return fail("Unknown recruitment action.");
 }catch(e){return fail(e instanceof Error?e.message:"Recruitment action failed.",400);}
}
