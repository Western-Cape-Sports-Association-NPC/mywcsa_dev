# WCSA GovApps General API

## Purpose
A central, permission-controlled API for authorised applications and services connecting to WCSA GovApps. It is not tied to MyCO or any single client application.

**Production base URL:** https://govapps.wcsports.co.za/api/govapps/v1

## Shared API credential
WCSA uses one centrally managed shared bearer API key for connected applications. The same key authenticates each approved integration; it does not create additional permissions or bypass GovApps role checks.

Configure these server-only Vercel environment variables:
- `GOVAPPS_API_KEY`: a cryptographically random secret of at least 32 bytes. Keep it server-side and share only with approved server-to-server integrations.
- `GOVAPPS_API_ACTOR_EMAIL`: an existing, active WCSA GovApps control-operator identity approved for API activity.

For backward compatibility, the previous `MYCO_GOVAPPS_API_KEY` and `MYCO_GOVAPPS_ACTOR_EMAIL` variable names remain accepted as fallbacks. Set the new names before removing the legacy variables.

The configured operator is checked against the live `govapps_control_operators` register on every protected request. Existing database role rules remain authoritative. A shared key is not a super-admin credential: the current integration actor's role and team restrictions still apply. Do not grant the API actor broader privileges merely to make an integration work.

## Connection governance
Only these designated WCSA superadmin accounts may register applications or approve OAuth connections:
- `ebranch@wcsports.co.za`
- `communications@wcsports.co.za`
- `zaylin@wcsports.co.za`

This allowlist is a governance requirement for the GovApps OAuth connection/consent flow. The API bearer key itself does not implement OAuth login, app registration, or consent. Those OAuth flows must validate the existing GovApps/Auth.js session server-side and must not trust an email supplied by a client. OAuth implementation and end-to-end connection testing remain separate work.

## Read endpoints
- `GET /api/govapps/v1` — API health/index (public).
- `GET /api/govapps/v1/organisation` — public WCSA organisation profile.
- `GET /api/govapps/v1/capabilities` — enabled operations and access boundaries.
- `GET /api/govapps/v1/requests` — up to 100 recent Command Centre requests, scoped by operator role.
- `GET /api/govapps/v1/requests/{id}` — one permitted request.
- `GET /api/govapps/v1/allocations` — up to 100 recent allocations, scoped by operator role.

All protected reads require `Authorization: Bearer <shared-api-key>`.

## Write endpoint
`POST /api/govapps/v1/commands` accepts a JSON object with one of these actions:
- `create_request`
- `update_request`
- `create_allocation`
- `update_allocation`

All writes continue through existing GovApps control RPCs, role/approval checks and audit events. The API cannot grant operator access, create staff credentials, execute arbitrary SQL, or expose restricted HR, payroll, PERSAL, medical/wellness or youth personal records. Allocation records do not remotely issue equipment or licences.

## Legacy compatibility
The original `/api/myco/v1` route remains available for existing MyCO tests and integrations. Both route prefixes use the same shared credential and the same operator restrictions.

## Deployment and verification
1. Set `GOVAPPS_API_KEY` and `GOVAPPS_API_ACTOR_EMAIL` in Vercel Production and Preview.
2. Deploy the commit containing the general route.
3. Verify the public index returns `200`, a protected endpoint without a bearer key returns `401`, and a valid key returns only the configured operator's permitted data.
4. Test write actions with non-production/test records first.
5. Confirm the external application's supported connector method before sharing the key securely.

Do not claim a third-party app is connected until its authentication and read/write tests have passed.
