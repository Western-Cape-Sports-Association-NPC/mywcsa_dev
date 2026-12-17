# MyCO and MyWCSA GovApps API

## Purpose
A permission-controlled integration interface for MyCO to read approved Command Centre operational records and perform approved ServiceDesk, e-Innovation, BiT and ICT actions.

Base path: /api/myco/v1

## Authentication and operator identity
Every request requires Authorization: Bearer MYCO_GOVAPPS_API_KEY.

Configure two server-only Vercel environment variables for the intended deployment:
- MYCO_GOVAPPS_API_KEY: random secret of at least 32 bytes.
- MYCO_GOVAPPS_ACTOR_EMAIL: dedicated WCSA staff operator identity already approved and active in govapps_control_operators.

The API key authenticates the integration. The configured operator email is checked against the live GovApps operator register on every request. The database's existing role rules remain authoritative. Do not configure MyCO as a director unless that authority has been formally approved. A viewer role is read-only; departmental roles are limited to their team for requests and allocations. Mutations use existing GovApps database functions and audit events under the dedicated integration operator identity.

Never put credentials in source control, browser code, prompts or chat messages. Share the key only through a secure MyCO connection flow after MyCO confirms it supports custom REST API connections.

## Read endpoints
- GET /api/myco/v1 — API index.
- GET /api/myco/v1/organisation — public WCSA organisation profile.
- GET /api/myco/v1/capabilities — enabled operations and access boundaries.
- GET /api/myco/v1/requests — up to 100 recent Command Centre requests, scoped by operator role.
- GET /api/myco/v1/requests/{id} — one permitted request.
- GET /api/myco/v1/allocations — up to 100 recent allocations, scoped by operator role.

Viewer role receives a reduced request summary. Staff personal records, PERSAL, HR, payroll, banking, medical/wellness, disciplinary and youth/student personal records are not exposed.

## Write endpoint
POST /api/myco/v1/commands accepts one JSON object with an action.

Supported actions:
- create_request: create a Command Centre request with kind, title, description, priority and optional target email/WCSA ID.
- update_request: update an existing request's status, team, assignee and external confirmation reference.
- create_allocation: record an equipment/software/licence/access allocation after actual fulfilment.
- update_allocation: update an allocation status (allocated, returned, retired or revoked).

The database enforces team, approval and completion rules. MyCO cannot grant operator access, create staff credentials, issue Microsoft accounts/licences, execute arbitrary SQL, or delete records. Allocation entries record actual fulfilment; they do not remotely issue equipment or licences.

## Deployment checklist
1. Confirm a dedicated MyCO integration operator has been approved and provisioned in govapps_control_operators.
2. Set the two environment variables in Vercel for the intended environment.
3. Deploy the matching branch and verify unauthorised requests return 401.
4. Verify the configured operator is active and its role returns from /capabilities.
5. Test read endpoints and the four write actions with non-production/test records first.
6. Confirm MyCO's supported custom connector method before sharing the API key.

## MyCO connection status
A GovApps API and OpenAPI description do not automatically create a MyCO connection. MyCO must support custom REST/OpenAPI connectors or approve a partner integration. Do not assume a generic connector is available until confirmed with MyCO.
