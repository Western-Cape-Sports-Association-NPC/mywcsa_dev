# WCSA GovApps MCP Server

**Endpoint:** `https://govapps.wcsports.co.za/api/mcp`  
**Transport:** MCP Streamable HTTP, stateless JSON-RPC over authenticated POST  
**Protocol version:** `2025-03-26`  
**Server name:** `wcsa-govapps-mcp`

## Authentication and governance

Send the existing GovApps API bearer credential in the `Authorization: Bearer <token>` header. Configure `GOVAPPS_API_KEY` (or the existing legacy fallback `MYCO_GOVAPPS_API_KEY`) only in the Vercel server environment. Never place it in browser code, a public environment variable, a repository, or an AI prompt transcript.

Every tool call is proxied through the existing `/api/myco/v1` API. That API checks the configured active WCSA operator against `govapps_control_operators` on each protected request and applies existing role/team restrictions, control RPCs and audit logging. The MCP endpoint does not create a new identity or bypass those controls.

The existing governance allowlist for registering/approving GovApps OAuth connections remains:
- `ebranch@wcsports.co.za`
- `communications@wcsports.co.za`
- `zaylin@wcsports.co.za`

This MCP bearer integration is separate from OAuth consent. Do not treat a successful MCP connection as an OAuth registration or user sign-in.

## Available tools

| Tool | Purpose |
|---|---|
| `govapps_get_organisation` | Public WCSA organisation profile |
| `govapps_get_capabilities` | Operator role, capabilities and restrictions |
| `govapps_list_requests` | Recent permitted Command Centre requests |
| `govapps_get_request` | One permitted request by ID |
| `govapps_list_allocations` | Recent permitted allocations |
| `govapps_create_request` | Create a request through the existing control RPC |
| `govapps_update_request` | Update request status/team/assignee |
| `govapps_create_allocation` | Record an allocation |
| `govapps_update_allocation` | Update allocation lifecycle status |

## Explicit exclusions

The MCP server does not expose arbitrary SQL, database credentials, operator registration or credential management, staff password resets, payroll, HR, PERSAL, medical/wellness, or youth personal records. It does not remotely issue equipment, software licences or application access. Allocation tools only record the corresponding GovApps register entry. Existing operator role and team scope remain authoritative.

## Connect a client

Use the endpoint and bearer token in a trusted server-side MCP client:

```json
{
  "mcpServers": {
    "wcsa-govapps": {
      "url": "https://govapps.wcsports.co.za/api/mcp",
      "headers": {
        "Authorization": "Bearer ${GOVAPPS_API_KEY}"
      }
    }
  }
}
```

Replace the environment placeholder using the MCP client's secure secret manager. Do not paste the actual production token into configuration committed to Git.

## Deployment checklist

1. Ensure `GOVAPPS_API_KEY` and `GOVAPPS_API_ACTOR_EMAIL` are configured in Vercel Production and Preview.
2. Deploy the branch through the existing GitHub/Vercel workflow.
3. Send an authenticated `initialize` request, followed by `notifications/initialized` and `tools/list`.
4. Verify an unauthenticated request receives HTTP 401.
5. Verify protected tool calls return only data allowed to the configured operator.
6. Test write tools with non-production/test records before enabling them for live use.
7. Keep the MCP endpoint and any client credential server-side.

The endpoint is stateless: it does not issue MCP session IDs. It accepts JSON-RPC POST requests and does not provide GET-based server-sent event streams.
