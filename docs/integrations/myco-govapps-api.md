# MyCo ↔ MyWCSA GovApps API

## Purpose

This is the first, read-only integration surface for MyCo to access approved public WCSA organisational information through MyWCSA GovApps.

Base path: `/api/myco/v1`

## Authentication

Every request must include:

```http
Authorization: Bearer <MYCO_GOVAPPS_API_KEY>
```

Configure `MYCO_GOVAPPS_API_KEY` as a Vercel Environment Variable for the intended deployment environment. Generate a random secret of at least 32 bytes. Never place it in browser code, source control, chat messages, or MyCo prompts. Share it only through MyCo's secure connection flow if MyCo confirms it supports custom bearer-token API connections.

## Enabled endpoints

- `GET /api/myco/v1` — API index.
- `GET /api/myco/v1/organisation` — WCSA public organisation profile.
- `GET /api/myco/v1/capabilities` — current access boundary.

All endpoints are read-only. POST, PUT and DELETE are rejected.

## Security boundary

This initial release does not expose staff records, HR, payroll, banking, medical/wellness, disciplinary, youth/student personal data, credentials, or other confidential operational records. It does not provide write actions. Additional resources must be implemented as explicit allow-listed endpoints, with role-based authorisation, audit logging, and data minimisation.

## MyCo connection status

MyCo's public Connected Apps catalogue documents selected app connectors (including API-key connections for certain named services), but does not currently document a general-purpose custom REST API connection. Do not assume that adding this endpoint automatically makes it selectable in MyCo. Confirm custom connector/partner onboarding with MyCo support before sharing credentials.

## Deployment checklist

1. Add `MYCO_GOVAPPS_API_KEY` to Vercel for the intended environment.
2. Deploy the matching Git branch to the intended Vercel environment.
3. Test unauthorised requests return HTTP 401.
4. Test authenticated requests to the three GET endpoints.
5. Ask MyCo support whether they accept a custom REST connector, OpenAPI definition, or partner integration.
6. Only after MyCo confirms a supported connection method, share the API credentials through its secure flow.
