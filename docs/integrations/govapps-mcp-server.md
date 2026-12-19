# WCSA GovApps MCP Server

Contact: eBranch <ebranch@wcsports.co.za>

## Service

- Production resource URL: `https://govapps.wcsports.co.za/api/mcp`
- Protocol: MCP Streamable HTTP, JSON-RPC 2.0, protocol version `2025-03-26`
- Authentication: Microsoft Entra ID delegated OAuth 2.0 access tokens (v2 issuer); MCP clients must use Authorization Code + PKCE.
- Protected-resource metadata: `/.well-known/oauth-protected-resource` and the path-specific `/.well-known/oauth-protected-resource/api/mcp`.
- The MCP route is a resource server. It does not issue tokens, register OAuth clients, store client secrets, or implement the client's PKCE redirect flow. Entra issues tokens; the MCP client owns the authorization-code/PKCE interaction.

## Entra configuration

Create a single-tenant Entra app registration for the GovApps API.

1. Set supported account types to accounts in this organisational directory only.
2. Expose an API. Use the API application's client ID as the v2 access-token audience configured in `GOVAPPS_ENTRA_API_AUDIENCE`. Set the Application ID URI (commonly `api://<API-CLIENT-ID>`).
3. Add delegated scopes `govapps.read` and `govapps.write`. Configure the consent descriptions so users understand that read permits the published read tools and write permits Command Centre request/allocation changes.
4. Ensure access tokens issued for this API are v2 tokens. Configure an access-token optional claim that reliably supplies the WCSA sign-in email (prefer `preferred_username`; alternatively `upn` or `email`) so the API can map the signed identity to its operator record. The resource server validates tenant, issuer, audience, expiry/not-before, RSA signature and the delegated `scp` claim.
5. Register each MCP client as a separate client application. Add its exact redirect URI using the redirect URI type required by that MCP client (usually a public/native or web redirect as specified by the client).
6. Add delegated API permissions for `api://<API-CLIENT-ID>/govapps.read` and, only where needed, `govapps.write`. Grant tenant admin consent according to WCSA policy.
7. Configure the MCP client with the tenant-specific v2 authorization and token endpoints, the API scope(s), client ID and PKCE S256. Do not put a client secret in a public/native MCP client.
8. Optional client allowlist: set `GOVAPPS_MCP_ALLOWED_CLIENT_IDS` to comma-separated client application IDs. When set, tokens from other clients are rejected.

## Vercel environment

Set these in the existing GovApps Vercel project, for Preview and Production as appropriate:

| Variable | Purpose |
|---|---|
| `GOVAPPS_ENTRA_TENANT_ID` | WCSA Microsoft Entra tenant GUID |
| `GOVAPPS_ENTRA_API_AUDIENCE` | Exact v2 token `aud` value; normally the API app's client ID GUID |
| `GOVAPPS_API_KEY` | Server-only internal API bearer key; never expose to a browser or MCP client |
| `GOVAPPS_MCP_ALLOWED_CLIENT_IDS` | Optional comma-separated Entra client app IDs |

The existing internal API also accepts the legacy `MYCO_GOVAPPS_API_KEY` fallback. Keep secrets server-only. Do not configure `GOVAPPS_MCP_ALLOWED_EMAILS`: access is determined by the live operator record, not a static email allowlist.


### Supabase environment isolation

The internal GovApps API uses the server-only `SUPABASE_URL` and `SUPABASE_SECRET_KEY` configured for the deployment environment. Production currently has these values; the Vercel project inventory shows no general Preview values (the existing preview URL is branch-scoped to a separate CAMS branch). Before runtime testing this MCP branch, configure an isolated non-production Supabase project and add branch-scoped Preview values for `SUPABASE_URL` and `SUPABASE_SECRET_KEY`. Do not copy the production service-role secret into a preview deployment.

## EIC-only access boundary

