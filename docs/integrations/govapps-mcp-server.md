# WCSA GovApps MCP Server

Contact: eBranch <ebranch@wcsports.co.za>

## Service

- MCP endpoint: `https://govapps.wcsports.co.za/api/mcp`
- Protocol: MCP Streamable HTTP, JSON-RPC 2.0, protocol version `2025-03-26`
- Authentication: GovApps-owned OAuth 2.1 authorization-code flow with PKCE (S256). Microsoft Entra is not used by the MCP authorization server.
- Normal GovApps Microsoft sign-in elsewhere in the application remains unchanged.
- OAuth metadata: `/.well-known/oauth-protected-resource/api/mcp` and `/.well-known/oauth-authorization-server`
- OAuth endpoints: `/api/mcp/oauth/register`, `/api/mcp/oauth/authorize`, and `/api/mcp/oauth/token`

## Sign-in

The OAuth authorization endpoint redirects the user to the existing GovApps staff email/password sign-in when there is no active staff-password session. After sign-in, the server checks the live operator registry and issues a short-lived authorization code bound to the registered client, redirect URI and PKCE S256 challenge. The token endpoint exchanges the one-time code for a 30-minute access token and an 8-hour rotating refresh token. Only token hashes are stored.

Approved EIC developer sign-in identities are:
- `wcsa.developers@westerncape.gov.za`
- `ega.einnovation@westerncape.gov.za`

Those identities must be provisioned as enabled rows in `govapps_staff_password_accounts` before they can sign in. No passwords are stored in source code. Existing WCSA staff-password accounts continue to work. Business-partner, external-user and Microsoft Entra sessions are not accepted by the MCP authorization flow.

## EIC and audit boundary

The EIC operates under and is led by the ICT Directorate. Only active `einnovation` operators and active `ict` leadership are admitted. Each access token retains the individual developer principal. For the internal API call, the acting operator is `ebranch@wcsports.co.za`; the individual principal is separately passed as `X-GovApps-Principal-Email`. This preserves eBranch as the operational/audit identity without changing its existing ICT operator role.

The live operator check is repeated for MCP requests. Existing module permissions, team restrictions, RPC validation and database authorisation remain authoritative. MCP access does not grant arbitrary database access.

## Exposed resources and tools

Resources:
- `govapps://organisation`
- `govapps://applications`
- `govapps://capabilities`

Read tools (`govapps.read`):
- `govapps_get_organisation`
- `govapps_get_capabilities`
- `govapps_list_apps`
- `govapps_get_app`
- `govapps_list_requests`
- `govapps_get_request`
- `govapps_list_allocations`

Write tools (`govapps.write`):
- `govapps_create_request`
- `govapps_update_request`
- `govapps_create_allocation`
- `govapps_update_allocation`

This MCP release exposes the implemented GovApps catalogue and Command Centre operations. It does not yet expose every GovApps module or every database record. PERSAL/HR, payroll, CAMS learner records, WCDA Events, Membership personal/payment records, wellness/medical records and other restricted systems require dedicated adapters with their own existing authorisation checks.

## Deployment and verification

The changes are being prepared on `feat/govapps-mcp-ecosystem` in PR #58. The database migration must be applied to the intended environment before the OAuth endpoints can issue tokens. Do not apply it to production until the branch has passed build and preview verification and the production change is approved.

Required environment variables are the existing server-only `SUPABASE_URL`, `SUPABASE_SECRET_KEY` (or configured service-role equivalent), and `GOVAPPS_API_KEY` (or existing `MYCO_GOVAPPS_API_KEY` fallback). Never expose service-role credentials or internal API keys to the browser or MCP client.

Smoke tests:
1. Fetch `/.well-known/oauth-protected-resource/api/mcp` and `/.well-known/oauth-authorization-server`.
2. Register a test client with an HTTPS or localhost redirect URI.
3. Complete the staff-password sign-in and PKCE authorization-code exchange.
4. Confirm `initialize` and `tools/list` work with the returned bearer token.
5. Confirm expired tokens, invalid PKCE verifiers, unregistered redirect URIs and non-EIC operators are rejected.
6. Confirm internal audit attribution remains eBranch and the principal identity remains separately traceable.
