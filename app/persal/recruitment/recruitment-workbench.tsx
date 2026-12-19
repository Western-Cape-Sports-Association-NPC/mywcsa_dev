"use client";
import {useEffect,useMemo,useState,type FormEvent} from "react";
type Org={id:string;code:string;name:string;active:boolean};
type Vacancy={id:string;ref:string;title:string;organisation:string;organisation_id:string;department:string;type:string|null;area:string|null;age_group:string;min_requirement:string;description:string|null;stipend:string|null;positions:number;closing_date:string|null;status:"open"|"closed"|"draft"|"filled";enquiries_title:string|null;enquiries_initials:string|null;enquiries_first_name:string|null;enquiries_surname:string|null;enquiries_cell:string|null};
type Application={id:string;vacancy_id:string;wa_id:string;name:string|null;age:number|null;area:string|null;status:string;ticket_number:string|null;created_at:string;has_cv:boolean};
type Draft=Omit<Vacancy,"id"|"ref"|"created_at"|"updated_at">;
const blank:Partial<Draft>={title:"",organisation:"WCSA",organisation_id:"",department:"",type:"",area:"",age_group:"18-25",min_requirement:"None",description:"",stipend:"",positions:1,closing_date:"",status:"draft",enquiries_title:"",enquiries_initials:"",enquiries_first_name:"",enquiries_surname:"",enquiries_cell:""};
const statusLabels:Record<string,string>={open:"Open",closed:"Closed",draft:"Draft",filled:"Filled"};
async function request(url:string,init?:RequestInit){
 const response=await fetch(url,{...init,cache:"no-store",headers:{"Content-Type":"application/json",...(init?.headers||{})}});
 const data=await response.json().catch(()=>({error:"The service did not respond."}));
 if(!response.ok)throw new Error(data.error||"Request failed.");
 return data;
}
export default function RecruitmentWorkbench({authorised}:{authorised:boolean}){
 const [vacancies,setVacancies]=useState<Vacancy[]>([]),[organisations,setOrganisations]=useState<Org[]>([]);
 const [applications,setApplications]=useState<Application[]>([]);
 const [selected,setSelected]=useState<Vacancy|null>(null);
 const [tab,setTab]=useState<"vacancies"|"applications"|"organisations">("vacancies");
 const [draft,setDraft]=useState<Partial<Draft>>(blank),[editing,setEditing]=useState<string|null>(null);
 const [search,setSearch]=useState(""),[status,setStatus]=useState("all"),[orgFilter,setOrgFilter]=useState("all"),[departmentFilter,setDepartmentFilter]=useState("all"),[ageFilter,setAgeFilter]=useState("all"),[requirementFilter,setRequirementFilter]=useState("all");
 const [loading,setLoading]=useState(true),[busy,setBusy]=useState(false),[error,setError]=useState(""),[notice,setNotice]=useState("");
 const [modal,setModal]=useState(false),[orgCode,setOrgCode]=useState(""),[orgName,setOrgName]=useState("");
 const [pdfFilters,setPdfFilters]=useState({organisation:"",department:"",age_group:"",min_requirement:""});
 const [pdfOpen,setPdfOpen]=useState(false);
 async function load(){
  setLoading(true);setError("");
  try{const d=await request("/api/persal/recruitment");setVacancies(d.vacancies||[]);setOrganisations(d.organisations||[]);}
  catch(e){setError(e instanceof Error?e.message:"Could not load vacancies.");}
  finally{setLoading(false);}
 }
 useEffect(()=>{if(authorised)void load();else setLoading(false);},[authorised]);
 async function loadApplications(v:Vacancy){
  setSelected(v);setTab("applications");setLoading(true);setError("");
  try{const d=await request("/api/persal/recruitment?vacancy_id="+encodeURIComponent(v.id));setApplications(d.applications||[]);}
  catch(e){setError(e instanceof Error?e.message:"Could not load applications.");}
  finally{setLoading(false);}
 }
 const shown=useMemo(()=>vacancies.filter(v=>(status==="all"||v.status===status)&&(orgFilter==="all"||v.organisation_id===orgFilter)&&(departmentFilter==="all"||v.department===departmentFilter)&&(ageFilter==="all"||v.age_group===ageFilter)&&(requirementFilter==="all"||v.min_requirement===requirementFilter)&&(!search||[v.ref,v.title,v.department,v.organisation,v.area||""].some(x=>x.toLowerCase().includes(search.toLowerCase())))),[vacancies,status,orgFilter,departmentFilter,ageFilter,requirementFilter,search]);\n const departments=useMemo(()=>Array.from(new Set(vacancies.map(v=>v.department).filter(Boolean))).sort(),[vacancies]);
 function startNew(){setEditing(null);setDraft({...blank,organisation_id:organisations.find(o=>o.code==="WCSA")?.id||organisations[0]?.id||"",organisation:organisations.find(o=>o.code==="WCSA")?.code||organisations[0]?.code||"WCSA"});setModal(true);setError("");}
 function startEdit(v:Vacancy){setEditing(v.id);setDraft({...v});setModal(true);setError("");}
 function update<K extends keyof Draft>(key:K,value:Draft[K]){setDraft(old=>({...old,[key]:value}));}
 async function save(e:FormEvent){
  e.preventDefault();setBusy(true);setError("");setNotice("");
  try{
   const selectedOrg=organisations.find(o=>o.id===draft.organisation_id);
   if(!selectedOrg)throw new Error("Choose an organisation.");
   const vacancy={...draft,organisation:selectedOrg.code};
   await request("/api/persal/recruitment",{method:"POST",body:JSON.stringify({action:editing?"update":"create",id:editing,vacancy})});
   setNotice(editing?"Vacancy updated.":"Vacancy created.");setModal(false);await load();
  }catch(e){setError(e instanceof Error?e.message:"Could not save vacancy.");}
  finally{setBusy(false);}
 }
 async function action(body:Record<string,unknown>,success:string){
  setBusy(true);setError("");setNotice("");
  try{await request("/api/persal/recruitment",{method:"POST",body:JSON.stringify(body)});setNotice(success);await load();if(selected)await loadApplications(selected);}
  catch(e){setError(e instanceof Error?e.message:"Action failed.");}
  finally{setBusy(false);}
 }
 async function viewApplications(v:Vacancy){await loadApplications(v);}
 async function openCv(a:Application){
  const opened=window.open("about:blank","_blank");
  setBusy(true);setError("");
  try{const d=await request("/api/persal/recruitment?cv="+encodeURIComponent(a.id));if(opened)opened.location.href=d.url;else window.location.assign(d.url);}
  catch(e){opened?.close();setError(e instanceof Error?e.message:"Could not open CV.");}
  finally{setBusy(false);}
 }
 async function downloadPdf(e:FormEvent){
  e.preventDefault();const opened=window.open("about:blank","_blank");setBusy(true);setError("");
  try{const d=await request("/api/persal/recruitment",{method:"POST",body:JSON.stringify({action:"download_pdf",...pdfFilters})});if(opened)opened.location.href=d.url;else window.location.assign(d.url);setNotice("Vacancy PDF generated ("+d.count+" open vacancies). The private link expires shortly.");setPdfOpen(false);}
  catch(e){opened?.close();setError(e instanceof Error?e.message:"Could not generate PDF.");}
  finally{setBusy(false);}
 }
 async function addOrg(e:FormEvent){
  e.preventDefault();setBusy(true);setError("");
  try{await request("/api/persal/recruitment",{method:"POST",body:JSON.stringify({action:"create_organisation",code:orgCode,name:orgName})});setOrgCode("");setOrgName("");setNotice("Organisation added.");await load();}
  catch(e){setError(e instanceof Error?e.message:"Could not add organisation.");}
  finally{setBusy(false);}
 }
 if(!authorised)return <section className="pr-panel"><h2>Personnel authorisation required</h2><p>This workspace is restricted to verified PERSAL officials with a Personnel workspace assignment. No vacancy or applicant data has been loaded.</p></section>;
 return <div className="pr-workbench">
  <div className="pr-toolbar"><div className="pr-tabs"><button className={tab==="vacancies"?"active":""} onClick={()=>{setTab("vacancies");setSelected(null);}}>Vacancies</button><button className={tab==="applications"?"active":""} onClick={()=>setTab("applications")}>Applications</button><button className={tab==="organisations"?"active":""} onClick={()=>setTab("organisations")}>Organisations</button></div><div className="pr-actions"><button onClick={()=>void load()} disabled={loading}>↻ Refresh</button><button className="primary" onClick={startNew}>＋ Add vacancy</button><button onClick={()=>setPdfOpen(true)}>↓ Download vacancy list</button></div></div>
  {error&&<div className="pr-message error" role="alert">{error}<button onClick={()=>setError("")}>×</button></div>}{notice&&<div className="pr-message success" role="status">{notice}<button onClick={()=>setNotice("")}>×</button></div>}
  {tab==="vacancies"&&<><div className="pr-stats"><div><span>Total vacancies</span><strong>{vacancies.length}</strong></div><div><span>Open</span><strong>{vacancies.filter(v=>v.status==="open").length}</strong></div><div><span>Drafts</span><strong>{vacancies.filter(v=>v.status==="draft").length}</strong></div><div><span>Organisations</span><strong>{organisations.filter(o=>o.active).length}</strong></div></div><div className="pr-filters"><input value={search} onChange={e=>setSearch(e.target.value)} placeholder="Search reference, title, department or area…"/><select value={status} onChange={e=>setStatus(e.target.value)}><option value="all">All statuses</option>{Object.entries(statusLabels).map(([k,v])=><option key={k} value={k}>{v}</option>)}</select><select value={orgFilter} onChange={e=>setOrgFilter(e.target.value)}><option value="all">All organisations</option>{organisations.map(o=><option key={o.id} value={o.id}>{o.name}</option>)}</select><select value={departmentFilter} onChange={e=>setDepartmentFilter(e.target.value)}><option value="all">All departments</option>{departments.map(d=><option key={d} value={d}>{d}</option>)}</select><select value={ageFilter} onChange={e=>setAgeFilter(e.target.value)}><option value="all">All age groups</option>{["16-18","18-25","26-35","35+"].map(a=><option key={a}>{a}</option>)}</select><select value={requirementFilter} onChange={e=>setRequirementFilter(e.target.value)}><option value="all">All requirements</option>{["None","Grade 10","Matric","Certificate/Diploma","Degree"].map(a=><option key={a}>{a}</option>)}</select><span>{shown.length} records</span></div>{loading?<div className="pr-empty">Loading vacancies…</div>:shown.length?<div className="pr-table-wrap"><table><thead><tr><th>Reference</th><th>Vacancy</th><th>Organisation / Department</th><th>Closing date</th><th>Status</th><th>Actions</th></tr></thead><tbody>{shown.map(v=><tr key={v.id}><td><strong>{v.ref}</strong></td><td><strong>{v.title}</strong><small>{v.area||"Area not specified"} · {v.positions} position(s)</small></td><td>{v.organisation}<small>{v.department}</small></td><td>{v.closing_date||"—"}</td><td><span className={"pr-status "+v.status}>{statusLabels[v.status]}</span></td><td><div className="pr-row-actions"><button onClick={()=>void viewApplications(v)}>Applicants</button><button onClick={()=>startEdit(v)}>Edit</button><button onClick={()=>void action({action:"duplicate",id:v.id,vacancy:{...v,status:"draft"}},"Vacancy duplicated as a draft.")}>Duplicate</button>{v.status!=="closed"&&v.status!=="filled"&&<button onClick={()=>void action({action:"vacancy_status",id:v.id,status:"closed"},"Vacancy closed.")}>Close</button>}{v.status!=="filled"&&<button onClick={()=>void action({action:"vacancy_status",id:v.id,status:"filled"},"Vacancy marked as filled.")}>Mark filled</button>}</div></td></tr>)}</tbody></table></div>:<div className="pr-empty">No vacancies match these filters.</div>}</>}
  {tab==="applications"&&<><div className="pr-section-head"><div><h2>{selected?selected.title:"Applications"}</h2><p>{selected?selected.ref+" · "+selected.organisation+" · "+selected.department:"Choose Applicants on a vacancy to view its applications."}</p></div>{selected&&<button onClick={()=>setTab("vacancies")}>← Back to vacancies</button>}</div>{!selected?<div className="pr-empty">Select a vacancy from the Vacancies tab to view its applicants.</div>:loading?<div className="pr-empty">Loading applications…</div>:applications.length?<div className="pr-table-wrap"><table><thead><tr><th>Applicant</th><th>Ticket</th><th>Age / Area</th><th>Received</th><th>CV</th><th>Application status</th></tr></thead><tbody>{applications.map(a=><tr key={a.id}><td><strong>{a.name||"Applicant"}</strong><small>WhatsApp: {a.wa_id}</small></td><td>{a.ticket_number||"—"}</td><td>{a.age??"—"}<small>{a.area||"—"}</small></td><td>{new Date(a.created_at).toLocaleDateString("en-ZA")}</td><td>{a.has_cv?<button onClick={()=>void openCv(a)}>Open CV ↗</button>:"Not attached"}</td><td><select value={a.status} onChange={e=>void action({action:"application_status",id:a.id,status:e.target.value},"Application status updated.")}>{["received","shortlisted","interview","successful","unsuccessful"].map(s=><option key={s} value={s}>{s[0].toUpperCase()+s.slice(1)}</option>)}</select></td></tr>)}</tbody></table></div>:<div className="pr-empty">No applications have been received for this vacancy yet.</div>}</>}
  {tab==="organisations"&&<><div className="pr-section-head"><div><h2>Organisation register</h2><p>Maintain the organisations used by vacancy records and the WhatsApp Jobs flow.</p></div></div><form className="pr-org-form" onSubmit={addOrg}><input value={orgCode} onChange={e=>setOrgCode(e.target.value.toUpperCase())} placeholder="Code (e.g. WCSA)" required maxLength={24}/><input value={orgName} onChange={e=>setOrgName(e.target.value)} placeholder="Organisation name" required maxLength={180}/><button className="primary" disabled={busy}>＋ Add organisation</button></form><div className="pr-org-list">{organisations.map(o=><div key={o.id}><strong>{o.name}</strong><span>{o.code}</span><small>{o.active?"Active":"Inactive"}</small></div>)}</div></>}
  {modal&&<div className="pr-overlay" onClick={()=>setModal(false)}><form className="pr-modal" onSubmit={save} onClick={e=>e.stopPropagation()}><div className="pr-modal-head"><div><span className="persal-eyebrow">{editing?"EDIT VACANCY":"NEW VACANCY"}</span><h2>{editing?"Update vacancy":"Create vacancy"}</h2></div><button type="button" onClick={()=>setModal(false)}>×</button></div><div className="pr-form-grid">
   <label>Vacancy title<input required value={draft.title||""} onChange={e=>update("title",e.target.value)}/></label>
   <label>Organisation<select required value={draft.organisation_id||""} onChange={e=>{const o=organisations.find(x=>x.id===e.target.value);update("organisation_id",e.target.value);if(o)update("organisation",o.code);}}><option value="">Select organisation</option>{organisations.filter(o=>o.active).map(o=><option key={o.id} value={o.id}>{o.name} ({o.code})</option>)}</select></label>
   <label>Department<input required value={draft.department||""} onChange={e=>update("department",e.target.value)}/></label>
   <label>Employment type<input value={draft.type||""} onChange={e=>update("type",e.target.value)}/></label>
   <label>Area<input value={draft.area||""} onChange={e=>update("area",e.target.value)}/></label>
   <label>Age group<select value={draft.age_group||"18-25"} onChange={e=>update("age_group",e.target.value)}>{["16-18","18-25","26-35","35+"].map(v=><option key={v}>{v}</option>)}</select></label>
   <label>Minimum requirement<select value={draft.min_requirement||"None"} onChange={e=>update("min_requirement",e.target.value)}>{["None","Grade 10","Matric","Certificate/Diploma","Degree"].map(v=><option key={v}>{v}</option>)}</select></label>
   <label>Stipend / remuneration<input value={draft.stipend||""} onChange={e=>update("stipend",e.target.value)}/></label>
   <label>Number of positions<input type="number" min="1" max="500" value={draft.positions||1} onChange={e=>update("positions",Number(e.target.value))}/></label>
   <label>Closing date<input type="date" value={draft.closing_date||""} onChange={e=>update("closing_date",e.target.value)}/></label>
   <label>Status<select value={draft.status||"draft"} onChange={e=>update("status",e.target.value as Draft["status"])}>{["draft","open","closed","filled"].map(v=><option key={v}>{v}</option>)}</select></label>
   <label className="wide">Description / duties<textarea rows={4} value={draft.description||""} onChange={e=>update("description",e.target.value)}/></label>
   <div className="wide pr-subhead">Vacancy enquiries contact</div>
   <label>Title<input placeholder="Ms / Mr / Dr" value={draft.enquiries_title||""} onChange={e=>update("enquiries_title",e.target.value)}/></label>
   <label>Initials<input value={draft.enquiries_initials||""} onChange={e=>update("enquiries_initials",e.target.value)}/></label>
   <label>First name<input value={draft.enquiries_first_name||""} onChange={e=>update("enquiries_first_name",e.target.value)}/></label>
   <label>Surname<input value={draft.enquiries_surname||""} onChange={e=>update("enquiries_surname",e.target.value)}/></label>
   <label>Cell number<input type="tel" value={draft.enquiries_cell||""} onChange={e=>update("enquiries_cell",e.target.value)}/></label>
  </div><div className="pr-modal-actions"><button type="button" onClick={()=>setModal(false)}>Cancel</button><button className="primary" disabled={busy}>{busy?"Saving…":"Save vacancy"}</button></div></form></div>}
  {pdfOpen&&<div className="pr-overlay" onClick={()=>setPdfOpen(false)}><form className="pr-modal pr-pdf-modal" onSubmit={downloadPdf} onClick={e=>e.stopPropagation()}><div className="pr-modal-head"><div><span className="persal-eyebrow">PRIVATE DOCUMENT</span><h2>Download vacancy list</h2><p>Only open vacancies are included. The generated private link expires after 15 minutes.</p></div><button type="button" onClick={()=>setPdfOpen(false)}>×</button></div><div className="pr-form-grid"><label>Organisation<select value={pdfFilters.organisation} onChange={e=>setPdfFilters(f=>({...f,organisation:e.target.value}))}><option value="">All organisations</option>{organisations.map(o=><option key={o.id} value={o.code}>{o.name}</option>)}</select></label><label>Department<input value={pdfFilters.department} onChange={e=>setPdfFilters(f=>({...f,department:e.target.value}))} placeholder="Any department"/></label><label>Age group<select value={pdfFilters.age_group} onChange={e=>setPdfFilters(f=>({...f,age_group:e.target.value}))}><option value="">All age groups</option>{["16-18","18-25","26-35","35+"].map(v=><option key={v}>{v}</option>)}</select></label><label>Minimum requirement<select value={pdfFilters.min_requirement} onChange={e=>setPdfFilters(f=>({...f,min_requirement:e.target.value}))}><option value="">Any requirement</option>{["None","Grade 10","Matric","Certificate/Diploma","Degree"].map(v=><option key={v}>{v}</option>)}</select></label></div><div className="pr-modal-actions"><button type="button" onClick={()=>setPdfOpen(false)}>Cancel</button><button className="primary" disabled={busy}>{busy?"Generating…":"Generate PDF"}</button></div></form></div>}
 </div>;
}
