import { requirePersalOfficial } from "@/lib/persal/server";
import RecruitmentWorkbench from "./recruitment-workbench";
import "./recruitment.css";

export const metadata={title:"Recruitment & Vacancies | MyWCSA PERSAL",robots:{index:false,follow:false}};
export default async function RecruitmentPage(){
 const official=await requirePersalOfficial();
 const authorised=official.workspaces.includes("personnel");
 return <div className="persal-page"><header className="persal-module-header"><span className="persal-eyebrow">MYWCSA GOVAPPS / PERSAL</span><h1>Recruitment & Vacancies</h1><p>Manage vacancies, applications and recruitment enquiries across WCSA organisations.</p></header><RecruitmentWorkbench authorised={authorised}/></div>;
}
