# MyWCSA GovApps API v1 — implementation guide

Status: implementation reference for the currently deployed API. This document describes only routes verified in the repository; it is not a promise of unrestricted database access.

## Service

- Production origin: https://govapps.wcsports.co.za
- GovApps API base: `/api/govapps/v1`
- MyCo-compatible base: `/api/myco/v1`
- Both versioned bases currently resolve to the same handler.
- Runtime: Next.js Node.js route handler on Vercel.
- Data source: the configured MyWCSA GovApps Supabase project, accessed server-side.

## Authentication and authorisation

Protected requests use:

```http
Authorization: Bearer <GOVAPPS_API_KEY>
```

The server accepts the configured `GOVAPPS_API_KEY` or legacy `MYCO_GOVAPPS_API_KEY` environment variable. The operator identity is configured separately through `GOVAPPS_API_ACTOR_EMAIL` or `MYCO_GOVAPPS_ACTOR_EMAIL`. It must be an active `@wcsports.co.za` operator in `govapps_control_operators`.

The handler compares bearer values using a timing-safe comparison. Missing credentials return HTTP 401. A missing operator configuration returns HTTP 503; an inactive or unauthorised operator returns HTTP 403.

**Current limitation:** this is a shared static bearer-key integration with one configured operator identity, not a full OAuth client registry. Do not distribute the key to browsers, mobile apps, public code, or end users. Do not describe this as per-application credentials or per-user delegated access. Rotate keys through the hosting secret manager and update authorised clients together.

## Verified endpoints

All responses are JSON and use `Cache-Control: no-store, private`.

| Method | Path | Access | Purpose |
|---|---|---|---|
| GET | `/api/govapps/v1` | Public | Service health and endpoint index |
| GET | `/api/govapps/v1/organisation` | Public | WCSA public organisation profile |
| GET | `/api/govapps/v1/capabilities` | Bearer + active operator | Effective role, available read/write operations and restrictions |
| GET | `/api/govapps/v1/requests` | Bearer + active operator | Up to 100 command-centre requests |
| GET | `/api/govapps/v1/requests/{id}` | Bearer + active operator | One command-centre request |
| GET | `/api/govapps/v1/allocations` | Bearer + active operator | Up to 100 asset/software/access allocations |
| POST | `/api/govapps/v1/commands` | Bearer + active operator | Validated command-centre mutations |

The equivalent `/api/myco/v1` paths are supported for the MyCo integration.

## Command payloads

### Create a service request

```json
{
  "action": "create_request",
  "kind": "support",
  "title": "Example support request",
  "description": "Describe the issue and the help required.",
  "priority": "normal"
}
```

Allowed kinds: `support`, `staff_account`, `business_partner`, `access`, `device`, `software`, `other`.

Allowed priorities: `low`, `normal`, `high`, `critical`.

Account requests require `target_email`. Optional `wcsa_id` may be supplied where relevant.

### Update a service request

```json
{
  "action": "update_request",
  "id": 123,
  "status": "in_progress",
  "team": "servicedesk",
  "assignee": "staff@wcsports.co.za",
  "external_reference": "FULFILMENT-REF"
}
```

Allowed statuses: `new`, `triage`, `assigned`, `awaiting_approval`, `approved`, `in_progress`, `resolved`, `rejected`, `closed`.

Allowed teams: `servicedesk`, `einnovation`, `bit`, `ict`.

### Create an allocation

```json
{
  "action": "create_allocation",
  "category": "device",
  "item_name": "Laptop",
  "recipient_email": "staff@wcsports.co.za",
  "asset_tag": "WCSA-DEVICE-001",
  "note": "Issued following verified handover."
}
```

Allowed categories: `device`, `software`, `licence`, `access`. Optional `reference_request_id` links the allocation to a request.

### Update an allocation

```json
{
  "action": "update_allocation",
  "id": 123,
  "status": "returned"
}
```

Allowed statuses: `allocated`, `returned`, `retired`, `revoked`.

## Role boundaries

- `director` and `einnovation`: cross-team command-centre operations permitted by the database RPCs.
- `servicedesk`: command-centre operations subject to database RPC policy.
- `bit`: request and allocation reads are restricted to the BiT team.
- `ict`: request and allocation reads are restricted to the ICT team.
- `viewer`: read-only; descriptions are omitted from request responses.

The database RPCs remain the authority for mutation permission and audit logging. API checks are an additional boundary, not a replacement for database enforcement.

## Explicit exclusions

This API does not grant general access to all Supabase tables or WCSA systems. It does not expose payroll, HR/personnel, PERSAL, medical/wellness, youth participant or other sensitive records. It does not create Microsoft Entra accounts, issue licences, send WhatsApp messages, or perform payments. A recorded allocation is not proof that an item was physically delivered.

## Error handling

| HTTP | Meaning |
|---|---|
| 200 | Request accepted and handled |
| 400 | Invalid JSON, command, or field values |
| 401 | Missing or invalid bearer token |
| 403 | Operator inactive, unauthorised, or read-only for a write |
| 404 | Unknown resource or request not found |
| 413 | Command body exceeds 10 KB |
| 500 | Backend operation failed |
| 503 | Required API operator configuration missing |

Clients must inspect both the HTTP status and JSON `ok` field. Never assume a mutation succeeded unless the API returns HTTP 200 with `ok: true` and a durable result.

## Release and security checklist

- [ ] Configure a unique high-entropy API secret in Vercel production and preview environments.
- [ ] Configure the intended operator email and confirm its active database role.
- [ ] Remove the legacy shared key after all clients have migrated.
- [ ] Add per-client credentials, scopes, expiry, revocation and usage audit before wider third-party distribution.
- [ ] Add request rate limits and idempotency keys for mutation endpoints.
- [ ] Run automated tests for unauthenticated, wrong-key, inactive-operator, viewer-write, team-boundary and valid mutation cases.
- [ ] Verify production health and protected endpoint behaviour after deployment.
- [ ] Keep service-role credentials and bearer secrets server-side only.

## Related implementation

- Handler: `app/api/myco/v1/[[...resource]]/route.ts`
- GovApps alias: `app/api/govapps/v1/[[...resource]]/route.ts`
- Database operations: `lib/control/centre`
- Control-centre policy: `docs/govapps-command-centre.md`
