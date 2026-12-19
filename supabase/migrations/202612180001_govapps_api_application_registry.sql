-- See Supabase migration govapps_api_application_registry applied directly to project dqcthutnrjylswwlvftx.
-- This file is the repository copy of that additive migration.
create table if not exists public.govapps_api_apps (id uuid primary key default gen_random_uuid(), slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{2,59}$'), name text not null check (char_length(btrim(name)) between 3 and 100), description text not null default '' check (char_length(description) <= 1000), owner_email text not null check (owner_email = lower(btrim(owner_email)) and owner_email ~ '^[^ @]+@wcsports[.]co[.]za$'), status text not null default 'pending' check (status in ('pending','active','suspended','revoked')), scopes text[] not null default array['organisation:read']::text[], redirect_uris text[] not null default '{}'::text[], created_by text not null check (created_by = lower(btrim(created_by))), created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table if not exists public.govapps_api_credentials (id uuid primary key default gen_random_uuid(), app_id uuid not null references public.govapps_api_apps(id) on delete cascade, label text not null check (char_length(btrim(label)) between 2 and 80), key_prefix text not null, secret_hash text not null unique check (secret_hash ~ '^[a-f0-9]{64}$'), scopes text[] not null default array['organisation:read']::text[], expires_at timestamptz, last_used_at timestamptz, revoked_at timestamptz, created_by text not null check (created_by = lower(btrim(created_by))), created_at timestamptz not null default now());
create index if not exists govapps_api_credentials_app_idx on public.govapps_api_credentials(app_id);
create index if not exists govapps_api_credentials_active_idx on public.govapps_api_credentials(secret_hash) where revoked_at is null;
create table if not exists public.govapps_api_audit (id bigint generated always as identity primary key, actor_email text not null, app_id uuid references public.govapps_api_apps(id) on delete set null, credential_id uuid references public.govapps_api_credentials(id) on delete set null, action text not null check (char_length(action) between 2 and 80), detail jsonb not null default '{}'::jsonb, happened_at timestamptz not null default now());
create index if not exists govapps_api_audit_time_idx on public.govapps_api_audit(happened_at desc);
create index if not exists govapps_api_audit_app_idx on public.govapps_api_audit(app_id, happened_at desc);
alter table public.govapps_api_apps enable row level security;
alter table public.govapps_api_credentials enable row level security;
alter table public.govapps_api_audit enable row level security;
revoke all on public.govapps_api_apps from anon, authenticated;
revoke all on public.govapps_api_credentials from anon, authenticated;
revoke all on public.govapps_api_audit from anon, authenticated;
grant all on public.govapps_api_apps to service_role;
grant all on public.govapps_api_credentials to service_role;
grant all on public.govapps_api_audit to service_role;
