# MyWCSA GovApps API

Base URL: `https://govapps.wcsports.co.za/api`

- API index: `GET /api`
- Version 1 health: `GET /api/v1/health`
- OpenAPI document: `GET /api/docs`
- Wati inbound events: `POST /api/v1/integrations/wati/webhook/{token}`

## Wati / KonnectHub

Set the Vercel production and preview environment variable `WATI_WEBHOOK_TOKEN` to the privately issued webhook token. Configure Wati's webhook URL with that token in the final path segment. Subscribe to the inbound message events needed by KonnectHub.

The receiver validates the token, accepts JSON only, limits payloads to 64 KiB, stores events in `public.konnecthub_wati_events`, and treats identical payload retries as duplicates. The table has RLS enabled and grants no access to anonymous or authenticated client roles; server-side service-role access only.

Never place the webhook token in frontend code, public documentation, screenshots, or source control. Rotate it by changing the Vercel environment variable and updating the Wati webhook URL, then redeploy.
