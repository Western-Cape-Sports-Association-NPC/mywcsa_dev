import { auth } from "@/auth";
import { redirect } from "next/navigation";
import CollaborationClient from "./CollaborationClient";

export const metadata = { title: "AI Collaboration Centre | WCSA WorkHub" };

export default async function CollaborationPage() {
  const session = await auth();
  if (!session?.user) redirect("/login/staff?returnTo=%2Fworkhub%2Fcollaboration");
  return <CollaborationClient displayName={session.user.name || "WCSA colleague"} />;
}
