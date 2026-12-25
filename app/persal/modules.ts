export type PersalModuleDefinition = {
  slug:string;
  code:string;
  name:string;
  icon:string;
  description:string;
  tabs:readonly string[];
  hidden?:boolean;
  href?:string;
};

export const persalModules:readonly PersalModuleDefinition[] = [
  { slug:"human-resource-planning", code:"1", name:"Establishment", icon:"▦", description:"Organisational units, approved posts and salary levels", tabs:["Units and departments","Posts","Salary levels and notches"] },
  { slug:"personnel-administration", code:"2", name:"Personnel", icon:"♙", description:"Appointments, employee records, movements and terminations", tabs:["Appoint employee","Maintain personal details","Transfers and promotions","Terminations","Employee enquiry"] },
  { slug:"supporting-sub-systems", code:"3", name:"Leave", icon:"◷", description:"Leave applications, approvals and employee balances", tabs:["Apply for leave","Approve leave","Leave balances"] },
  { slug:"salary-administration", code:"4", name:"Remuneration", icon:"▥", description:"Salary, allowances, deductions and transport claims", tabs:["Salary and allowances","Deductions","Claims"] },
  { slug:"payroll", code:"5", name:"Payroll", icon:"▤", description:"Controlled monthly payroll calculation, approval, release and reversals", tabs:["Open payroll run","Calculate","Approve and release","Reversals"] },
  { slug:"self-service", code:"6", name:"Self-service (WorkHub)", icon:"♧", description:"Employee payslips, leave and tax certificates in WorkHub", href:"/workhub", tabs:["My payslips","My leave","My tax certificates"] },
  { slug:"management-information", code:"7", name:"Reports", icon:"▧", description:"Payroll registers, reconciliation, statutory and leave-liability reporting", tabs:["Payroll register","Bank reconciliation","Statutory","Leave liability"] },
  { slug:"back-office", code:"8", name:"Administration", icon:"⚙", description:"Users, roles, effective-dated settings and audit records", tabs:["Users and roles","Settings and rates","Audit log"] },
  { slug:"utilities", code:"", name:"Utilities", icon:"⌕", description:"Assigned tasks and controlled reference lookups", hidden:true, tabs:["Transaction Search","My Tasks","Correction Register","Reference Codes","Duplicate Review"] }
];

export const workspaceNames:Record<string,string> = {
  executive:"Executive Directors", management:"Management Team", personnel:"People's Management",
  finance:"Finance Department", ict_bit:"ICT & BiT Directors", innovation:"WCSA e-Innovation", communications:"Communications"
};
