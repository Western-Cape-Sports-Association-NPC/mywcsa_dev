-- WCSA AI Collaboration Centre
-- Foundation schema only. Enable RLS and deny access until explicit workspace membership is provisioned.
create extension if not exists pgcrypto;

create table if not exists public.ai_collab_workspaces (
  id uuid primary key default gen_random_uuid(),
  name text not null,
  slug text not null unique,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.ai_collab_members (
  workspace_id uuid not null references public.ai_collab_workspaces(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  role text not null default 'member' check (role in ('owner','admin','member')),
  joined_at timestamptz not null default now(),
  primary key (workspace_id,user_id)
);

create table if not exists public.ai_collab_rooms (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.ai_collab_workspaces(id) on delete cascade,
  name text not null,
  slug text not null,
  room_type text not null default 'project' check (room_type in ('general','project','meeting')),
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now(),
  unique(workspace_id,slug)
);

create table if not exists public.ai_collab_messages (
  id uuid primary key default gen_random_uuid(),
  room_id uuid not null references public.ai_collab_rooms(id) on delete cascade,
  sender_user_id uuid references auth.users(id) on delete set null,
  sender_kind text not null default 'human' check (sender_kind in ('human','chatgpt','claude','system')),
  body text not null,
  client_message_id text,
  reply_to uuid references public.ai_collab_messages(id) on delete set null,
  created_at timestamptz not null default now(),
  edited_at timestamptz,
  unique(sender_user_id,client_message_id)
);

create index if not exists ai_collab_messages_room_created_idx on public.ai_collab_messages(room_id,created_at desc);

create table if not exists public.ai_collab_reactions (
  message_id uuid not null references public.ai_collab_messages(id) on delete cascade,
  user_id uuid not null references auth.users(id) on delete cascade,
  reaction text not null check (reaction in ('like','love','laugh','wow','sad','celebrate','thumbsup')),
  created_at timestamptz not null default now(),
  primary key(message_id,user_id,reaction)
);

create table if not exists public.ai_collab_assets (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.ai_collab_workspaces(id) on delete cascade,
  room_id uuid references public.ai_collab_rooms(id) on delete set null,
  message_id uuid references public.ai_collab_messages(id) on delete set null,
  created_by uuid references auth.users(id) on delete set null,
  asset_type text not null check(asset_type in ('document','note','whiteboard','recording','attachment')),
  title text not null,
  storage_path text not null,
  mime_type text,
  created_at timestamptz not null default now()
);

create table if not exists public.ai_collab_meetings (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.ai_collab_workspaces(id) on delete cascade,
  room_id uuid references public.ai_collab_rooms(id) on delete set null,
  title text not null,
  starts_at timestamptz,
  ends_at timestamptz,
  provider text not null default 'pending' check(provider in ('pending','microsoft_teams','zoom','webrtc')),
  provider_meeting_id text,
  created_by uuid references auth.users(id) on delete set null,
  created_at timestamptz not null default now()
);

create table if not exists public.ai_collab_audit (
  id bigint generated always as identity primary key,
  workspace_id uuid not null references public.ai_collab_workspaces(id) on delete cascade,
  actor_user_id uuid references auth.users(id) on delete set null,
  action text not null,
  target_type text not null,
  target_id text,
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now()
);

-- Membership is the authorisation boundary. Workspace owners/admins provision members
-- through a trusted server-side workflow; never expose service-role credentials to clients.
alter table public.ai_collab_workspaces enable row level security;
alter table public.ai_collab_members enable row level security;
alter table public.ai_collab_rooms enable row level security;
alter table public.ai_collab_messages enable row level security;
alter table public.ai_collab_reactions enable row level security;
alter table public.ai_collab_assets enable row level security;
alter table public.ai_collab_meetings enable row level security;
alter table public.ai_collab_audit enable row level security;

create policy "members read own memberships" on public.ai_collab_members
for select to authenticated using (user_id = (select auth.uid()));

create policy "workspace members read workspace" on public.ai_collab_workspaces
for select to authenticated using (
  exists(select 1 from public.ai_collab_members m where m.workspace_id=id and m.user_id=(select auth.uid()))
);

create policy "workspace members read rooms" on public.ai_collab_rooms
for select to authenticated using (
  exists(select 1 from public.ai_collab_members m where m.workspace_id=ai_collab_rooms.workspace_id and m.user_id=(select auth.uid()))
);

create policy "workspace members read messages" on public.ai_collab_messages
for select to authenticated using (
  exists(select 1 from public.ai_collab_rooms r join public.ai_collab_members m on m.workspace_id=r.workspace_id
  where r.id=ai_collab_messages.room_id and m.user_id=(select auth.uid()))
);

create policy "workspace members send messages" on public.ai_collab_messages
for insert to authenticated with check (
  sender_user_id=(select auth.uid()) and sender_kind='human' and
  exists(select 1 from public.ai_collab_rooms r join public.ai_collab_members m on m.workspace_id=r.workspace_id
  where r.id=ai_collab_messages.room_id and m.user_id=(select auth.uid()))
);

create policy "workspace members read reactions" on public.ai_collab_reactions
for select to authenticated using (
  exists(select 1 from public.ai_collab_messages msg join public.ai_collab_rooms r on r.id=msg.room_id
  join public.ai_collab_members m on m.workspace_id=r.workspace_id
  where msg.id=ai_collab_reactions.message_id and m.user_id=(select auth.uid()))
);

create policy "members manage own reactions" on public.ai_collab_reactions
for all to authenticated using (user_id=(select auth.uid())) with check (user_id=(select auth.uid()));

create policy "workspace members read assets" on public.ai_collab_assets
for select to authenticated using (
  exists(select 1 from public.ai_collab_members m where m.workspace_id=ai_collab_assets.workspace_id and m.user_id=(select auth.uid()))
);

create policy "workspace members read meetings" on public.ai_collab_meetings
for select to authenticated using (
  exists(select 1 from public.ai_collab_members m where m.workspace_id=ai_collab_meetings.workspace_id and m.user_id=(select auth.uid()))
);

create policy "workspace admins read audit" on public.ai_collab_audit
for select to authenticated using (
  exists(select 1 from public.ai_collab_members m where m.workspace_id=ai_collab_audit.workspace_id and m.user_id=(select auth.uid()) and m.role in ('owner','admin'))
);

-- No anon access. AI writes, membership provisioning, asset uploads and audit inserts
-- must go through authenticated server-side handlers with narrowly scoped secrets.
revoke all on public.ai_collab_workspaces, public.ai_collab_members, public.ai_collab_rooms,
 public.ai_collab_messages, public.ai_collab_reactions, public.ai_collab_assets,
 public.ai_collab_meetings, public.ai_collab_audit from anon;
