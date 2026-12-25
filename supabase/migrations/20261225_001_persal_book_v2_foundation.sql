-- WCSA PERSAL Book v2.0 — additive database foundation.
-- Existing employee records are preserved. Legacy employees receive a new-format persal_no
-- only on a future insert; this migration does not rewrite the 193 existing employee rows.
-- Do not apply to production payroll until the PERSAL Administrator signs off.
begin;

create sequence if not exists public.persal_seq start with 1 increment by 1 minvalue 1 maxvalue 9999 no cycle;
revoke all on sequence public.persal_seq from public, anon, authenticated;
grant usage, select on sequence public.persal_seq to service_role;

create or replace function public.persal_luhn_check_digit(p_base text)
returns integer
language plpgsql immutable strict set search_path=''
as $fn$
declare
  i integer;
  d integer;
  total integer := 0;
  double_digit boolean := true;
begin
  for i in reverse length(p_base)..1 loop
    d := substr(p_base,i,1)::integer;
    if double_digit then
      d := d * 2;
      if d > 9 then d := d - 9; end if;
    end if;
    total := total + d;
    double_digit := not double_digit;
  end loop;
  return (10 - (total % 10)) % 10;
end
$fn$;
revoke all on function public.persal_luhn_check_digit(text) from public, anon, authenticated;
grant execute on function public.persal_luhn_check_digit(text) to service_role;

create or replace function public.persal_next_number()
returns char(8)
language plpgsql volatile set search_path=''
as $fn$
declare
  v_base text;
begin
  v_base := '5' || to_char(coalesce(p_appointment_date,current_date),'YY') || lpad(nextval('public.persal_seq')::text,4,'0');
  return (v_base || public.persal_luhn_check_digit(v_base)::text)::char(8);
end
$fn$;
revoke all on function public.persal_next_number() from public, anon, authenticated;
grant execute on function public.persal_next_number() to service_role;

-- Extend the existing employee table without rewriting or deleting any current records.
alter table public.persal_employees
  add column if not exists persal_no char(8),
  add column if not exists title text,
  add column if not exists initials text,
  add column if not exists id_number_enc bytea,
  add column if not exists id_last4 char(4),
  add column if not exists passport_no_enc bytea,
  add column if not exists date_of_birth date,
  add column if not exists gender text,
  add column if not exists race text,
  add column if not exists disability boolean,
  add column if not exists citizenship text,
  add column if not exists home_language text,
  add column if not exists email text,
  add column if not exists cell_e164 text,
  add column if not exists address jsonb,
  add column if not exists social_services_uid text,\n  add column if not exists is_test boolean not null default false;

alter table public.persal_employees
  drop constraint if exists persal_employees_persal_no_format_check;
alter table public.persal_employees
  add constraint persal_employees_persal_no_format_check
  check (persal_no is null or persal_no ~ '^5[0-9]{7}$');
create unique index if not exists persal_employees_persal_no_uq
  on public.persal_employees(persal_no) where persal_no is not null;
create unique index if not exists persal_employees_active_email_uq
  on public.persal_employees(lower(email))
  where email is not null and employment_status='active';
create index if not exists persal_employees_persal_number_idx
  on public.persal_employees(persal_number);

