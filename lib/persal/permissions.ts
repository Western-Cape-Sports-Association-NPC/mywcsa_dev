import type {Official,Workspace} from "@/lib/persal/server";
export const permissions:Record<string,Workspace[]> = {
 "utilities":["executive","management","personnel","finance","ict_bit","innovation","communications"],
 "human-resource-planning":["executive","management","personnel"],
 "personnel-administration":["personnel","executive"],
 "supporting-sub-systems":["personnel","management","executive"],
 "salary-administration":["finance","executive"],
 "payroll":["finance","executive"],
 "management-information":["executive","management","personnel","finance"],
 "back-office":["executive","personnel","ict_bit","innovation","communications"]
};
export function permittedWorkspaces(official:Official,module:string):Workspace[]{
 const eligible=permissions[module]||[];
 return official.workspaces.filter(w=>eligible.includes(w));
}
export function canUseModule(official:Official,module:string){return permittedWorkspaces(official,module).length>0;}
export function caseWorkspace(official:Official,module:string):Workspace|null{
 const allowed=permittedWorkspaces(official,module);
 return allowed.includes(official.primary)?official.primary:allowed[0]||null;
}
export const sensitiveModule=(module:string)=>module==="salary-administration"||module==="payroll";
