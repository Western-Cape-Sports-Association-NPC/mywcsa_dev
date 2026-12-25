-- TEST ONLY — run only in an isolated PERSAL development database.
-- Before running, execute: SET app.persal_seed_test = 'true';
-- The known test encryption passphrase below is not a production secret and must never be reused.
begin;

do $guard$
begin
  if current_setting('app.persal_seed_test',true) is distinct from 'true' then
    raise exception 'Refusing PERSAL test seed. Set app.persal_seed_test=true only in an isolated development database.';
  end if;
end
$guard$;

create extension if not exists pgcrypto with schema extensions;
alter table public.persal_payroll_runs add column if not exists is_test boolean not null default false;
alter table public.persal_payslips add column if not exists is_test boolean not null default false;

create temporary table _persal_test_people (
  n integer primary key,
  id_number text not null,
  initiative text not null,
  staff_category text not null,
  post_no text not null
) on commit drop;

insert into _persal_test_people values
 (1,'9001011000006','WCSA','WCG_SECONDED','POST-00001'),
 (2,'9101011001002','WCSA','WCG_SECONDED','POST-00002'),
 (3,'9201011002008','WCSA','WCG_SECONDED','POST-00003'),
 (4,'9301011003004','IKM','WCG_SECONDED','POST-00004'),
 (5,'9401011004000','IKM','WCG_SECONDED','POST-00005'),
 (6,'9501011005004','WCDA','WCG_SECONDED','POST-00006'),
 (7,'9601016000008','WCDA','WCSA_APPOINTED','POST-00007'),
 (8,'9701016001004','WCOB','WCSA_APPOINTED','POST-00008'),
 (9,'9801016002000','WCOB','WCSA_APPOINTED','POST-00009'),
 (10,'9901016003006','WCSSA','WCSA_APPOINTED','POST-00010'),
 (11,'0001016004002','WCSSA','WCSA_APPOINTED','POST-00011'),
 (12,'0101016005007','WCSSA','WCSA_APPOINTED','POST-00012');

do $luhn$
begin
 if exists(select 1 from _persal_test_people where right(id_number,1)::integer <> public.persal_luhn_check_digit(left(id_number,12))) then
   raise exception 'Test ID seed failed the Luhn check';
 end if;
end
$luhn$;

insert into public.persal_units(code,name,initiative,active)
values
 ('TST-WCSA','Test WCSA Unit','WCSA',true),
 ('TST-IKM','Test IKM Unit','IKM',true),
 ('TST-WCDA','Test WCDA Unit','WCDA',true),
 ('TST-WCOB','Test WCOB Unit','WCOB',true),
 ('TST-WCSSA','Test WCSSA Unit','WCSSA',true)
on conflict(code) do nothing;

insert into public.persal_salary_levels(level,notch,annual_cents,effective_from)
select n,1,0,'2027-01-01'::date from generate_series(1,16) n
on conflict(level,notch,effective_from) do nothing;

insert into public.persal_posts(post_no,title,unit_id,level,funded,status)
select 'POST-'||lpad(g::text,5,'0'),
       'Test Post '||lpad(g::text,2,'0'),
       u.id,
       ((g-1)%16)+1,
       true,
       case when g<=12 then 'filled' else 'vacant' end
from generate_series(1,20) g
join public.persal_units u on u.code=case
  when g<=3 then 'TST-WCSA'
  when g<=5 then 'TST-IKM'
  when g<=7 then 'TST-WCDA'
  when g<=9 then 'TST-WCOB'
  else 'TST-WCSSA' end
on conflict(post_no) do nothing;

insert into public.persal_employees(
  persal_number,first_name,last_name,division,post_title,employment_status,start_date,approved_at,
  title,initials,id_number_enc,id_last4,date_of_birth,gender,disability,citizenship,
  email,cell_e164,is_test
)
select
  (59990000+p.n)::text,
  'Test',
  'Employee '||lpad(p.n::text,2,'0'),
  p.initiative,
  'Test Post '||lpad(p.n::text,2,'0'),
  'active',
  '2027-01-01'::date,
  now(),
  'Mx',
  'TE',
  extensions.pgp_sym_encrypt(p.id_number,'PERSAL-TEST-ONLY-DO-NOT-USE'),
  right(p.id_number,4),
  case when substring(p.id_number,1,2)::integer>=50
       then to_date('19'||substring(p.id_number,1,6),'YYYYMMDD')
       else to_date('20'||substring(p.id_number,1,6),'YYYYMMDD') end,
  case when substring(p.id_number,7,4)::integer<5000 then 'female' else 'male' end,
  false,
  case when substring(p.id_number,11,1)='0' then 'SA citizen' else 'permanent resident' end,
  'test.employee'||lpad(p.n::text,2,'0')||'@example.invalid',
  '+278200000'||lpad(p.n::text,2,'0'),
  true
from _persal_test_people p
on conflict(persal_number) do nothing;

insert into public.persal_appointments(
 employee_id,post_id,appointment_type,staff_category,start_date,end_date,level,notch,status,approved_at
)
select e.id,po.id,'permanent',t.staff_category,'2027-01-01'::date,null,po.level,1,'approved',now()
from _persal_test_people t
join public.persal_employees e on e.email='test.employee'||lpad(t.n::text,2,'0')||'@example.invalid' and e.is_test
join public.persal_posts po on po.post_no=t.post_no
where not exists(select 1 from public.persal_appointments a where a.employee_id=e.id and a.post_id=po.id and a.status='approved');

insert into public.persal_employee_pay_items(employee_id,pay_item_id,amount_cents,start_date)
select e.id,pi.id,0,'2027-01-01'::date
from public.persal_employees e
join public.persal_pay_items pi on pi.code='0347'
where e.is_test
and not exists(select 1 from public.persal_employee_pay_items epi where epi.employee_id=e.id and epi.pay_item_id=pi.id and epi.start_date='2027-01-01');

insert into public.persal_payroll_runs(run_no,period,pay_date,cut_off_date,status,is_test)
values('PR-202701-01','202701','2027-01-25'::date,'2027-01-15'::date,'calculated',true)
on conflict(run_no) do update set is_test=true;

insert into public.persal_payslips(payslip_no,run_id,employee_id,gross_cents,deductions_cents,net_cents,lines,status,is_test)
select
 'PS-'||rtrim(e.persal_no)||'-202701',
 r.id,e.id,0,0,0,
 jsonb_build_array(jsonb_build_object('code','0347','name','BASIC SALARY','kind','earning','amount_cents',0,'test',true)),
 'draft',true
from public.persal_employees e
cross join public.persal_payroll_runs r
where e.is_test and r.run_no='PR-202701-01'
on conflict(payslip_no) do nothing;

commit;
