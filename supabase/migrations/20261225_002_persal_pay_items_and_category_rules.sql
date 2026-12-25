-- WCSA PERSAL Book v2.0 — fixed pay-item catalogue and staff-category controls.
-- Tax treatment remains unset until Finance approves the applicable SARS settings.
begin;

alter table public.persal_pay_items
  alter column taxable drop not null,
  alter column taxable drop default,
  alter column uif_applicable drop not null,
  alter column uif_applicable drop default,
  add column if not exists metadata jsonb not null default '{}'::jsonb,
  drop constraint if exists persal_pay_items_no_prohibited_deductions;
alter table public.persal_pay_items
  add constraint persal_pay_items_no_prohibited_deductions
  check (
    lower(name) not in ('membership','umgalelo','peeletso','meputso')
    and lower(name) not like '%loan%'
  );

insert into public.persal_pay_items(code,name,kind,metadata) values
 ('0347','BASIC SALARY','earning',jsonb_build_object('benefit_group','Salary schedule','eligibility','All staff')),
 ('0582','TRANSPORT MONEY','earning',jsonb_build_object('benefit_group','04 Allowances','eligibility','Authorised staff')),
 ('0716','CELLPHONE ALLOWANCE','earning',jsonb_build_object('benefit_group','04 Mobile/Data','eligibility','Authorised staff')),
 ('0928','SUBSISTENCE & TRAVEL','earning',jsonb_build_object('benefit_group','04 Allowances','eligibility','Authorised duties')),
 ('0153','STANDBY ALLOWANCE','earning',jsonb_build_object('benefit_group','04 Allowances','eligibility','Authorised staff')),
 ('0469','ACTING ALLOWANCE','earning',jsonb_build_object('benefit_group','04 Allowances','eligibility','Acting in a higher post')),
 ('0674','OVERTIME','earning',jsonb_build_object('benefit_group','04 Allowances','eligibility','Approved overtime')),
 ('0193','TAX RSA','deduction',jsonb_build_object('provider','South African Revenue Service (PAYE)','basis','Tax calculation','eligibility','Applicable employees')),
 ('0428','UIF','deduction',jsonb_build_object('provider','Unemployment Insurance Fund','basis','Employee and employer contributions','eligibility','All employees; statutory')),
 ('0874','GEPF PENSION','deduction',jsonb_build_object('provider','Government Employees Pension Fund','basis','Fund contribution','eligibility','WCG seconded')),
 ('0861','MOMENTUM RETIREMENT','deduction',jsonb_build_object('provider','Momentum FundsAtWork','basis','Selected contribution','eligibility','WCSA appointed, enrolled')),
 ('0915','SANLAM UMBRELLA','deduction',jsonb_build_object('provider','Sanlam Umbrella Fund','basis','Selected contribution','eligibility','WCSA appointed, enrolled')),
 ('0659','GEMS MEDICAL AID','deduction',jsonb_build_object('provider','Government Employees Medical Scheme','basis','Selected option','eligibility','WCG seconded')),
 ('0738','MOMENTUM MEDICAL','deduction',jsonb_build_object('provider','Momentum Medical Scheme','basis','Selected option','eligibility','WCSA appointed, enrolled')),
 ('0627','BESTMED MEDICAL','deduction',jsonb_build_object('provider','Bestmed','basis','Selected option','eligibility','WCSA appointed, enrolled')),
 ('0943','BONITAS MEDICAL','deduction',jsonb_build_object('provider','Bonitas Medical Fund','basis','Selected option','eligibility','WCSA appointed, enrolled')),
 ('0316','GROUP LIFE','deduction',jsonb_build_object('provider','Momentum Corporate','basis','Group premium','eligibility','Approved employees')),
 ('0489','DISABILITY COVER','deduction',jsonb_build_object('provider','Discover Group Risk — spelling to confirm (Discovery?)','basis','Group premium','eligibility','Approved employees')),
 ('0264','CRITICAL ILLNESS','deduction',jsonb_build_object('provider','Sanlam Group Risk','basis','Group premium','eligibility','Approved employees')),
 ('0552','FUNERAL COVER','deduction',jsonb_build_object('provider','Fedgroup','basis','Selected cover','eligibility','Enrolled employees')),
 ('0991','SALARY RECOVERY','deduction',jsonb_build_object('provider','WCSA Finance & Billing','basis','Approved instalment','eligibility','Affected employees')),
 ('0805','LEGAL / MAINTENANCE','deduction',jsonb_build_object('provider','Court / applicable authority','basis','Ordered amount','eligibility','Affected employees'))
on conflict(code) do nothing;

alter table public.persal_employee_pay_items
  add column if not exists authority_path text,
  add column if not exists exception_approval_id uuid references public.persal_approvals(id) on delete restrict;

create or replace function public.persal_validate_employee_pay_item()
returns trigger language plpgsql set search_path=''
as $fn$
declare
  v_code text;
  v_name text;
  v_kind text;
  v_category text;
  v_exception_ok boolean := false;
begin
  select code,name,kind into v_code,v_name,v_kind
  from public.persal_pay_items where id=new.pay_item_id and active=true;
  if v_code is null then raise exception 'Pay item is unavailable'; end if;

  if lower(v_name) in ('membership','umgalelo','peeletso','meputso') or lower(v_name) like '%loan%' then
    raise exception 'This deduction is prohibited by the PERSAL standard';
  end if;

  if v_kind='deduction' and v_code not in ('0193','0428') and coalesce(new.authority_path,'')='' then
    raise exception 'A signed scheme form, court order or recovery agreement is required in the private PERSAL documents bucket';
  end if;

  select a.staff_category into v_category
  from public.persal_appointments a
  where a.employee_id=new.employee_id and a.status='approved'
    and a.start_date<=new.start_date and (a.end_date is null or a.end_date>=new.start_date)
  order by a.start_date desc limit 1;
  if v_category is null then raise exception 'An approved appointment and staff category are required before assigning a pay item'; end if;

  if (v_category='WCSA_APPOINTED' and v_code in ('0874','0659'))
     or (v_category='WCG_SECONDED' and v_code in ('0861','0915','0738','0627','0943')) then
    if new.exception_approval_id is not null then
      select exists(
        select 1
        from public.persal_approvals a
        join public.persal_user_roles r on r.access_id=a.decided_by and r.active and r.role='persal_admin'
        where a.id=new.exception_approval_id
          and a.entity='persal_employee'
          and a.entity_id=new.employee_id
          and a.action='deduction_exception:'||v_code
          and a.decision='approved'
      ) into v_exception_ok;
    end if;
    if not v_exception_ok then
      raise exception 'This pension or medical deduction conflicts with the employee category; a PERSAL Admin exception approval is required';
    end if;
  end if;
  return new;
end
$fn$;
revoke all on function public.persal_validate_employee_pay_item() from public,anon,authenticated;
drop trigger if exists trg_persal_validate_employee_pay_item on public.persal_employee_pay_items;
create trigger trg_persal_validate_employee_pay_item
before insert or update on public.persal_employee_pay_items
for each row execute function public.persal_validate_employee_pay_item();

-- The 2027 UIF rates and the statutory minimum retention period are effective-dated settings.
insert into public.persal_settings(key,value,effective_from) values
 ('uif_employee_rate','0.01'::jsonb,'2027-01-01'),
 ('uif_employer_rate','0.01'::jsonb,'2027-01-01'),
 ('payroll_retention_years','5'::jsonb,'2027-01-01')
on conflict(key,effective_from) do nothing;

commit;
