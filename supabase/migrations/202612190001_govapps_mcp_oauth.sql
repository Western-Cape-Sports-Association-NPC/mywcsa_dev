create table if not exists public.govapps_mcp_oauth_clients (
  client_id text primary key,
  redirect_uris text[] not null,
  client_name text,
  created_at timestamptz not null default now()
);
create table if not exists public.govapps_mcp_authorization_codes (
  code_hash text primary key,
  client_id text not null references public.govapps_mcp_oauth_clients(client_id) on delete cascade,
  redirect_uri text not null,
  email text not null,
  code_challenge text not null,
  code_challenge_method text not null check (code_challenge_method = 'S256'),
  scope text not null,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
create table if not exists public.govapps_mcp_tokens (
  token_hash text primary key,
  token_type text not null check (token_type in ('access','refresh')),
  client_id text not null references public.govapps_mcp_oauth_clients(client_id) on delete cascade,
  email text not null,
  scope text not null,
  expires_at timestamptz not null,
  created_at timestamptz not null default now()
);
alter table public.govapps_mcp_oauth_clients enable row level security;
alter table public.govapps_mcp_authorization_codes enable row level security;
alter table public.govapps_mcp_tokens enable row level security;
revoke all on public.govapps_mcp_oauth_clients, public.govapps_mcp_authorization_codes, public.govapps_mcp_tokens from public, anon, authenticated;
grant all on public.govapps_mcp_oauth_clients, public.govapps_mcp_authorization_codes, public.govapps_mcp_tokens to service_role;

create or replace function public.govapps_mcp_consume_code(p_code_hash text, p_client_id text, p_redirect_uri text)
returns table(email text, scope text, code_challenge text)
language plpgsql
security definer
set search_path = ''
as $$
begin
  return query
  delete from public.govapps_mcp_authorization_codes c
  where c.code_hash = p_code_hash
    and c.client_id = p_client_id
    and c.redirect_uri = p_redirect_uri
    and c.expires_at > now()
  returning c.email, c.scope, c.code_challenge;
end;
$$;
revoke all on function public.govapps_mcp_consume_code(text,text,text) from public, anon, authenticated;
grant execute on function public.govapps_mcp_consume_code(text,text,text) to service_role;

create or replace function public.govapps_mcp_consume_refresh(p_token_hash text, p_client_id text)
returns table(email text, scope text)
language plpgsql
security definer
set search_path = ''
as $$
begin
  return query
  delete from public.govapps_mcp_tokens t
  where t.token_hash = p_token_hash
    and t.token_type = 'refresh'
    and t.client_id = p_client_id
    and t.expires_at > now()
  returning t.email, t.scope;
end;
$$;
revoke all on function public.govapps_mcp_consume_refresh(text,text) from public, anon, authenticated;
grant execute on function public.govapps_mcp_consume_refresh(text,text) to service_role;
