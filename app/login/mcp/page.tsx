import type { Metadata } from "next";
import { redirect } from "next/navigation";
import { AuthError } from "next-auth";
import { auth, signIn } from "@/auth";

export const metadata: Metadata = {
  title: "EIC MCP Sign In | MyWCSA GovApps",
  description: "GovApps username and password sign-in for approved EIC developers."
};
function safeDestination(value?:string) {
  return value && /^\/(?!\/|\\)[^\\\r\n]*$/.test(value) ? value : "/my-apps";
}
export default async function McpLoginPage({searchParams}:{searchParams:Promise<{returnTo?:string;error?:string}>}) {
  const {returnTo,error}=await searchParams;
  const destination=safeDestination(returnTo);
  const session=await auth();
  const user=session?.user as ({authProvider?:string}|undefined);
  if(user?.authProvider==="staff-password") redirect(destination);
  async function submit(formData:FormData) {
    "use server";
    const email=String(formData.get("email")||"").trim().toLowerCase();
    const password=String(formData.get("password")||"");
    try {
      await signIn("staff-password",{email,password,redirectTo:destination});
    } catch(cause) {
      if(cause instanceof AuthError) redirect("/login/mcp?error=CredentialsSignin&returnTo="+encodeURIComponent(destination));
      throw cause;
    }
  }
  return <main style={{minHeight:"100vh",display:"grid",placeItems:"center",padding:24,background:"#f2f6fb",fontFamily:"Arial,sans-serif",color:"#102b5c"}}>
    <section style={{width:"100%",maxWidth:440,background:"#fff",border:"1px solid #d9e4f1",borderRadius:18,padding:32,boxShadow:"0 18px 55px rgba(12,39,84,.09)"}}>
      <p style={{fontSize:11,fontWeight:800,letterSpacing:1.5,color:"#206eb7",margin:0}}>WESTERN CAPE SPORTS ASSOCIATION</p>
      <h1 style={{fontSize:26,color:"#001484",margin:"12px 0 8px"}}>EIC MCP sign in</h1>
      <p style={{fontSize:14,lineHeight:1.6,color:"#60738f",margin:"0 0 24px"}}>Sign in with your approved GovApps developer username and password. This access does not use Microsoft sign-in.</p>
      {error&&<p role="alert" style={{padding:12,background:"#fff1f2",color:"#a21d3b",borderRadius:9,fontSize:13}}>Sign-in failed. Check your details or confirm that your EIC account has been provisioned.</p>}
      <form action={submit} style={{display:"grid",gap:15}}>
        <label style={{display:"grid",gap:7,fontSize:12,fontWeight:700}}>Developer username
          <input name="email" type="email" required autoComplete="username" placeholder="name@westerncape.gov.za" style={{padding:13,border:"1px solid #c7d6e8",borderRadius:9,fontSize:14}}/>
        </label>
        <label style={{display:"grid",gap:7,fontSize:12,fontWeight:700}}>GovApps password
          <input name="password" type="password" required autoComplete="current-password" style={{padding:13,border:"1px solid #c7d6e8",borderRadius:9,fontSize:14}}/>
        </label>
        <button type="submit" style={{padding:14,background:"#001484",color:"#fff",border:0,borderRadius:10,fontSize:14,fontWeight:700,cursor:"pointer"}}>Continue to EIC MCP</button>
      </form>
      <p style={{fontSize:11,lineHeight:1.6,color:"#7b8ca4",margin:"20px 0 0"}}>Access is restricted to the approved EIC developer accounts and ICT leadership. Operational actions are attributed to eBranch.</p>
    </section>
  </main>;
}
