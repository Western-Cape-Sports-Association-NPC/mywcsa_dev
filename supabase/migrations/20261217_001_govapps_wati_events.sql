-- GovApps Wati integration: private inbound event ledger.
-- No browser access; only the server-side Supabase service credential may write.

begin;

create table if not exists public.govapps_wati_events (
  event_id text primary key check (char_length(event_id) between 1 and 180),
  event_type text not null check (char_length(event_type) between 1 and 100),
  direction text not null check (direction in ('inbound', 'outbound_status', 'event')),
  sender_phone text,
  sender_name text,
  message_text text,
  conversation_id text,
  provider_timestamp timestamptz,
  received_at timestamptz not null default now()
);

create index if not exists govapps_wati_events_received_at_idx
  on public.govapps_wati_events (received_at desc);

create index if not exists govapps_wati_events_sender_phone_idx
  on public.govapps_wati_events (sender_phone, received_at desc)
  where sender_phone is not null;

alter table public.govapps_wati_events enable row level security;

revoke all on table public.govapps_wati_events from anon, authenticated;
grant all on table public.govapps_wati_events to service_role;

commit;