alter table public.persal_employees drop constraint if exists persal_employees_email_format_check;
alter table public.persal_employees add constraint persal_employees_email_format_check
  check (email is null or (email=lower(btrim(email)) and email ~ '^[^ @]+@[^ @]+[.][^ @]+
returns trigger language plpgsql set search_path=''
as $fn$
begin
  if new.persal_no is null then
    new.persal_no := public.persal_next_number(coalesce(new.start_date,current_date));
  end if;
  return new;
end
$fn$;
drop trigger if exists trg_persal_assign_number on public.persal_employees;
create trigger trg_persal_assign_number
before insert on public.persal_employees
for each row execute function public.persal_assign_number();
revoke all on function public.persal_assign_number() from public, anon, authenticated;

create table if not exists public.persal_units (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  initiative text not null check (initiative in ('WCSA','IKM','WCDA','WCOB','WCSSA')),
  parent_id uuid references public.persal_units(id) on delete restrict,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);

create table if not exists public.persal_salary_levels (
  id uuid primary key default gen_random_uuid(),
  level integer not null check (level between 1 and 16),
  notch integer not null check (notch > 0),
  annual_cents bigint not null check (annual_cents >= 0),
  effective_from date not null,
  effective_to date,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (effective_to is null or effective_to >= effective_from),
  unique(level,notch,effective_from)
);

create table if not exists public.persal_posts (
  id uuid primary key default gen_random_uuid(),
  post_no text not null unique check (post_no ~ '^POST-[0-9]{5}$'),
  title text not null,
  unit_id uuid not null references public.persal_units(id) on delete restrict,
  level integer not null check (level between 1 and 16),
  funded boolean not null default false,
  status text not null default 'vacant' check (status in ('vacant','filled','frozen','abolished')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);
create index if not exists persal_posts_unit_status_idx on public.persal_posts(unit_id,status);

create table if not exists public.persal_appointments (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  post_id uuid not null references public.persal_posts(id) on delete restrict,
  appointment_type text not null check (appointment_type in ('permanent','fixed_term','contract','intern')),
  staff_category text not null check (staff_category in ('WCG_SECONDED','WCSA_APPOINTED')),
  start_date date not null,
  end_date date,
  level integer not null check (level between 1 and 16),
  notch integer not null check (notch > 0),
  status text not null default 'captured' check (status in ('draft','captured','pending_approval','approved','rejected','terminated','cancelled')),
  approved_by uuid references public.persal_access_register(id) on delete restrict,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (end_date is null or end_date >= start_date)
);
create index if not exists persal_appointments_employee_idx on public.persal_appointments(employee_id,status);

create table if not exists public.persal_bank_accounts (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  bank_name text not null,
  branch_code char(6) not null check (branch_code ~ '^[0-9]{6}$'),
  account_no_enc bytea not null,
  account_last4 char(4) not null check (account_last4 ~ '^[0-9]{4}$'),
  account_type text not null,
  verified boolean not null default false,
  effective_from date not null,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);
create index if not exists persal_bank_accounts_employee_idx on public.persal_bank_accounts(employee_id,effective_from desc);

create table if not exists public.persal_pay_items (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[0-9]{4}$'),
  name text not null,
  kind text not null check (kind in ('earning','deduction','employer_contribution')),
  taxable boolean not null default false,
  uif_applicable boolean not null default false,
  formula text,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);

create table if not exists public.persal_employee_pay_items (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  pay_item_id uuid not null references public.persal_pay_items(id) on delete restrict,
  amount_cents bigint not null check (amount_cents >= 0),
  start_date date not null,
  end_date date,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (end_date is null or end_date >= start_date)
);
create index if not exists persal_employee_pay_items_employee_idx on public.persal_employee_pay_items(employee_id,start_date);

create table if not exists public.persal_leave_types (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  days_per_cycle numeric,
  cycle_months integer,
  paid boolean not null default true,
  needs_document boolean not null default false,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (days_per_cycle is null or days_per_cycle >= 0),
  check (cycle_months is null or cycle_months > 0)
);
-- Leave entitlements are intentionally not seeded: HR must confirm BCEA and WCSA policy values.

create table if not exists public.persal_leave_applications (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  leave_type_id uuid not null references public.persal_leave_types(id) on delete restrict,
  from_date date not null,
  to_date date not null,
  working_days numeric not null check (working_days >= 0),
  reason text not null,
  document_path text,
  status text not null default 'captured' check (status in ('captured','pending_approval','approved','rejected','cancelled')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (to_date >= from_date)
);
create index if not exists persal_leave_applications_employee_idx on public.persal_leave_applications(employee_id,status);

create table if not exists public.persal_leave_balances (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  leave_type_id uuid not null references public.persal_leave_types(id) on delete restrict,
  cycle_start date not null,
  cycle_end date not null,
  entitled numeric not null default 0,
  taken numeric not null default 0,
  balance numeric not null default 0,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (cycle_end >= cycle_start),
  check (entitled >= 0 and taken >= 0)
);
create index if not exists persal_leave_balances_employee_idx on public.persal_leave_balances(employee_id,cycle_start);

create table if not exists public.persal_claims (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  claim_type text not null,
  period char(6) not null check (period ~ '^[0-9]{6}$'),
  amount_cents bigint not null check (amount_cents > 0),
  proof_path text not null,
  status text not null default 'captured' check (status in ('captured','pending_approval','approved','rejected','paid','cancelled')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);
create index if not exists persal_claims_period_status_idx on public.persal_claims(period,status);

create table if not exists public.persal_payroll_runs (
  id uuid primary key default gen_random_uuid(),
  run_no text not null unique check (run_no ~ '^PR-[0-9]{6}-[0-9]{2}$'),
  period char(6) not null check (period ~ '^[0-9]{6}$'),
  pay_date date not null,
  cut_off_date date not null,
  status text not null default 'open' check (status in ('open','calculated','approved','released','closed')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (pay_date >= cut_off_date)
);
create index if not exists persal_payroll_runs_period_idx on public.persal_payroll_runs(period,status);

create table if not exists public.persal_payslips (
  id uuid primary key default gen_random_uuid(),
  payslip_no text not null unique,
  run_id uuid not null references public.persal_payroll_runs(id) on delete restrict,
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  gross_cents bigint not null check (gross_cents >= 0),
  deductions_cents bigint not null check (deductions_cents >= 0),
  net_cents bigint not null check (net_cents >= 0),
  lines jsonb not null default '[]'::jsonb,
  pdf_path text,
  status text not null default 'draft' check (status in ('draft','final','reversed')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  unique(run_id,employee_id)
);
create index if not exists persal_payslips_employee_idx on public.persal_payslips(employee_id,run_id);

create table if not exists public.persal_approvals (
  id uuid primary key default gen_random_uuid(),
  approval_no text not null unique check (approval_no ~ '^AP-[0-9]{8}$'),
  entity text not null,
  entity_id uuid not null,
  action text not null,
  requested_by uuid not null references public.persal_access_register(id) on delete restrict,
  decided_by uuid references public.persal_access_register(id) on delete restrict,
  decision text not null default 'pending' check (decision in ('pending','approved','rejected','returned')),
  reason text,
  decided_at timestamptz,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (decided_by is null or decided_by <> requested_by),
  check ((decision='pending' and decided_by is null and decided_at is null) or (decision<>'pending' and decided_by is not null and decided_at is not null))
);
create index if not exists persal_approvals_decision_idx on public.persal_approvals(decision,created_at);

create table if not exists public.persal_settings (
  id uuid primary key default gen_random_uuid(),
  key text not null,
  value jsonb not null,
  effective_from date not null,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  unique(key,effective_from)
);

create table if not exists public.persal_user_roles (
  id uuid primary key default gen_random_uuid(),
  access_id uuid not null references public.persal_access_register(id) on delete restrict,
  role text not null check (role in ('employee','capturer','supervisor','hr_approver','finance_approver','persal_admin','auditor','director')),
  unit_id uuid references public.persal_units(id) on delete restrict,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  unique(access_id,role,unit_id)
);

create table if not exists public.persal_audit_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  actor uuid references public.persal_access_register(id) on delete restrict,
  role text,
  table_name text not null,
  row_id text,
  action text not null check (action in ('INSERT','UPDATE','DELETE')),
  before jsonb,
  after jsonb,
  ip inet
);

create or replace function public.persal_has_role(p_role text)
returns boolean language plpgsql stable set search_path=''
as $fn$
declare v_access_id uuid;
begin
  v_access_id := nullif(current_setting('app.persal_access_id',true),'')::uuid;
  if v_access_id is null then return false; end if;
  return exists(
    select 1 from public.persal_user_roles r
    where r.access_id=v_access_id and r.role=p_role and r.active
  );
end
$fn$;
revoke all on function public.persal_has_role(text) from public, anon, authenticated;
grant execute on function public.persal_has_role(text) to service_role;

create or replace function public.persal_audit_row()
returns trigger language plpgsql security definer set search_path=''
as $fn$
declare
  v_before jsonb;
  v_after jsonb;
  v_actor_text text;
  v_actor uuid;
  v_row_id text;
  v_role text;
begin
  if tg_op='DELETE' then
    v_before := to_jsonb(old);
    v_after := null;
  elsif tg_op='UPDATE' then
    v_before := to_jsonb(old);
    v_after := to_jsonb(new);
  else
    v_before := null;
    v_after := to_jsonb(new);
  end if;
  v_actor_text := coalesce(
    nullif(current_setting('app.persal_actor_id',true),''),
    v_after->>'updated_by',v_after->>'created_by',
    v_before->>'updated_by',v_before->>'created_by'
  );
  if v_actor_text ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    v_actor := v_actor_text::uuid;
  end if;
  v_role := coalesce(nullif(current_setting('app.persal_role',true),''),'system');
  v_row_id := coalesce(v_after->>'id',v_before->>'id',v_after->>'persal_no',v_before->>'persal_no',v_after->>'persal_number',v_before->>'persal_number');
  -- Never copy encrypted identity or bank payloads into the audit ledger.
  if v_before is not null then v_before := v_before - array['id_number_enc','passport_no_enc','account_no_enc']; end if;
  if v_after is not null then v_after := v_after - array['id_number_enc','passport_no_enc','account_no_enc']; end if;
  insert into public.persal_audit_log(actor,role,table_name,row_id,action,before,after,ip)
  values(v_actor,v_role,tg_table_name,v_row_id,tg_op,v_before,v_after,null);
  if tg_op='DELETE' then return old; end if;
  return new;
end
$fn$;
revoke all on function public.persal_audit_row() from public, anon, authenticated;

create or replace function public.persal_audit_log_immutable()
returns trigger language plpgsql set search_path=''
as $fn$
begin
  raise exception 'PERSAL audit log is append-only';
end
$fn$;
drop trigger if exists trg_persal_audit_log_immutable on public.persal_audit_log;
create trigger trg_persal_audit_log_immutable
before update or delete on public.persal_audit_log
for each row execute function public.persal_audit_log_immutable();
revoke all on function public.persal_audit_log_immutable() from public, anon, authenticated;

create or replace function public.persal_prevent_delete()
returns trigger language plpgsql set search_path=''
as $fn$
begin
  raise exception 'PERSAL records cannot be deleted; use a status change or reversal';
end
$fn$;
revoke all on function public.persal_prevent_delete() from public, anon, authenticated;
drop trigger if exists trg_persal_employee_no_delete on public.persal_employees;
create trigger trg_persal_employee_no_delete before delete on public.persal_employees
for each row execute function public.persal_prevent_delete();
drop trigger if exists trg_persal_payroll_run_no_delete on public.persal_payroll_runs;
create trigger trg_persal_payroll_run_no_delete before delete on public.persal_payroll_runs
for each row execute function public.persal_prevent_delete();
drop trigger if exists trg_persal_payslip_no_delete on public.persal_payslips;
create trigger trg_persal_payslip_no_delete before delete on public.persal_payslips
for each row execute function public.persal_prevent_delete();

-- Audit every PERSAL table, including the existing secure-workspace records.
do $audit$
declare t record;
begin
  for t in
    select tablename from pg_tables
    where schemaname='public' and tablename like 'persal_%'
      and tablename <> 'persal_audit_log'
  loop
    execute format('drop trigger if exists trg_persal_audit_row on public.%I',t.tablename);
    execute format('create trigger trg_persal_audit_row after insert or update or delete on public.%I for each row execute function public.persal_audit_row()',t.tablename);
  end loop;
end
$audit$;

-- RLS is enabled before any PERSAL v2 seed data is introduced.
do $secure$
declare t record;
begin
  for t in
    select tablename from pg_tables
    where schemaname='public' and tablename like 'persal_%'
  loop
    execute format('alter table public.%I enable row level security',t.tablename);
    execute format('revoke all on table public.%I from public, anon, authenticated',t.tablename);
    if t.tablename='persal_audit_log' then
      execute format('grant select, insert on table public.%I to service_role',t.tablename);
    else
      execute format('grant select, insert, update, delete on table public.%I to service_role',t.tablename);
    end if;
  end loop;
end
$secure$;

-- The case engine now recognises the dedicated Payroll module.
alter table public.persal_cases drop constraint if exists persal_cases_module_check;
alter table public.persal_cases add constraint persal_cases_module_check
check (module in ('utilities','human-resource-planning','personnel-administration','salary-administration','supporting-sub-systems','management-information','back-office','payroll'));

create or replace function public.persal_case_create(
 p_actor uuid,p_module text,p_tab text,p_workspace text,p_title text,p_fields jsonb default '{}'::jsonb
) returns uuid language plpgsql security definer set search_path='' as $fn$
declare cid uuid; ref text;
begin
 perform set_config('app.persal_actor_id',p_actor::text,true);
 perform set_config('app.persal_role','capturer',true);
 if not exists(select 1 from public.persal_access_register a join public.persal_workspace_memberships m on m.access_id=a.id
               where a.id=p_actor and a.enabled and a.verified_at is not null and a.entra_subject is not null
                 and m.workspace=p_workspace and m.enabled)
 then raise exception 'PERSAL access denied' using errcode='42501'; end if;
 if p_module not in ('utilities','human-resource-planning','personnel-administration','salary-administration','supporting-sub-systems','management-information','back-office','payroll')
 or length(trim(coalesce(p_title,'')))<3 or length(p_title)>160 or jsonb_typeof(p_fields)<>'object'
 then raise exception 'Invalid case data' using errcode='22023'; end if;
 cid=gen_random_uuid();
 ref='WCSP-'||to_char(current_date,'YYMMDD')||'-'||upper(substr(replace(cid::text,'-',''),1,9));
 insert into public.persal_cases(id,reference,module,tab,workspace,title,fields,created_by)
 values(cid,ref,p_module,p_tab,p_workspace,trim(p_title),p_fields,p_actor);
 insert into public.persal_audit_events(actor_access_id,event_type,entity_type,entity_id,detail)
 values(p_actor,'case.created','persal_case',cid::text,jsonb_build_object('module',p_module,'tab',p_tab,'workspace',p_workspace));
 return cid;
end
$fn$;

create or replace function public.persal_case_transition(
 p_actor uuid,p_case uuid,p_action text,p_note text default null
) returns text language plpgsql security definer set search_path='' as $fn$
declare rec public.persal_cases%rowtype; new_state text; reviewer uuid; emp_id uuid; v_post_id uuid; v_level integer; v_unit_name text; v_post_title text; v_notch integer;
begin
 perform set_config('app.persal_actor_id',p_actor::text,true);
 perform set_config('app.persal_role','approver',true);
 select * into rec from public.persal_cases where id=p_case for update;
 if not found then raise exception 'Case unavailable' using errcode='P0002'; end if;
 if not exists(select 1 from public.persal_access_register a join public.persal_workspace_memberships w on w.access_id=a.id
               where a.id=p_actor and a.enabled and a.verified_at is not null and a.entra_subject is not null
                 and w.workspace=rec.workspace and w.enabled)
 then raise exception 'No authorisation for this workspace' using errcode='42501'; end if;
 if p_action='submit' then
   if p_actor<>rec.created_by or rec.status not in ('draft','returned')
   then raise exception 'Only the author may submit their draft' using errcode='42501'; end if;
   new_state='submitted';
 elsif p_action in ('approve','reject','return') then
   if rec.status<>'submitted' or rec.created_by=p_actor
   then raise exception 'Independent reviewer required' using errcode='42501'; end if;
   if p_action in ('reject','return') and length(trim(coalesce(p_note,'')))<3
   then raise exception 'Reason required' using errcode='22023'; end if;
   new_state=case p_action when 'approve' then 'approved' when 'reject' then 'rejected' else 'returned' end;
 else raise exception 'Unknown transition' using errcode='22023'; end if;
 update public.persal_cases set status=new_state,
   submitted_at=case when p_action='submit' then now() else submitted_at end,
   decided_at=case when p_action in ('approve','reject','return') then now() else null end,
   decided_by=case when p_action in ('approve','reject','return') then p_actor else null end,
   decision_note=case when p_action in ('approve','reject','return') then left(coalesce(p_note,''),2000) else null end,
   updated_at=now() where id=p_case;
 if p_action='submit' then
  select a.id into reviewer from public.persal_access_register a
   join public.persal_workspace_memberships w on w.access_id=a.id
   where a.enabled and a.verified_at is not null and a.entra_subject is not null
     and w.enabled and w.workspace=rec.workspace and a.id<>p_actor
   order by a.verified_at limit 1;
  insert into public.persal_work_items(reference,title,workspace,type,status,priority,assigned_access_id)
  values('REV-'||substr(replace(p_case::text,'-',''),1,24),rec.title,rec.workspace,'approval','pending','normal',reviewer)
  on conflict(reference) do update set status='pending',assigned_access_id=excluded.assigned_access_id;
 else
  update public.persal_work_items set status=case when p_action='approve' then 'approved' when p_action='reject' then 'rejected' else 'returned' end,
    updated_at=now() where reference='REV-'||substr(replace(p_case::text,'-',''),1,24);
 end if;
 if new_state='approved' and rec.module='personnel-administration' and rec.tab in ('Appointments','Appoint employee') then
  if (rec.fields->>'first_name') is null or (rec.fields->>'last_name') is null
  then raise exception 'Approved appointment requires first and last name' using errcode='22023'; end if;
  if rec.tab='Appoint employee' then
    if coalesce(rec.fields->>'post_no','')='' or coalesce(rec.fields->>'staff_category','') not in ('WCG_SECONDED','WCSA_APPOINTED')
       or coalesce(rec.fields->>'appointment_type','') not in ('Permanent','Fixed term','Contract','Intern')
    then raise exception 'Appointment requires an approved post, appointment type and employment category' using errcode='22023'; end if;
    select p.id,p.level,u.name,p.title into v_post_id,v_level,v_unit_name,v_post_title from public.persal_posts p
      join public.persal_units u on u.id=p.unit_id
      where p.post_no=rec.fields->>'post_no' and p.status='vacant' and p.funded=true for update of p;
    if v_post_id is null then raise exception 'Funded vacant post not found' using errcode='22023'; end if;
    v_notch := coalesce(nullif(rec.fields->>'notch','')::integer,1);
    if not exists(select 1 from public.persal_salary_levels sl where sl.level=v_level and sl.notch=v_notch
      and sl.effective_from <= (rec.fields->>'start_date')::date and (sl.effective_to is null or sl.effective_to >= (rec.fields->>'start_date')::date))
    then raise exception 'Effective salary level and notch are not configured' using errcode='22023'; end if;
  end if;
  insert into public.persal_employees(persal_number,first_name,last_name,division,post_title,employment_status,start_date,approved_at,approved_by,email,cell_e164)
  values((50000000+nextval('public.persal_employee_number_seq'))::text,
    left(rec.fields->>'first_name',100),left(rec.fields->>'last_name',100),
    left(coalesce(v_unit_name,rec.fields->>'division'),120),left(coalesce(v_post_title,rec.fields->>'post_title',rec.fields->>'post_no'),120),'pending_start',
    nullif(rec.fields->>'start_date','')::date,now(),p_actor,nullif(lower(rec.fields->>'email'),''),nullif(rec.fields->>'cell_e164','')) returning id into emp_id;
  if rec.tab='Appoint employee' then
    insert into public.persal_appointments(employee_id,post_id,appointment_type,staff_category,start_date,end_date,level,notch,status,approved_by,approved_at,created_by,updated_by)
    values(emp_id,v_post_id,lower(replace(rec.fields->>'appointment_type',' ','_')),rec.fields->>'staff_category',
      (rec.fields->>'start_date')::date,nullif(rec.fields->>'end_date','')::date,
      v_level,v_notch,'approved',p_actor,now(),p_actor,p_actor);
    update public.persal_posts set status='filled',updated_at=now(),updated_by=p_actor where id=v_post_id;
  end if;
  update public.persal_cases set fields=jsonb_set(fields,'{employee_id}',to_jsonb(emp_id::text),true) where id=p_case;
 end if;
 if new_state='approved' then
   insert into public.persal_event_outbox(event_type,aggregate_id,payload)
   values('persal.case.approved',p_case,jsonb_build_object('case_id',p_case,'module',rec.module,'tab',rec.tab));
 end if;
 insert into public.persal_audit_events(actor_access_id,event_type,entity_type,entity_id,detail)
 values(p_actor,'case.'||p_action,'persal_case',p_case::text,jsonb_build_object('workspace',rec.workspace,'result',new_state));
 return new_state;
end
$fn$;

revoke all on function public.persal_case_create(uuid,text,text,text,text,jsonb) from public,anon,authenticated;
revoke all on function public.persal_case_transition(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.persal_case_create(uuid,text,text,text,text,jsonb) to service_role;
grant execute on function public.persal_case_transition(uuid,uuid,text,text) to service_role;

-- The existing case-update path also sets the actor context so the immutable audit trigger
-- records the actual PERSAL official rather than a generic server identity.
create or replace function public.persal_case_update(
 p_actor uuid,p_case uuid,p_title text,p_fields jsonb
) returns text language plpgsql security definer set search_path='' as $fn$
declare rec public.persal_cases%rowtype;
begin
 perform set_config('app.persal_actor_id',p_actor::text,true);
 perform set_config('app.persal_role','capturer',true);
 select * into rec from public.persal_cases where id=p_case for update;
 if not found or rec.created_by<>p_actor or rec.status not in ('draft','returned')
 or not exists(select 1 from public.persal_access_register a where a.id=p_actor and a.enabled and a.verified_at is not null)
 then raise exception 'Cannot edit this case' using errcode='42501'; end if;
 if length(trim(coalesce(p_title,'')))<3 or length(p_title)>160 or jsonb_typeof(p_fields)<>'object'
 then raise exception 'Invalid case data' using errcode='22023'; end if;
 update public.persal_cases set title=trim(p_title),fields=p_fields,updated_at=now() where id=p_case;
 insert into public.persal_audit_events(actor_access_id,event_type,entity_type,entity_id)
 values(p_actor,'case.updated','persal_case',p_case::text);
 return 'saved';
end
$fn$;
revoke all on function public.persal_case_update(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.persal_case_update(uuid,uuid,text,jsonb) to service_role;

-- Private evidence and payslip storage; never publish PERSAL documents.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values
 ('persal-documents','persal-documents',false,5242880,array['application/pdf','image/jpeg','image/png']),
 ('persal-payslips','persal-payslips',false,5242880,array['application/pdf'])
on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

commit;
));
alter table public.persal_employees drop constraint if exists persal_employees_cell_e164_check;
alter table public.persal_employees add constraint persal_employees_cell_e164_check
  check (cell_e164 is null or cell_e164 ~ '^\\+[1-9][0-9]{7,14}
returns trigger language plpgsql set search_path=''
as $fn$
begin
  if new.persal_no is null then
    new.persal_no := public.persal_next_number(coalesce(new.start_date,current_date));
  end if;
  return new;
end
$fn$;
drop trigger if exists trg_persal_assign_number on public.persal_employees;
create trigger trg_persal_assign_number
before insert on public.persal_employees
for each row execute function public.persal_assign_number();
revoke all on function public.persal_assign_number() from public, anon, authenticated;

create table if not exists public.persal_units (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  initiative text not null check (initiative in ('WCSA','IKM','WCDA','WCOB','WCSSA')),
  parent_id uuid references public.persal_units(id) on delete restrict,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);

create table if not exists public.persal_salary_levels (
  id uuid primary key default gen_random_uuid(),
  level integer not null check (level between 1 and 16),
  notch integer not null check (notch > 0),
  annual_cents bigint not null check (annual_cents >= 0),
  effective_from date not null,
  effective_to date,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (effective_to is null or effective_to >= effective_from),
  unique(level,notch,effective_from)
);

create table if not exists public.persal_posts (
  id uuid primary key default gen_random_uuid(),
  post_no text not null unique check (post_no ~ '^POST-[0-9]{5}$'),
  title text not null,
  unit_id uuid not null references public.persal_units(id) on delete restrict,
  level integer not null check (level between 1 and 16),
  funded boolean not null default false,
  status text not null default 'vacant' check (status in ('vacant','filled','frozen','abolished')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);
create index if not exists persal_posts_unit_status_idx on public.persal_posts(unit_id,status);

create table if not exists public.persal_appointments (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  post_id uuid not null references public.persal_posts(id) on delete restrict,
  appointment_type text not null check (appointment_type in ('permanent','fixed_term','contract','intern')),
  staff_category text not null check (staff_category in ('WCG_SECONDED','WCSA_APPOINTED')),
  start_date date not null,
  end_date date,
  level integer not null check (level between 1 and 16),
  notch integer not null check (notch > 0),
  status text not null default 'captured' check (status in ('draft','captured','pending_approval','approved','rejected','terminated','cancelled')),
  approved_by uuid references public.persal_access_register(id) on delete restrict,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (end_date is null or end_date >= start_date)
);
create index if not exists persal_appointments_employee_idx on public.persal_appointments(employee_id,status);

create table if not exists public.persal_bank_accounts (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  bank_name text not null,
  branch_code char(6) not null check (branch_code ~ '^[0-9]{6}$'),
  account_no_enc bytea not null,
  account_last4 char(4) not null check (account_last4 ~ '^[0-9]{4}$'),
  account_type text not null,
  verified boolean not null default false,
  effective_from date not null,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);
create index if not exists persal_bank_accounts_employee_idx on public.persal_bank_accounts(employee_id,effective_from desc);

create table if not exists public.persal_pay_items (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[0-9]{4}$'),
  name text not null,
  kind text not null check (kind in ('earning','deduction','employer_contribution')),
  taxable boolean not null default false,
  uif_applicable boolean not null default false,
  formula text,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);

create table if not exists public.persal_employee_pay_items (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  pay_item_id uuid not null references public.persal_pay_items(id) on delete restrict,
  amount_cents bigint not null check (amount_cents >= 0),
  start_date date not null,
  end_date date,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (end_date is null or end_date >= start_date)
);
create index if not exists persal_employee_pay_items_employee_idx on public.persal_employee_pay_items(employee_id,start_date);

create table if not exists public.persal_leave_types (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  days_per_cycle numeric,
  cycle_months integer,
  paid boolean not null default true,
  needs_document boolean not null default false,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (days_per_cycle is null or days_per_cycle >= 0),
  check (cycle_months is null or cycle_months > 0)
);
-- Leave entitlements are intentionally not seeded: HR must confirm BCEA and WCSA policy values.

create table if not exists public.persal_leave_applications (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  leave_type_id uuid not null references public.persal_leave_types(id) on delete restrict,
  from_date date not null,
  to_date date not null,
  working_days numeric not null check (working_days >= 0),
  reason text not null,
  document_path text,
  status text not null default 'captured' check (status in ('captured','pending_approval','approved','rejected','cancelled')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (to_date >= from_date)
);
create index if not exists persal_leave_applications_employee_idx on public.persal_leave_applications(employee_id,status);

create table if not exists public.persal_leave_balances (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  leave_type_id uuid not null references public.persal_leave_types(id) on delete restrict,
  cycle_start date not null,
  cycle_end date not null,
  entitled numeric not null default 0,
  taken numeric not null default 0,
  balance numeric not null default 0,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (cycle_end >= cycle_start),
  check (entitled >= 0 and taken >= 0)
);
create index if not exists persal_leave_balances_employee_idx on public.persal_leave_balances(employee_id,cycle_start);

create table if not exists public.persal_claims (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  claim_type text not null,
  period char(6) not null check (period ~ '^[0-9]{6}$'),
  amount_cents bigint not null check (amount_cents > 0),
  proof_path text not null,
  status text not null default 'captured' check (status in ('captured','pending_approval','approved','rejected','paid','cancelled')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);
create index if not exists persal_claims_period_status_idx on public.persal_claims(period,status);

create table if not exists public.persal_payroll_runs (
  id uuid primary key default gen_random_uuid(),
  run_no text not null unique check (run_no ~ '^PR-[0-9]{6}-[0-9]{2}$'),
  period char(6) not null check (period ~ '^[0-9]{6}$'),
  pay_date date not null,
  cut_off_date date not null,
  status text not null default 'open' check (status in ('open','calculated','approved','released','closed')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (pay_date >= cut_off_date)
);
create index if not exists persal_payroll_runs_period_idx on public.persal_payroll_runs(period,status);

create table if not exists public.persal_payslips (
  id uuid primary key default gen_random_uuid(),
  payslip_no text not null unique,
  run_id uuid not null references public.persal_payroll_runs(id) on delete restrict,
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  gross_cents bigint not null check (gross_cents >= 0),
  deductions_cents bigint not null check (deductions_cents >= 0),
  net_cents bigint not null check (net_cents >= 0),
  lines jsonb not null default '[]'::jsonb,
  pdf_path text,
  status text not null default 'draft' check (status in ('draft','final','reversed')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  unique(run_id,employee_id)
);
create index if not exists persal_payslips_employee_idx on public.persal_payslips(employee_id,run_id);

create table if not exists public.persal_approvals (
  id uuid primary key default gen_random_uuid(),
  approval_no text not null unique check (approval_no ~ '^AP-[0-9]{8}$'),
  entity text not null,
  entity_id uuid not null,
  action text not null,
  requested_by uuid not null references public.persal_access_register(id) on delete restrict,
  decided_by uuid references public.persal_access_register(id) on delete restrict,
  decision text not null default 'pending' check (decision in ('pending','approved','rejected','returned')),
  reason text,
  decided_at timestamptz,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (decided_by is null or decided_by <> requested_by),
  check ((decision='pending' and decided_by is null and decided_at is null) or (decision<>'pending' and decided_by is not null and decided_at is not null))
);
create index if not exists persal_approvals_decision_idx on public.persal_approvals(decision,created_at);

create table if not exists public.persal_settings (
  id uuid primary key default gen_random_uuid(),
  key text not null,
  value jsonb not null,
  effective_from date not null,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  unique(key,effective_from)
);

create table if not exists public.persal_user_roles (
  id uuid primary key default gen_random_uuid(),
  access_id uuid not null references public.persal_access_register(id) on delete restrict,
  role text not null check (role in ('employee','capturer','supervisor','hr_approver','finance_approver','persal_admin','auditor','director')),
  unit_id uuid references public.persal_units(id) on delete restrict,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  unique(access_id,role,unit_id)
);

create table if not exists public.persal_audit_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  actor uuid references public.persal_access_register(id) on delete restrict,
  role text,
  table_name text not null,
  row_id text,
  action text not null check (action in ('INSERT','UPDATE','DELETE')),
  before jsonb,
  after jsonb,
  ip inet
);

create or replace function public.persal_has_role(p_role text)
returns boolean language plpgsql stable set search_path=''
as $fn$
declare v_access_id uuid;
begin
  v_access_id := nullif(current_setting('app.persal_access_id',true),'')::uuid;
  if v_access_id is null then return false; end if;
  return exists(
    select 1 from public.persal_user_roles r
    where r.access_id=v_access_id and r.role=p_role and r.active
  );
end
$fn$;
revoke all on function public.persal_has_role(text) from public, anon, authenticated;
grant execute on function public.persal_has_role(text) to service_role;

create or replace function public.persal_audit_row()
returns trigger language plpgsql security definer set search_path=''
as $fn$
declare
  v_before jsonb;
  v_after jsonb;
  v_actor_text text;
  v_actor uuid;
  v_row_id text;
  v_role text;
begin
  if tg_op='DELETE' then
    v_before := to_jsonb(old);
    v_after := null;
  elsif tg_op='UPDATE' then
    v_before := to_jsonb(old);
    v_after := to_jsonb(new);
  else
    v_before := null;
    v_after := to_jsonb(new);
  end if;
  v_actor_text := coalesce(
    nullif(current_setting('app.persal_actor_id',true),''),
    v_after->>'updated_by',v_after->>'created_by',
    v_before->>'updated_by',v_before->>'created_by'
  );
  if v_actor_text ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    v_actor := v_actor_text::uuid;
  end if;
  v_role := coalesce(nullif(current_setting('app.persal_role',true),''),'system');
  v_row_id := coalesce(v_after->>'id',v_before->>'id',v_after->>'persal_no',v_before->>'persal_no',v_after->>'persal_number',v_before->>'persal_number');
  -- Never copy encrypted identity or bank payloads into the audit ledger.
  if v_before is not null then v_before := v_before - array['id_number_enc','passport_no_enc','account_no_enc']; end if;
  if v_after is not null then v_after := v_after - array['id_number_enc','passport_no_enc','account_no_enc']; end if;
  insert into public.persal_audit_log(actor,role,table_name,row_id,action,before,after,ip)
  values(v_actor,v_role,tg_table_name,v_row_id,tg_op,v_before,v_after,null);
  if tg_op='DELETE' then return old; end if;
  return new;
end
$fn$;
revoke all on function public.persal_audit_row() from public, anon, authenticated;

create or replace function public.persal_audit_log_immutable()
returns trigger language plpgsql set search_path=''
as $fn$
begin
  raise exception 'PERSAL audit log is append-only';
end
$fn$;
drop trigger if exists trg_persal_audit_log_immutable on public.persal_audit_log;
create trigger trg_persal_audit_log_immutable
before update or delete on public.persal_audit_log
for each row execute function public.persal_audit_log_immutable();
revoke all on function public.persal_audit_log_immutable() from public, anon, authenticated;

create or replace function public.persal_prevent_delete()
returns trigger language plpgsql set search_path=''
as $fn$
begin
  raise exception 'PERSAL records cannot be deleted; use a status change or reversal';
end
$fn$;
revoke all on function public.persal_prevent_delete() from public, anon, authenticated;
drop trigger if exists trg_persal_employee_no_delete on public.persal_employees;
create trigger trg_persal_employee_no_delete before delete on public.persal_employees
for each row execute function public.persal_prevent_delete();
drop trigger if exists trg_persal_payroll_run_no_delete on public.persal_payroll_runs;
create trigger trg_persal_payroll_run_no_delete before delete on public.persal_payroll_runs
for each row execute function public.persal_prevent_delete();
drop trigger if exists trg_persal_payslip_no_delete on public.persal_payslips;
create trigger trg_persal_payslip_no_delete before delete on public.persal_payslips
for each row execute function public.persal_prevent_delete();

-- Audit every PERSAL table, including the existing secure-workspace records.
do $audit$
declare t record;
begin
  for t in
    select tablename from pg_tables
    where schemaname='public' and tablename like 'persal_%'
      and tablename <> 'persal_audit_log'
  loop
    execute format('drop trigger if exists trg_persal_audit_row on public.%I',t.tablename);
    execute format('create trigger trg_persal_audit_row after insert or update or delete on public.%I for each row execute function public.persal_audit_row()',t.tablename);
  end loop;
end
$audit$;

-- RLS is enabled before any PERSAL v2 seed data is introduced.
do $secure$
declare t record;
begin
  for t in
    select tablename from pg_tables
    where schemaname='public' and tablename like 'persal_%'
  loop
    execute format('alter table public.%I enable row level security',t.tablename);
    execute format('revoke all on table public.%I from public, anon, authenticated',t.tablename);
    if t.tablename='persal_audit_log' then
      execute format('grant select, insert on table public.%I to service_role',t.tablename);
    else
      execute format('grant select, insert, update, delete on table public.%I to service_role',t.tablename);
    end if;
  end loop;
end
$secure$;

-- The case engine now recognises the dedicated Payroll module.
alter table public.persal_cases drop constraint if exists persal_cases_module_check;
alter table public.persal_cases add constraint persal_cases_module_check
check (module in ('utilities','human-resource-planning','personnel-administration','salary-administration','supporting-sub-systems','management-information','back-office','payroll'));

create or replace function public.persal_case_create(
 p_actor uuid,p_module text,p_tab text,p_workspace text,p_title text,p_fields jsonb default '{}'::jsonb
) returns uuid language plpgsql security definer set search_path='' as $fn$
declare cid uuid; ref text;
begin
 perform set_config('app.persal_actor_id',p_actor::text,true);
 perform set_config('app.persal_role','capturer',true);
 if not exists(select 1 from public.persal_access_register a join public.persal_workspace_memberships m on m.access_id=a.id
               where a.id=p_actor and a.enabled and a.verified_at is not null and a.entra_subject is not null
                 and m.workspace=p_workspace and m.enabled)
 then raise exception 'PERSAL access denied' using errcode='42501'; end if;
 if p_module not in ('utilities','human-resource-planning','personnel-administration','salary-administration','supporting-sub-systems','management-information','back-office','payroll')
 or length(trim(coalesce(p_title,'')))<3 or length(p_title)>160 or jsonb_typeof(p_fields)<>'object'
 then raise exception 'Invalid case data' using errcode='22023'; end if;
 cid=gen_random_uuid();
 ref='WCSP-'||to_char(current_date,'YYMMDD')||'-'||upper(substr(replace(cid::text,'-',''),1,9));
 insert into public.persal_cases(id,reference,module,tab,workspace,title,fields,created_by)
 values(cid,ref,p_module,p_tab,p_workspace,trim(p_title),p_fields,p_actor);
 insert into public.persal_audit_events(actor_access_id,event_type,entity_type,entity_id,detail)
 values(p_actor,'case.created','persal_case',cid::text,jsonb_build_object('module',p_module,'tab',p_tab,'workspace',p_workspace));
 return cid;
end
$fn$;

create or replace function public.persal_case_transition(
 p_actor uuid,p_case uuid,p_action text,p_note text default null
) returns text language plpgsql security definer set search_path='' as $fn$
declare rec public.persal_cases%rowtype; new_state text; reviewer uuid; emp_id uuid; v_post_id uuid; v_level integer; v_unit_name text; v_post_title text; v_notch integer;
begin
 perform set_config('app.persal_actor_id',p_actor::text,true);
 perform set_config('app.persal_role','approver',true);
 select * into rec from public.persal_cases where id=p_case for update;
 if not found then raise exception 'Case unavailable' using errcode='P0002'; end if;
 if not exists(select 1 from public.persal_access_register a join public.persal_workspace_memberships w on w.access_id=a.id
               where a.id=p_actor and a.enabled and a.verified_at is not null and a.entra_subject is not null
                 and w.workspace=rec.workspace and w.enabled)
 then raise exception 'No authorisation for this workspace' using errcode='42501'; end if;
 if p_action='submit' then
   if p_actor<>rec.created_by or rec.status not in ('draft','returned')
   then raise exception 'Only the author may submit their draft' using errcode='42501'; end if;
   new_state='submitted';
 elsif p_action in ('approve','reject','return') then
   if rec.status<>'submitted' or rec.created_by=p_actor
   then raise exception 'Independent reviewer required' using errcode='42501'; end if;
   if p_action in ('reject','return') and length(trim(coalesce(p_note,'')))<3
   then raise exception 'Reason required' using errcode='22023'; end if;
   new_state=case p_action when 'approve' then 'approved' when 'reject' then 'rejected' else 'returned' end;
 else raise exception 'Unknown transition' using errcode='22023'; end if;
 update public.persal_cases set status=new_state,
   submitted_at=case when p_action='submit' then now() else submitted_at end,
   decided_at=case when p_action in ('approve','reject','return') then now() else null end,
   decided_by=case when p_action in ('approve','reject','return') then p_actor else null end,
   decision_note=case when p_action in ('approve','reject','return') then left(coalesce(p_note,''),2000) else null end,
   updated_at=now() where id=p_case;
 if p_action='submit' then
  select a.id into reviewer from public.persal_access_register a
   join public.persal_workspace_memberships w on w.access_id=a.id
   where a.enabled and a.verified_at is not null and a.entra_subject is not null
     and w.enabled and w.workspace=rec.workspace and a.id<>p_actor
   order by a.verified_at limit 1;
  insert into public.persal_work_items(reference,title,workspace,type,status,priority,assigned_access_id)
  values('REV-'||substr(replace(p_case::text,'-',''),1,24),rec.title,rec.workspace,'approval','pending','normal',reviewer)
  on conflict(reference) do update set status='pending',assigned_access_id=excluded.assigned_access_id;
 else
  update public.persal_work_items set status=case when p_action='approve' then 'approved' when p_action='reject' then 'rejected' else 'returned' end,
    updated_at=now() where reference='REV-'||substr(replace(p_case::text,'-',''),1,24);
 end if;
 if new_state='approved' and rec.module='personnel-administration' and rec.tab in ('Appointments','Appoint employee') then
  if (rec.fields->>'first_name') is null or (rec.fields->>'last_name') is null
  then raise exception 'Approved appointment requires first and last name' using errcode='22023'; end if;
  if rec.tab='Appoint employee' then
    if coalesce(rec.fields->>'post_no','')='' or coalesce(rec.fields->>'staff_category','') not in ('WCG_SECONDED','WCSA_APPOINTED')
       or coalesce(rec.fields->>'appointment_type','') not in ('Permanent','Fixed term','Contract','Intern')
    then raise exception 'Appointment requires an approved post, appointment type and employment category' using errcode='22023'; end if;
    select p.id,p.level,u.name,p.title into v_post_id,v_level,v_unit_name,v_post_title from public.persal_posts p
      join public.persal_units u on u.id=p.unit_id
      where p.post_no=rec.fields->>'post_no' and p.status='vacant' and p.funded=true for update of p;
    if v_post_id is null then raise exception 'Funded vacant post not found' using errcode='22023'; end if;
    v_notch := coalesce(nullif(rec.fields->>'notch','')::integer,1);
    if not exists(select 1 from public.persal_salary_levels sl where sl.level=v_level and sl.notch=v_notch
      and sl.effective_from <= (rec.fields->>'start_date')::date and (sl.effective_to is null or sl.effective_to >= (rec.fields->>'start_date')::date))
    then raise exception 'Effective salary level and notch are not configured' using errcode='22023'; end if;
  end if;
  insert into public.persal_employees(persal_number,first_name,last_name,division,post_title,employment_status,start_date,approved_at,approved_by,email,cell_e164)
  values((50000000+nextval('public.persal_employee_number_seq'))::text,
    left(rec.fields->>'first_name',100),left(rec.fields->>'last_name',100),
    left(coalesce(v_unit_name,rec.fields->>'division'),120),left(coalesce(v_post_title,rec.fields->>'post_title',rec.fields->>'post_no'),120),'pending_start',
    nullif(rec.fields->>'start_date','')::date,now(),p_actor,nullif(lower(rec.fields->>'email'),''),nullif(rec.fields->>'cell_e164','')) returning id into emp_id;
  if rec.tab='Appoint employee' then
    insert into public.persal_appointments(employee_id,post_id,appointment_type,staff_category,start_date,end_date,level,notch,status,approved_by,approved_at,created_by,updated_by)
    values(emp_id,v_post_id,lower(replace(rec.fields->>'appointment_type',' ','_')),rec.fields->>'staff_category',
      (rec.fields->>'start_date')::date,nullif(rec.fields->>'end_date','')::date,
      v_level,v_notch,'approved',p_actor,now(),p_actor,p_actor);
    update public.persal_posts set status='filled',updated_at=now(),updated_by=p_actor where id=v_post_id;
  end if;
  update public.persal_cases set fields=jsonb_set(fields,'{employee_id}',to_jsonb(emp_id::text),true) where id=p_case;
 end if;
 if new_state='approved' then
   insert into public.persal_event_outbox(event_type,aggregate_id,payload)
   values('persal.case.approved',p_case,jsonb_build_object('case_id',p_case,'module',rec.module,'tab',rec.tab));
 end if;
 insert into public.persal_audit_events(actor_access_id,event_type,entity_type,entity_id,detail)
 values(p_actor,'case.'||p_action,'persal_case',p_case::text,jsonb_build_object('workspace',rec.workspace,'result',new_state));
 return new_state;
end
$fn$;

revoke all on function public.persal_case_create(uuid,text,text,text,text,jsonb) from public,anon,authenticated;
revoke all on function public.persal_case_transition(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.persal_case_create(uuid,text,text,text,text,jsonb) to service_role;
grant execute on function public.persal_case_transition(uuid,uuid,text,text) to service_role;

-- The existing case-update path also sets the actor context so the immutable audit trigger
-- records the actual PERSAL official rather than a generic server identity.
create or replace function public.persal_case_update(
 p_actor uuid,p_case uuid,p_title text,p_fields jsonb
) returns text language plpgsql security definer set search_path='' as $fn$
declare rec public.persal_cases%rowtype;
begin
 perform set_config('app.persal_actor_id',p_actor::text,true);
 perform set_config('app.persal_role','capturer',true);
 select * into rec from public.persal_cases where id=p_case for update;
 if not found or rec.created_by<>p_actor or rec.status not in ('draft','returned')
 or not exists(select 1 from public.persal_access_register a where a.id=p_actor and a.enabled and a.verified_at is not null)
 then raise exception 'Cannot edit this case' using errcode='42501'; end if;
 if length(trim(coalesce(p_title,'')))<3 or length(p_title)>160 or jsonb_typeof(p_fields)<>'object'
 then raise exception 'Invalid case data' using errcode='22023'; end if;
 update public.persal_cases set title=trim(p_title),fields=p_fields,updated_at=now() where id=p_case;
 insert into public.persal_audit_events(actor_access_id,event_type,entity_type,entity_id)
 values(p_actor,'case.updated','persal_case',p_case::text);
 return 'saved';
end
$fn$;
revoke all on function public.persal_case_update(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.persal_case_update(uuid,uuid,text,jsonb) to service_role;

-- Private evidence and payslip storage; never publish PERSAL documents.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values
 ('persal-documents','persal-documents',false,5242880,array['application/pdf','image/jpeg','image/png']),
 ('persal-payslips','persal-payslips',false,5242880,array['application/pdf'])
on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

commit;
);

create or replace function public.persal_assign_number()
returns trigger language plpgsql set search_path=''
as $fn$
begin
  if new.persal_no is null then
    new.persal_no := public.persal_next_number(coalesce(new.start_date,current_date));
  end if;
  return new;
end
$fn$;
drop trigger if exists trg_persal_assign_number on public.persal_employees;
create trigger trg_persal_assign_number
before insert on public.persal_employees
for each row execute function public.persal_assign_number();
revoke all on function public.persal_assign_number() from public, anon, authenticated;

create table if not exists public.persal_units (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  initiative text not null check (initiative in ('WCSA','IKM','WCDA','WCOB','WCSSA')),
  parent_id uuid references public.persal_units(id) on delete restrict,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);

create table if not exists public.persal_salary_levels (
  id uuid primary key default gen_random_uuid(),
  level integer not null check (level between 1 and 16),
  notch integer not null check (notch > 0),
  annual_cents bigint not null check (annual_cents >= 0),
  effective_from date not null,
  effective_to date,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (effective_to is null or effective_to >= effective_from),
  unique(level,notch,effective_from)
);

create table if not exists public.persal_posts (
  id uuid primary key default gen_random_uuid(),
  post_no text not null unique check (post_no ~ '^POST-[0-9]{5}$'),
  title text not null,
  unit_id uuid not null references public.persal_units(id) on delete restrict,
  level integer not null check (level between 1 and 16),
  funded boolean not null default false,
  status text not null default 'vacant' check (status in ('vacant','filled','frozen','abolished')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);
create index if not exists persal_posts_unit_status_idx on public.persal_posts(unit_id,status);

create table if not exists public.persal_appointments (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  post_id uuid not null references public.persal_posts(id) on delete restrict,
  appointment_type text not null check (appointment_type in ('permanent','fixed_term','contract','intern')),
  staff_category text not null check (staff_category in ('WCG_SECONDED','WCSA_APPOINTED')),
  start_date date not null,
  end_date date,
  level integer not null check (level between 1 and 16),
  notch integer not null check (notch > 0),
  status text not null default 'captured' check (status in ('draft','captured','pending_approval','approved','rejected','terminated','cancelled')),
  approved_by uuid references public.persal_access_register(id) on delete restrict,
  approved_at timestamptz,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (end_date is null or end_date >= start_date)
);
create index if not exists persal_appointments_employee_idx on public.persal_appointments(employee_id,status);

create table if not exists public.persal_bank_accounts (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  bank_name text not null,
  branch_code char(6) not null check (branch_code ~ '^[0-9]{6}$'),
  account_no_enc bytea not null,
  account_last4 char(4) not null check (account_last4 ~ '^[0-9]{4}$'),
  account_type text not null,
  verified boolean not null default false,
  effective_from date not null,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);
create index if not exists persal_bank_accounts_employee_idx on public.persal_bank_accounts(employee_id,effective_from desc);

create table if not exists public.persal_pay_items (
  id uuid primary key default gen_random_uuid(),
  code text not null unique check (code ~ '^[0-9]{4}$'),
  name text not null,
  kind text not null check (kind in ('earning','deduction','employer_contribution')),
  taxable boolean not null default false,
  uif_applicable boolean not null default false,
  formula text,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);

create table if not exists public.persal_employee_pay_items (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  pay_item_id uuid not null references public.persal_pay_items(id) on delete restrict,
  amount_cents bigint not null check (amount_cents >= 0),
  start_date date not null,
  end_date date,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (end_date is null or end_date >= start_date)
);
create index if not exists persal_employee_pay_items_employee_idx on public.persal_employee_pay_items(employee_id,start_date);

create table if not exists public.persal_leave_types (
  id uuid primary key default gen_random_uuid(),
  code text not null unique,
  name text not null,
  days_per_cycle numeric,
  cycle_months integer,
  paid boolean not null default true,
  needs_document boolean not null default false,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (days_per_cycle is null or days_per_cycle >= 0),
  check (cycle_months is null or cycle_months > 0)
);
-- Leave entitlements are intentionally not seeded: HR must confirm BCEA and WCSA policy values.

create table if not exists public.persal_leave_applications (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  leave_type_id uuid not null references public.persal_leave_types(id) on delete restrict,
  from_date date not null,
  to_date date not null,
  working_days numeric not null check (working_days >= 0),
  reason text not null,
  document_path text,
  status text not null default 'captured' check (status in ('captured','pending_approval','approved','rejected','cancelled')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (to_date >= from_date)
);
create index if not exists persal_leave_applications_employee_idx on public.persal_leave_applications(employee_id,status);

create table if not exists public.persal_leave_balances (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  leave_type_id uuid not null references public.persal_leave_types(id) on delete restrict,
  cycle_start date not null,
  cycle_end date not null,
  entitled numeric not null default 0,
  taken numeric not null default 0,
  balance numeric not null default 0,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (cycle_end >= cycle_start),
  check (entitled >= 0 and taken >= 0)
);
create index if not exists persal_leave_balances_employee_idx on public.persal_leave_balances(employee_id,cycle_start);

create table if not exists public.persal_claims (
  id uuid primary key default gen_random_uuid(),
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  claim_type text not null,
  period char(6) not null check (period ~ '^[0-9]{6}$'),
  amount_cents bigint not null check (amount_cents > 0),
  proof_path text not null,
  status text not null default 'captured' check (status in ('captured','pending_approval','approved','rejected','paid','cancelled')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict
);
create index if not exists persal_claims_period_status_idx on public.persal_claims(period,status);

create table if not exists public.persal_payroll_runs (
  id uuid primary key default gen_random_uuid(),
  run_no text not null unique check (run_no ~ '^PR-[0-9]{6}-[0-9]{2}$'),
  period char(6) not null check (period ~ '^[0-9]{6}$'),
  pay_date date not null,
  cut_off_date date not null,
  status text not null default 'open' check (status in ('open','calculated','approved','released','closed')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (pay_date >= cut_off_date)
);
create index if not exists persal_payroll_runs_period_idx on public.persal_payroll_runs(period,status);

create table if not exists public.persal_payslips (
  id uuid primary key default gen_random_uuid(),
  payslip_no text not null unique,
  run_id uuid not null references public.persal_payroll_runs(id) on delete restrict,
  employee_id uuid not null references public.persal_employees(id) on delete restrict,
  gross_cents bigint not null check (gross_cents >= 0),
  deductions_cents bigint not null check (deductions_cents >= 0),
  net_cents bigint not null check (net_cents >= 0),
  lines jsonb not null default '[]'::jsonb,
  pdf_path text,
  status text not null default 'draft' check (status in ('draft','final','reversed')),
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  unique(run_id,employee_id)
);
create index if not exists persal_payslips_employee_idx on public.persal_payslips(employee_id,run_id);

create table if not exists public.persal_approvals (
  id uuid primary key default gen_random_uuid(),
  approval_no text not null unique check (approval_no ~ '^AP-[0-9]{8}$'),
  entity text not null,
  entity_id uuid not null,
  action text not null,
  requested_by uuid not null references public.persal_access_register(id) on delete restrict,
  decided_by uuid references public.persal_access_register(id) on delete restrict,
  decision text not null default 'pending' check (decision in ('pending','approved','rejected','returned')),
  reason text,
  decided_at timestamptz,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  check (decided_by is null or decided_by <> requested_by),
  check ((decision='pending' and decided_by is null and decided_at is null) or (decision<>'pending' and decided_by is not null and decided_at is not null))
);
create index if not exists persal_approvals_decision_idx on public.persal_approvals(decision,created_at);

create table if not exists public.persal_settings (
  id uuid primary key default gen_random_uuid(),
  key text not null,
  value jsonb not null,
  effective_from date not null,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  unique(key,effective_from)
);

create table if not exists public.persal_user_roles (
  id uuid primary key default gen_random_uuid(),
  access_id uuid not null references public.persal_access_register(id) on delete restrict,
  role text not null check (role in ('employee','capturer','supervisor','hr_approver','finance_approver','persal_admin','auditor','director')),
  unit_id uuid references public.persal_units(id) on delete restrict,
  active boolean not null default true,
  created_at timestamptz not null default now(),
  created_by uuid references public.persal_access_register(id) on delete restrict,
  updated_at timestamptz not null default now(),
  updated_by uuid references public.persal_access_register(id) on delete restrict,
  unique(access_id,role,unit_id)
);

create table if not exists public.persal_audit_log (
  id bigint generated always as identity primary key,
  at timestamptz not null default now(),
  actor uuid references public.persal_access_register(id) on delete restrict,
  role text,
  table_name text not null,
  row_id text,
  action text not null check (action in ('INSERT','UPDATE','DELETE')),
  before jsonb,
  after jsonb,
  ip inet
);

create or replace function public.persal_has_role(p_role text)
returns boolean language plpgsql stable set search_path=''
as $fn$
declare v_access_id uuid;
begin
  v_access_id := nullif(current_setting('app.persal_access_id',true),'')::uuid;
  if v_access_id is null then return false; end if;
  return exists(
    select 1 from public.persal_user_roles r
    where r.access_id=v_access_id and r.role=p_role and r.active
  );
end
$fn$;
revoke all on function public.persal_has_role(text) from public, anon, authenticated;
grant execute on function public.persal_has_role(text) to service_role;

create or replace function public.persal_audit_row()
returns trigger language plpgsql security definer set search_path=''
as $fn$
declare
  v_before jsonb;
  v_after jsonb;
  v_actor_text text;
  v_actor uuid;
  v_row_id text;
  v_role text;
begin
  if tg_op='DELETE' then
    v_before := to_jsonb(old);
    v_after := null;
  elsif tg_op='UPDATE' then
    v_before := to_jsonb(old);
    v_after := to_jsonb(new);
  else
    v_before := null;
    v_after := to_jsonb(new);
  end if;
  v_actor_text := coalesce(
    nullif(current_setting('app.persal_actor_id',true),''),
    v_after->>'updated_by',v_after->>'created_by',
    v_before->>'updated_by',v_before->>'created_by'
  );
  if v_actor_text ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then
    v_actor := v_actor_text::uuid;
  end if;
  v_role := coalesce(nullif(current_setting('app.persal_role',true),''),'system');
  v_row_id := coalesce(v_after->>'id',v_before->>'id',v_after->>'persal_no',v_before->>'persal_no',v_after->>'persal_number',v_before->>'persal_number');
  -- Never copy encrypted identity or bank payloads into the audit ledger.
  if v_before is not null then v_before := v_before - array['id_number_enc','passport_no_enc','account_no_enc']; end if;
  if v_after is not null then v_after := v_after - array['id_number_enc','passport_no_enc','account_no_enc']; end if;
  insert into public.persal_audit_log(actor,role,table_name,row_id,action,before,after,ip)
  values(v_actor,v_role,tg_table_name,v_row_id,tg_op,v_before,v_after,null);
  if tg_op='DELETE' then return old; end if;
  return new;
end
$fn$;
revoke all on function public.persal_audit_row() from public, anon, authenticated;

create or replace function public.persal_audit_log_immutable()
returns trigger language plpgsql set search_path=''
as $fn$
begin
  raise exception 'PERSAL audit log is append-only';
end
$fn$;
drop trigger if exists trg_persal_audit_log_immutable on public.persal_audit_log;
create trigger trg_persal_audit_log_immutable
before update or delete on public.persal_audit_log
for each row execute function public.persal_audit_log_immutable();
revoke all on function public.persal_audit_log_immutable() from public, anon, authenticated;

create or replace function public.persal_prevent_delete()
returns trigger language plpgsql set search_path=''
as $fn$
begin
  raise exception 'PERSAL records cannot be deleted; use a status change or reversal';
end
$fn$;
revoke all on function public.persal_prevent_delete() from public, anon, authenticated;
drop trigger if exists trg_persal_employee_no_delete on public.persal_employees;
create trigger trg_persal_employee_no_delete before delete on public.persal_employees
for each row execute function public.persal_prevent_delete();
drop trigger if exists trg_persal_payroll_run_no_delete on public.persal_payroll_runs;
create trigger trg_persal_payroll_run_no_delete before delete on public.persal_payroll_runs
for each row execute function public.persal_prevent_delete();
drop trigger if exists trg_persal_payslip_no_delete on public.persal_payslips;
create trigger trg_persal_payslip_no_delete before delete on public.persal_payslips
for each row execute function public.persal_prevent_delete();

-- Audit every PERSAL table, including the existing secure-workspace records.
do $audit$
declare t record;
begin
  for t in
    select tablename from pg_tables
    where schemaname='public' and tablename like 'persal_%'
      and tablename <> 'persal_audit_log'
  loop
    execute format('drop trigger if exists trg_persal_audit_row on public.%I',t.tablename);
    execute format('create trigger trg_persal_audit_row after insert or update or delete on public.%I for each row execute function public.persal_audit_row()',t.tablename);
  end loop;
end
$audit$;

-- RLS is enabled before any PERSAL v2 seed data is introduced.
do $secure$
declare t record;
begin
  for t in
    select tablename from pg_tables
    where schemaname='public' and tablename like 'persal_%'
  loop
    execute format('alter table public.%I enable row level security',t.tablename);
    execute format('revoke all on table public.%I from public, anon, authenticated',t.tablename);
    if t.tablename='persal_audit_log' then
      execute format('grant select, insert on table public.%I to service_role',t.tablename);
    else
      execute format('grant select, insert, update, delete on table public.%I to service_role',t.tablename);
    end if;
  end loop;
end
$secure$;

-- The case engine now recognises the dedicated Payroll module.
alter table public.persal_cases drop constraint if exists persal_cases_module_check;
alter table public.persal_cases add constraint persal_cases_module_check
check (module in ('utilities','human-resource-planning','personnel-administration','salary-administration','supporting-sub-systems','management-information','back-office','payroll'));

create or replace function public.persal_case_create(
 p_actor uuid,p_module text,p_tab text,p_workspace text,p_title text,p_fields jsonb default '{}'::jsonb
) returns uuid language plpgsql security definer set search_path='' as $fn$
declare cid uuid; ref text;
begin
 perform set_config('app.persal_actor_id',p_actor::text,true);
 perform set_config('app.persal_role','capturer',true);
 if not exists(select 1 from public.persal_access_register a join public.persal_workspace_memberships m on m.access_id=a.id
               where a.id=p_actor and a.enabled and a.verified_at is not null and a.entra_subject is not null
                 and m.workspace=p_workspace and m.enabled)
 then raise exception 'PERSAL access denied' using errcode='42501'; end if;
 if p_module not in ('utilities','human-resource-planning','personnel-administration','salary-administration','supporting-sub-systems','management-information','back-office','payroll')
 or length(trim(coalesce(p_title,'')))<3 or length(p_title)>160 or jsonb_typeof(p_fields)<>'object'
 then raise exception 'Invalid case data' using errcode='22023'; end if;
 cid=gen_random_uuid();
 ref='WCSP-'||to_char(current_date,'YYMMDD')||'-'||upper(substr(replace(cid::text,'-',''),1,9));
 insert into public.persal_cases(id,reference,module,tab,workspace,title,fields,created_by)
 values(cid,ref,p_module,p_tab,p_workspace,trim(p_title),p_fields,p_actor);
 insert into public.persal_audit_events(actor_access_id,event_type,entity_type,entity_id,detail)
 values(p_actor,'case.created','persal_case',cid::text,jsonb_build_object('module',p_module,'tab',p_tab,'workspace',p_workspace));
 return cid;
end
$fn$;

create or replace function public.persal_case_transition(
 p_actor uuid,p_case uuid,p_action text,p_note text default null
) returns text language plpgsql security definer set search_path='' as $fn$
declare rec public.persal_cases%rowtype; new_state text; reviewer uuid; emp_id uuid; v_post_id uuid; v_level integer; v_unit_name text; v_post_title text; v_notch integer;
begin
 perform set_config('app.persal_actor_id',p_actor::text,true);
 perform set_config('app.persal_role','approver',true);
 select * into rec from public.persal_cases where id=p_case for update;
 if not found then raise exception 'Case unavailable' using errcode='P0002'; end if;
 if not exists(select 1 from public.persal_access_register a join public.persal_workspace_memberships w on w.access_id=a.id
               where a.id=p_actor and a.enabled and a.verified_at is not null and a.entra_subject is not null
                 and w.workspace=rec.workspace and w.enabled)
 then raise exception 'No authorisation for this workspace' using errcode='42501'; end if;
 if p_action='submit' then
   if p_actor<>rec.created_by or rec.status not in ('draft','returned')
   then raise exception 'Only the author may submit their draft' using errcode='42501'; end if;
   new_state='submitted';
 elsif p_action in ('approve','reject','return') then
   if rec.status<>'submitted' or rec.created_by=p_actor
   then raise exception 'Independent reviewer required' using errcode='42501'; end if;
   if p_action in ('reject','return') and length(trim(coalesce(p_note,'')))<3
   then raise exception 'Reason required' using errcode='22023'; end if;
   new_state=case p_action when 'approve' then 'approved' when 'reject' then 'rejected' else 'returned' end;
 else raise exception 'Unknown transition' using errcode='22023'; end if;
 update public.persal_cases set status=new_state,
   submitted_at=case when p_action='submit' then now() else submitted_at end,
   decided_at=case when p_action in ('approve','reject','return') then now() else null end,
   decided_by=case when p_action in ('approve','reject','return') then p_actor else null end,
   decision_note=case when p_action in ('approve','reject','return') then left(coalesce(p_note,''),2000) else null end,
   updated_at=now() where id=p_case;
 if p_action='submit' then
  select a.id into reviewer from public.persal_access_register a
   join public.persal_workspace_memberships w on w.access_id=a.id
   where a.enabled and a.verified_at is not null and a.entra_subject is not null
     and w.enabled and w.workspace=rec.workspace and a.id<>p_actor
   order by a.verified_at limit 1;
  insert into public.persal_work_items(reference,title,workspace,type,status,priority,assigned_access_id)
  values('REV-'||substr(replace(p_case::text,'-',''),1,24),rec.title,rec.workspace,'approval','pending','normal',reviewer)
  on conflict(reference) do update set status='pending',assigned_access_id=excluded.assigned_access_id;
 else
  update public.persal_work_items set status=case when p_action='approve' then 'approved' when p_action='reject' then 'rejected' else 'returned' end,
    updated_at=now() where reference='REV-'||substr(replace(p_case::text,'-',''),1,24);
 end if;
 if new_state='approved' and rec.module='personnel-administration' and rec.tab in ('Appointments','Appoint employee') then
  if (rec.fields->>'first_name') is null or (rec.fields->>'last_name') is null
  then raise exception 'Approved appointment requires first and last name' using errcode='22023'; end if;
  if rec.tab='Appoint employee' then
    if coalesce(rec.fields->>'post_no','')='' or coalesce(rec.fields->>'staff_category','') not in ('WCG_SECONDED','WCSA_APPOINTED')
       or coalesce(rec.fields->>'appointment_type','') not in ('Permanent','Fixed term','Contract','Intern')
    then raise exception 'Appointment requires an approved post, appointment type and employment category' using errcode='22023'; end if;
    select p.id,p.level,u.name,p.title into v_post_id,v_level,v_unit_name,v_post_title from public.persal_posts p
      join public.persal_units u on u.id=p.unit_id
      where p.post_no=rec.fields->>'post_no' and p.status='vacant' and p.funded=true for update of p;
    if v_post_id is null then raise exception 'Funded vacant post not found' using errcode='22023'; end if;
    v_notch := coalesce(nullif(rec.fields->>'notch','')::integer,1);
    if not exists(select 1 from public.persal_salary_levels sl where sl.level=v_level and sl.notch=v_notch
      and sl.effective_from <= (rec.fields->>'start_date')::date and (sl.effective_to is null or sl.effective_to >= (rec.fields->>'start_date')::date))
    then raise exception 'Effective salary level and notch are not configured' using errcode='22023'; end if;
  end if;
  insert into public.persal_employees(persal_number,first_name,last_name,division,post_title,employment_status,start_date,approved_at,approved_by,email,cell_e164)
  values((50000000+nextval('public.persal_employee_number_seq'))::text,
    left(rec.fields->>'first_name',100),left(rec.fields->>'last_name',100),
    left(coalesce(v_unit_name,rec.fields->>'division'),120),left(coalesce(v_post_title,rec.fields->>'post_title',rec.fields->>'post_no'),120),'pending_start',
    nullif(rec.fields->>'start_date','')::date,now(),p_actor,nullif(lower(rec.fields->>'email'),''),nullif(rec.fields->>'cell_e164','')) returning id into emp_id;
  if rec.tab='Appoint employee' then
    insert into public.persal_appointments(employee_id,post_id,appointment_type,staff_category,start_date,end_date,level,notch,status,approved_by,approved_at,created_by,updated_by)
    values(emp_id,v_post_id,lower(replace(rec.fields->>'appointment_type',' ','_')),rec.fields->>'staff_category',
      (rec.fields->>'start_date')::date,nullif(rec.fields->>'end_date','')::date,
      v_level,v_notch,'approved',p_actor,now(),p_actor,p_actor);
    update public.persal_posts set status='filled',updated_at=now(),updated_by=p_actor where id=v_post_id;
  end if;
  update public.persal_cases set fields=jsonb_set(fields,'{employee_id}',to_jsonb(emp_id::text),true) where id=p_case;
 end if;
 if new_state='approved' then
   insert into public.persal_event_outbox(event_type,aggregate_id,payload)
   values('persal.case.approved',p_case,jsonb_build_object('case_id',p_case,'module',rec.module,'tab',rec.tab));
 end if;
 insert into public.persal_audit_events(actor_access_id,event_type,entity_type,entity_id,detail)
 values(p_actor,'case.'||p_action,'persal_case',p_case::text,jsonb_build_object('workspace',rec.workspace,'result',new_state));
 return new_state;
end
$fn$;

revoke all on function public.persal_case_create(uuid,text,text,text,text,jsonb) from public,anon,authenticated;
revoke all on function public.persal_case_transition(uuid,uuid,text,text) from public,anon,authenticated;
grant execute on function public.persal_case_create(uuid,text,text,text,text,jsonb) to service_role;
grant execute on function public.persal_case_transition(uuid,uuid,text,text) to service_role;

-- The existing case-update path also sets the actor context so the immutable audit trigger
-- records the actual PERSAL official rather than a generic server identity.
create or replace function public.persal_case_update(
 p_actor uuid,p_case uuid,p_title text,p_fields jsonb
) returns text language plpgsql security definer set search_path='' as $fn$
declare rec public.persal_cases%rowtype;
begin
 perform set_config('app.persal_actor_id',p_actor::text,true);
 perform set_config('app.persal_role','capturer',true);
 select * into rec from public.persal_cases where id=p_case for update;
 if not found or rec.created_by<>p_actor or rec.status not in ('draft','returned')
 or not exists(select 1 from public.persal_access_register a where a.id=p_actor and a.enabled and a.verified_at is not null)
 then raise exception 'Cannot edit this case' using errcode='42501'; end if;
 if length(trim(coalesce(p_title,'')))<3 or length(p_title)>160 or jsonb_typeof(p_fields)<>'object'
 then raise exception 'Invalid case data' using errcode='22023'; end if;
 update public.persal_cases set title=trim(p_title),fields=p_fields,updated_at=now() where id=p_case;
 insert into public.persal_audit_events(actor_access_id,event_type,entity_type,entity_id)
 values(p_actor,'case.updated','persal_case',p_case::text);
 return 'saved';
end
$fn$;
revoke all on function public.persal_case_update(uuid,uuid,text,jsonb) from public,anon,authenticated;
grant execute on function public.persal_case_update(uuid,uuid,text,jsonb) to service_role;

-- Private evidence and payslip storage; never publish PERSAL documents.
insert into storage.buckets(id,name,public,file_size_limit,allowed_mime_types)
values
 ('persal-documents','persal-documents',false,5242880,array['application/pdf','image/jpeg','image/png']),
 ('persal-payslips','persal-payslips',false,5242880,array['application/pdf'])
on conflict(id) do update set public=false,file_size_limit=excluded.file_size_limit,allowed_mime_types=excluded.allowed_mime_types;

commit;
