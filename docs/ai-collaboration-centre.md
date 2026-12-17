# WCSA AI Collaboration Centre

## Delivery shape
The Centre is a first-party WorkHub module at `/workhub/collaboration`, plus a reusable integration contract. It is not a third-party browser extension. Both ChatGPT and Claude connect as server-side providers through the same WCSA gateway, so users do not install a separate plugin into each AI product.

## Current implementation status
- Protected WorkHub route using the existing NextAuth staff session.
- Initial collaboration UI for messages, files, meetings, whiteboard and notes.
- Supabase schema foundation for workspaces, memberships, rooms, messages, reactions, assets, meetings and audit events.
- Database migration has not been applied to a live project.
- No realtime message API, AI provider API, document storage workflow, call provider or meeting integration is active yet.
- The interface deliberately reports setup requirements rather than pretending messages have been saved or providers are connected.

## Provider setup
Store credentials only in server-side secret storage:
- `OPENAI_API_KEY`
- `ANTHROPIC_API_KEY`

Never prefix provider keys with `NEXT_PUBLIC_`, send them to a browser, commit them, or store them in a user-editable profile. Route all AI requests through authenticated server handlers. Add per-provider rate limits, budgets, model allowlists, request logging without sensitive prompt bodies, and an administrator kill switch. ChatGPT subscription access does not include API usage; Anthropic API usage is separately billed.

## Synchronisation contract
Every accepted human message must be durably inserted before the UI reports success. Use a client-generated idempotency key, database transaction, realtime subscription and reconnect catch-up cursor. AI responses must be attributed to the provider identity. File generation should create a private storage object, an asset row and a message attachment in one server workflow. Failed writes must show retry state and must not appear as sent.

## Security
- WorkHub staff session required on every route and API request.
- Preserve the existing WCSA staff authentication and PERSAL eligibility checks; do not create a second login.
- Workspace membership is the row-level access boundary. Provision members via a trusted administrator workflow only.
- Use private storage buckets and short-lived signed URLs.
- Validate uploads by size, MIME type and malware scanning before availability.
- Record membership changes, provider actions, file access and administrative operations in an append-only audit stream.
- Meeting recording/transcription must require clear notice and consent from participants.
- Do not send confidential WCSA documents to either AI provider until the organisation has approved the data-processing and retention arrangements.

## Activation sequence
1. Apply the reviewed Supabase migration to the intended development project.
2. Provision the workspace and verified staff memberships from the server, including the designated administrator.
3. Implement and test message CRUD, idempotency, realtime sync and audit writes.
4. Implement private asset storage and document-to-chat attachments.
5. Configure OpenAI and Anthropic server secrets separately and test provider routing.
6. Add meeting provider integration, then voice and whiteboard realtime features.
7. Run security tests, RLS checks, lint and production build before merging/deploying.
