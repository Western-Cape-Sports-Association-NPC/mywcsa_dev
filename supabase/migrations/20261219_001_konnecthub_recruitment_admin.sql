-- KonnectHub recruitment administration foundation.
-- The legacy organisation code remains synchronized for WhatsApp/PDF consumers.
begin;
create table if not exists public.konnecthub_organisations (
 id uuid primary key default gen_random_uuid(),
 code text not null unique check(code=upper(btrim(code)) and length(code) between 2 and 24),
 name text not null check(length(btrim(name)) between 2 and 180),
 active boolean not null default true,
 created_at timestamptz not null default now(),
 updated_at timestamptz not null default now()
);
insert into public.konnecthub_organisations(code,name) values
 ('WCSA','Western Cape Sports Association'),('IKM','Indigenous Knowledge Management'),
 ('WCDA','Western Cape Development Association'),('WCOB','Western Cape Office of the Board'),
 ('WCSSA','Western Cape Schools Sports Association')
on conflict(code) do update set name=excluded.name,updated_at=now();
alter table public.konnecthub_vacancies
 add column if not exists organisation_id uuid,
 add column if not exists enquiries_title text,
 add column if not exists enquiries_initials text,
 add column if not exists enquiries_first_name text,
 add column if not exists enquiries_surname text,
 add column if not exists enquiries_cell text;
update public.konnecthub_vacancies v set organisation_id=o.id
from public.konnecthub_organisations o
where v.organisation_id is null and upper(btrim(v.organisation))=o.code;
alter table public.konnecthub_vacancies alter column organisation_id set not null;
alter table public.konnecthub_vacancies drop constraint if exists konnecthub_vacancies_organisation_check;
alter table public.konnecthub_vacancies drop constraint if exists konnecthub_vacancies_organisation_id_fkey;
alter table public.konnecthub_vacancies add constraint konnecthub_vacancies_organisation_id_fkey
 foreign key(organisation_id) references public.konnecthub_organisations(id) on update cascade on delete restrict;
create or replace function public.konnecthub_sync_vacancy_organisation()
returns trigger language plpgsql set search_path=public,pg_temp as $fn$
declare resolved_code text; declare resolved_id uuid;
begin
 if new.organisation_id is not null then
  select code into resolved_code from public.konnecthub_organisations where id=new.organisation_id and active=true;
  if resolved_code is null then raise exception 'Select an active organisation' using errcode='23514'; end if;
  new.organisation:=resolved_code;
 elsif new.organisation is not null then
  select id,code into resolved_id,resolved_code from public.konnecthub_organisations
  where code=upper(btrim(new.organisation)) and active=true;
  if resolved_id is null then raise exception 'Unknown organisation code; select an organisation from the organisation register' using errcode='23514'; end if;
  new.organisation_id:=resolved_id; new.organisation:=resolved_code;
 else raise exception 'Organisation is required' using errcode='23502';
 end if;
 new.updated_at:=now(); return new;
end $fn$;
drop trigger if exists trg_konnecthub_vacancy_organisation on public.konnecthub_vacancies;
create trigger trg_konnecthub_vacancy_organisation before insert or update of organisation,organisation_id
on public.konnecthub_vacancies for each row execute function public.konnecthub_sync_vacancy_organisation();
alter table public.konnecthub_vacancy_applications drop constraint if exists konnecthub_vacancy_applications_status_check;
alter table public.konnecthub_vacancy_applications add constraint konnecthub_vacancy_applications_status_check
 check(status in ('received','shortlisted','interview','successful','unsuccessful')) not valid;
alter table public.konnecthub_vacancy_applications validate constraint konnecthub_vacancy_applications_status_check;
create unique index if not exists konnecthub_vacancy_applications_ticket_uq
 on public.konnecthub_vacancy_applications(ticket_number) where ticket_number is not null;
create index if not exists konnecthub_vacancies_status_closing_idx on public.konnecthub_vacancies(status,closing_date);
create index if not exists konnecthub_vacancies_organisation_idx on public.konnecthub_vacancies(organisation_id,department);
create index if not exists konnecthub_vacancy_applications_vacancy_status_idx
 on public.konnecthub_vacancy_applications(vacancy_id,status,created_at desc);
comment on column public.konnecthub_vacancy_applications.cv_url is
 'Private konnecthub-vacancies object path only; never store or expose a public URL.';
comment on column public.konnecthub_vacancies.organisation is
 'Legacy organisation code retained for WhatsApp/PDF compatibility; organisation_id is the canonical FK.';
alter table public.konnecthub_organisations enable row level security;
alter table public.konnecthub_vacancies enable row level security;
alter table public.konnecthub_vacancy_applications enable row level security;
revoke all on public.konnecthub_organisations,public.konnecthub_vacancies,public.konnecthub_vacancy_applications from public,anon,authenticated;
grant select,insert,update,delete on public.konnecthub_organisations,public.konnecthub_vacancies,public.konnecthub_vacancy_applications to service_role;
create or replace function public.konnecthub_touch_updated_at()
returns trigger language plpgsql set search_path=public,pg_temp as $fn$
begin new.updated_at:=now(); return new; end $fn$;
drop trigger if exists trg_konnecthub_organisations_updated_at on public.konnecthub_organisations;
create trigger trg_konnecthub_organisations_updated_at before update on public.konnecthub_organisations
 for each row execute function public.konnecthub_touch_updated_at();
drop trigger if exists trg_konnecthub_vacancies_updated_at on public.konnecthub_vacancies;
create trigger trg_konnecthub_vacancies_updated_at before update on public.konnecthub_vacancies
 for each row execute function public.konnecthub_touch_updated_at();
drop trigger if exists trg_konnecthub_applications_updated_at on public.konnecthub_vacancy_applications;
create trigger trg_konnecthub_applications_updated_at before update on public.konnecthub_vacancy_applications
 for each row execute function public.konnecthub_touch_updated_at();
revoke all on function public.konnecthub_touch_updated_at() from public,anon,authenticated;
commit;
