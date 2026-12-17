# Wati → MyWCSA GovApps webhook

This endpoint receives Wati webhook events and records a minimal event ledger in Supabase. It does not create or replace a Wati chatbot, send automatic replies, or change the existing Wati workspace configuration.

## Endpoint

`POST https://govapps.wcsports.co.za/api/wati/webhook/<secret>`

The `<secret>` path segment must exactly match the server-only `WATI_WEBHOOK_SECRET` Vercel environment variable. Use a long random value (at least 32 characters). Never commit the value or send it in a screenshot.

`GET https://govapps.wcsports.co.za/api/wati/webhook/<secret>` is a basic availability check; it does not verify database connectivity.

## Required Vercel environment

- `WATI_WEBHOOK_SECRET` — long random webhook secret.
- `SUPABASE_URL` — existing Supabase project URL.
- `SUPABASE_SECRET_KEY` — server-only Supabase secret key (or the existing supported service-role environment variable).

Set the values for the intended environment in Vercel, then redeploy. Never use a `NEXT_PUBLIC_` variable for either secret.

## Database setup

Run `supabase/migrations/20261217_001_govapps_wati_events.sql` in the intended Supabase project's SQL Editor. The table has RLS enabled and denies browser roles; the endpoint writes with the existing server-only Supabase credential.

## Wati configuration

In Wati, open **Connectors → Webhooks**, add the endpoint URL above, enable the subscription, and select the inbound **Message Received** / `message` event supported by the workspace. Add status events only if their lifecycle data is required. Use Wati's sample callback to test delivery.

Wati expects a successful HTTP 200 response. GovApps returns 503 when persistence fails so Wati can retry. Duplicate provider message IDs are ignored safely.

## Stored fields

The table stores event ID/type, direction, sender phone/name, message text, conversation/ticket ID and provider timestamp. It does not store the complete raw webhook payload.

## Current scope and limitations

- Inbound events are stored; no automated customer response is sent.
- Human operators continue to work in the existing Wati Team Inbox.
- This is a receiver endpoint, not a public API for reading WCSA records.
- Configure the Vercel secret and run the SQL migration before enabling the webhook in Wati.
