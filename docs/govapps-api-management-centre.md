# GovApps API Management Centre

Route: `/apps/developer-centre`

The management workspace is restricted server-side to an authenticated WCSA staff session whose current `govapps_control_operators` record has role `director`. It does not trust a client-supplied role or email.

## Current capabilities
- Register an application with a unique slug, WCSA owner email, description, requested scopes and redirect URI allowlist.
- Activate, suspend or revoke an application.
- Issue one-time API credential secrets. Only SHA-256 hashes are stored in Supabase.
- Revoke credentials.
- Review recent management audit events.

## Security model
- Registry tables: `govapps_api_apps`, `govapps_api_credentials`, `govapps_api_audit`.
- RLS is enabled. `anon` and `authenticated` have no table privileges. Server-side service-role access is used only after `requireControlOperator()` and director-role checks.
- Credentials are random 256-bit secrets prefixed `wca_`. The raw secret is returned once and never stored.
- App status defaults to `pending`; only active apps can receive credentials.
- Credential scopes must be a subset of the app's approved scopes.

## Important release boundary
This is the registry and credential lifecycle foundation, not a completed OAuth 2.0 authorization server. Redirect URIs are stored for review only. The existing GovApps/MyCo API gateway still uses its legacy shared bearer secret and configured operator identity; the new registry credentials are **not accepted by that gateway yet**. Do not connect generated credentials to clients until gateway validation, per-key scope enforcement, rate limits, revocation checks and integration tests are completed and deployed.

## Operational route
`https://govapps.wcsports.co.za/apps/developer-centre`

## Database migration
`supabase/migrations/202612180001_govapps_api_application_registry.sql`