This MCP server is exclusively for the WCSA eInnovation Centre (EIC). Every MCP request, including `initialize`, tool discovery and resource discovery, first resolves the signed-in identity against the live `govapps_control_operators` registry. Active operators with role `einnovation` and active ICT Directorate leadership with role `ict` are admitted at the MCP boundary, because the EIC operates under the leadership of ICT. Other roles, including director, viewer, Service Desk and BiT, are denied at the MCP boundary. The internal API independently enforces the EIC-only marker on MCP-originated requests; the EIC restriction does not broaden any underlying role, team, database RPC or audit permissions.

## User identity and authorisation

Each MCP request must carry a valid WCSA Entra delegated access token. The server derives the user's WCSA email from the signed token and forwards it over the server-only internal API channel as `X-GovApps-Actor-Email`. The API looks up that exact email in `govapps_control_operators` and rejects users who are missing, inactive or outside the allowed role set. It does not silently substitute a shared service operator for MCP requests.

Existing role and team restrictions, database RPC checks, and audit logging remain authoritative. The internal API key is not a substitute for the per-user operator check. Do not add broad staff to the Command Centre operator table merely to enable MCP.

## Published MCP resources

- `govapps://organisation` — public organisation profile.
- `govapps://applications` — active launcher metadata.
- `govapps://capabilities` — the signed-in operator's live role and restrictions.

## Published tools

### Read scope: `govapps.read`

- `govapps_get_organisation`
- `govapps_get_capabilities`
- `govapps_list_apps`
- `govapps_get_app`
- `govapps_list_requests`
- `govapps_get_request`
- `govapps_list_allocations`

### Write scope: `govapps.write`

- `govapps_create_request`
- `govapps_update_request`
- `govapps_create_allocation`
- `govapps_update_allocation`

The app catalogue reads only the non-sensitive launcher metadata in `govapps_launcher_apps`. A listed app, route, preview or restricted label is not an access grant.

## Important scope boundary

This release makes the MCP transport, Entra resource protection, user-to-operator identity mapping, app catalogue discovery and existing Command Centre request/allocation operations available through one MCP endpoint.

It does **not** yet expose every application workflow or every database record in GovApps. WorkHub/HR, PERSAL/personnel, payroll, AMS participant and school records, Membership personal/payment records, WCDA Events cases/documents, CAMS learner records, and external-user/business-partner data must each be integrated through dedicated server-side adapters that call their existing module authorisation checks. They must not be exposed through arbitrary table access or by bypassing each app's session/RLS/RPC policy. Payroll, medical/wellness, youth personal data and other restricted records remain excluded until the relevant data owner approves a specific least-privilege contract.

## Smoke test

1. Fetch both protected-resource metadata URLs and confirm they return the WCSA tenant authorization server and the two supported scopes.
2. Use an MCP client configured for Entra Authorization Code + PKCE to obtain an access token for the GovApps API.
3. Call `initialize`, then `tools/list`.
4. Call `govapps_list_apps` and verify the response contains only active launcher metadata.
5. Call `govapps_get_capabilities`; it must reflect the signed-in operator's role.
6. Test a read-only account with `govapps.write`: the API must deny writes.
7. Test a user absent from or inactive in `govapps_control_operators`: the API must deny the request.
8. Confirm a request/allocation change is reflected in the existing audit table. Use non-production test records for write tests.

## Deployment checklist

- [ ] Entra API app registration and delegated scopes created.
- [ ] MCP client app registration and exact redirect URI configured.
- [ ] Admin consent granted for required delegated scopes.
- [ ] Vercel environment variables configured in the intended environment.
- [ ] Each intended EIC user has an individual active `einnovation` operator record; non-EIC roles are denied.
- [ ] Preview deployment build passes.
- [ ] OAuth smoke tests pass with a real Entra-issued access token.
- [ ] Security review and owner approval completed before production promotion.

WCSA eBranch: `ebranch@wcsports.co.za`.
