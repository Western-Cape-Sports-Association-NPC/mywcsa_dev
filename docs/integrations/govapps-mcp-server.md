# WCSA GovApps MCP Server

**Endpoint:** `https://govapps.wcsports.co.za/api/mcp`  
**Transport:** MCP Streamable HTTP, stateless JSON-RPC POST  
**Protocol version:** `2025-03-26`  
**Authentication:** Microsoft Entra OAuth 2.0 access tokens (resource-server validation)  
**Protected-resource metadata:** `https://govapps.wcsports.co.za/.well-known/oauth-protected-resource`

## OAuth configuration

The MCP endpoint no longer accepts a static API key from MCP clients. It validates Microsoft Entra v2 access-token signatures against the tenant's published signing keys and checks issuer, tenant ID, API audience, expiry, not-before time, WCSA email domain, configured user allowlist and delegated scopes.

Configure these server-only Vercel environment variables:

- `GOVAPPS_ENTRA_TENANT_ID`: WCSA Microsoft Entra tenant GUID.
- `GOVAPPS_ENTRA_API_AUDIENCE`: exact `aud` value issued for the GovApps API (normally the API Application ID URI or configured client ID, matching the actual token).
- `GOVAPPS_MCP_ALLOWED_EMAILS`: comma-separated, explicitly approved WCSA staff sign-in addresses. Until individual GovApps operator-to-user mapping is implemented, this allowlist must contain only users approved to act through the configured API operator identity.
- `GOVAPPS_API_KEY` (or legacy `MYCO_GOVAPPS_API_KEY`): internal server-to-server credential used only by the MCP server when calling the existing GovApps API.
- `GOVAPPS_API_ACTOR_EMAIL`: existing active WCSA GovApps control-operator identity used by the internal API.

Register a Microsoft Entra application for the GovApps API. Set its Application ID URI/audience to the value used above and expose delegated scopes `govapps.read` and `govapps.write`. Authorise the MCP client application in the WCSA tenant, configure the redirect URI required by that client, and grant the approved delegated consent. Request an access token for the GovApps API resource; an ID token or Microsoft Graph token is not accepted.

The endpoint is a protected resource, not an OAuth authorization server. Microsoft Entra performs user sign-in, consent, authorization-code flow and PKCE. MCP clients must use Entra's tenant-specific authorization/token endpoints and the protected-resource metadata to discover the authorization server. Dynamic client registration is not implemented; register each MCP client in Entra.

## Scope and governance

- `govapps.read`: read-only tools.
- `govapps.write`: request/allocation write tools.

The MCP service verifies the Entra JWT signature using the tenant JWKS and checks `iss`, `tid`, `aud`, `exp`, `nbf`, `scp` and the approved WCSA user allowlist. The internal GovApps API call uses the server-side API credential; no static API credential is sent to the MCP client.

The existing GovApps API continues to enforce its configured active operator, role/team restrictions, control RPCs, validation and audit logging. This first OAuth iteration still uses the configured API operator as the internal actor; do not add users to the OAuth allowlist until their authority to act through that operator is explicitly approved. Per-user operator mapping is a required next hardening step before broad staff rollout.

## Available tools

| Tool | Scope | Purpose |
|---|---|---|
| `govapps_get_organisation` | `govapps.read` | Public WCSA organisation profile |
| `govapps_get_capabilities` | `govapps.read` | Operator role and permitted operations |
| `govapps_list_requests` | `govapps.read` | Recent permitted Command Centre requests |
| `govapps_get_request` | `govapps.read` | One permitted request by ID |
| `govapps_list_allocations` | `govapps.read` | Recent permitted allocations |
| `govapps_create_request` | `govapps.write` | Create a request through existing control RPC |
| `govapps_update_request` | `govapps.write` | Update request status/team/assignee |
| `govapps_create_allocation` | `govapps.write` | Record an allocation |
| `govapps_update_allocation` | `govapps.write` | Update allocation lifecycle status |

## Explicit exclusions

This MCP version does not expose arbitrary SQL, database credentials, operator registration or credential management, staff password resets, payroll, HR, PERSAL, medical/wellness or youth personal records. Allocation tools record register entries; they do not remotely issue equipment, software licences or application access.

## Client setup

Configure the MCP client to use the endpoint and complete Microsoft Entra OAuth authorization-code flow with PKCE. Do not configure a static bearer key in the MCP client. The client must request the GovApps API audience and the required delegated scopes. Use a tenant-specific Entra registration and secure the client secret (if the client type requires one) in its own secret manager.

## Deployment checklist

1. Register the GovApps API application in the WCSA Entra tenant and expose `govapps.read` and `govapps.write`.
2. Register/approve each MCP client and its redirect URI in Entra; grant only approved delegated consent.
3. Set the five server-side environment variables listed above in Vercel Preview and Production.
4. Deploy the branch through the existing GitHub/Vercel workflow.
5. Confirm the protected-resource metadata endpoint returns the WCSA tenant authorization server.
6. Test that no token, wrong tenant, wrong audience, expired token, unapproved WCSA identity and missing scope are rejected.
7. Test read/write operations with a non-production/test record and confirm GovApps role checks and audit logs.
8. Do not enable general staff until per-user operator mapping and least-privilege roles are in place.

Contact: `ebranch@wcsports.co.za`.
