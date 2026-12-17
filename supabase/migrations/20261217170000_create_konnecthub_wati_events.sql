create table if not exists public.konnecthub_wati_events (
  id bigint generated always as identity primary key,
  event_fingerprint text not null unique,
  event_type text not null default 'unknown',
  event_id text,
  payload jsonb not null,
  received_at timestamptz not null default now()
);

create index if not exists konnecthub_wati_events_received_at_idx
  on public.konnecthub_wati_events (received_at desc);

alter table public.konnecthub_wati_events enable row level security;

revoke all on table public.konnecthub_wati_events from anon, authenticated;
grant insert, select on table public.konnecthub_wati_events to service_role;
grant usage, select on sequence public.konnecthub_wati_events_id_seq to service_role;
