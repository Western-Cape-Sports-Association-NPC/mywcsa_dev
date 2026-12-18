import { redirect } from "next/navigation";

// Compatibility URL used by MyCo and external-user credentials cards.
// Keep the existing GovApps authentication implementation as the single source.
export default function ExternalLoginAliasPage() {
  redirect("/login/external-user");
}
