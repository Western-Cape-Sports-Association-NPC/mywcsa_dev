import { randomUUID } from "node:crypto";
import NextAuth from "next-auth";
import MicrosoftEntraID from "next-auth/providers/microsoft-entra-id";
import Credentials from "next-auth/providers/credentials";
import { supabaseConfig } from "@/lib/ams/supabase";

type AccountRow={account_id:string;email:string;username:string;wcsa_id:string|null};
async function authenticate(accountType:"business_partner"|"external_user",identifier:string,password:string){const c=supabaseConfig();const r=await fetch(`${c.origin}/rest/v1/rpc/govapps_authenticate_account`,{method:"POST",headers:{apikey:c.secret,Authorization:`Bearer ${c.secret}`,"Content-Type":"application/json"},body:JSON.stringify({p_account_type:accountType,p_identifier:identifier,p_password:password}),cache:"no-store"});if(!r.ok)return null;const rows=await r.json() as AccountRow[];const a=rows[0];if(!a)return null;return{id:a.account_id,email:a.email,name:a.username,accountType,wcsaId:a.wcsa_id||undefined};}
type StaffPasswordRow={id:string;email:string;display_name:string;must_change:boolean};
async function authenticateStaff(email:string,password:string){
 const normalized=email.trim().toLowerCase();
 const allowed=/^[^@\s]+@wcsports\.co\.za$/.test(normalized) || ["wcsa.developers@westerncape.gov.za","ega.einnovation@westerncape.gov.za"].includes(normalized);
 if(!allowed||!password||password.length>200)return null;
 const config=supabaseConfig();
 const response=await fetch(config.origin+"/rest/v1/rpc/govapps_staff_authenticate",{method:"POST",headers:{apikey:config.secret,Authorization:"Bearer "+config.secret,"Content-Type":"application/json"},body:JSON.stringify({p_email:normalized,p_password:password}),cache:"no-store",signal:AbortSignal.timeout(10000)});
 if(!response.ok)return null;
 const rows=await response.json() as StaffPasswordRow[];
 const account=rows[0];if(!account)return null;
 return {id:account.id,email:account.email,name:account.display_name,mustChange:account.must_change};
}
export const {handlers,auth,signIn,signOut}=NextAuth({trustHost:true,session:{strategy:"jwt"},callbacks:{async jwt({token,account,user}){if(account){token.authProvider=account.provider;token.staffLoginNonce=randomUUID();}if(account?.provider==="microsoft-entra-id"){token.msAccess=account.access_token;token.msRefresh=account.refresh_token;token.msExpiry=account.expires_at;}if(account?.provider==="staff-password" && user){token.staffMustChange=Boolean((user as typeof user & {mustChange?:boolean}).mustChange);}return token;},async session({session,token}){if(session.user){const user=session.user as typeof session.user & {id?:string;authProvider?:string;staffLoginNonce?:string;staffMustChange?:boolean};user.id=String(token.sub||"");user.authProvider=typeof token.authProvider==="string"?token.authProvider:undefined;user.staffLoginNonce=typeof token.staffLoginNonce==="string"?token.staffLoginNonce:undefined;user.staffMustChange=token.staffMustChange===true;}return session;}},providers:[Credentials({id:"staff-password",name:"WCSA Staff Email & Password",credentials:{email:{label:"WCSA email",type:"email"},password:{label:"Password",type:"password"}},authorize:async credentials=>{const staff=await authenticateStaff(String(credentials.email||""),String(credentials.password||""));return staff?staff:null;}}),MicrosoftEntraID({clientId:process.env.AUTH_MICROSOFT_ENTRA_ID_ID!,clientSecret:process.env.AUTH_MICROSOFT_ENTRA_ID_SECRET!,issuer:process.env.AUTH_MICROSOFT_ENTRA_ID_ISSUER!,authorization:{params:{scope:"openid profile email offline_access User.Read Calendars.Read"}}}),Credentials({id:"business-partner",name:"Business Partner",credentials:{identifier:{label:"Email / username / WCSA ID",type:"text"},password:{label:"Password",type:"password"}},authorize:async c=>authenticate("business_partner",String(c.identifier||""),String(c.password||""))}),Credentials({id:"external-user",name:"External User",credentials:{identifier:{label:"Email / username / date of birth",type:"text"},password:{label:"Password",type:"password"}},authorize:async c=>authenticate("external_user",String(c.identifier||""),String(c.password||""))})]});
