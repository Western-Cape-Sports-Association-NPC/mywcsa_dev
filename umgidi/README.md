# UMGIDI WAKWA NGALO

Standalone Next.js application. Deploy this directory as the Vercel Root Directory; do not deploy from repository root or connect it to the existing MyWCSA GovApps Vercel project.

## Environment
- NEXT_PUBLIC_UMGIDI_SUPABASE_URL=https://ifehvmqhpxefplaoahgl.supabase.co
- NEXT_PUBLIC_UMGIDI_SUPABASE_KEY=<Supabase publishable key>

The publishable key is designed for browser use; all access is constrained by RLS. Never add a service-role/secret key to this application.

The family admin allowlist initially contains thimna.proline@gmail.com. Configure Supabase Auth email OTP delivery before enabling admin login. Private payment proofs are stored in the umgidi-private-proofs bucket.
