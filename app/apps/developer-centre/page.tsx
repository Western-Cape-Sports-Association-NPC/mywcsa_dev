import { requireControlOperator, ControlAccessError } from "@/lib/control/centre";
import { redirect } from "next/navigation";
import GovAppsApiConsole from "./GovAppsApiConsole";

export const dynamic = "force-dynamic";
export const metadata = { title: "GovApps API Management | MyWCSA GovApps" };

export default async function GovAppsApiManagementPage() {
  try {
    const operator = await requireControlOperator();
    if (operator.role !== "director") {
      return <main className="mx-auto max-w-4xl p-8"><h1 className="text-2xl font-semibold">Access restricted</h1><p className="mt-2 text-sm text-slate-600">Director-level GovApps administration access is required.</p></main>;
    }
    return <GovAppsApiConsole operatorName={operator.display_name || operator.full_name || operator.email} />;
  } catch (error) {
    if (error instanceof ControlAccessError && error.status === 403) redirect("/login/staff");
    throw error;
  }
}
