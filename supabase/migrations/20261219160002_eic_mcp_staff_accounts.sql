-- Permit only the two explicitly approved EIC developer identities in addition to WCSA staff addresses.
alter table public.govapps_staff_password_accounts
  drop constraint if exists govapps_staff_password_accounts_email_check;
alter table public.govapps_staff_password_accounts
  add constraint govapps_staff_password_accounts_email_check
  check (
    email = lower(trim(email))
    and (
      email ~ '^[^ @]+@wcsports[.]co[.]za$'
      or email in ('wcsa.developers@westerncape.gov.za','ega.einnovation@westerncape.gov.za')
    )
  );

create or replace function public.govapps_staff_create_password_account(
 p_actor text,p_email text,p_display_name text,p_temporary_password text
) returns table(account_email text,account_display_name text)
language plpgsql security definer set search_path='' as $$
declare ar text; normalized_email text := lower(trim(p_email));
begin
 select role into ar from public.govapps_control_operators where email=lower(trim(p_actor)) and active;
 if ar not in ('director','einnovation','ict') or ar is null then
   raise exception 'ICT Directorate/e-Innovation access required' using errcode='42501';
 end if;
 if not (
   normalized_email ~ '^[^[:space:]@]+@wcsports[.]co[.]za$'
   or normalized_email in ('wcsa.developers@westerncape.gov.za','ega.einnovation@westerncape.gov.za')
 ) or length(trim(coalesce(p_display_name,''))) not between 2 and 120
   or length(coalesce(p_temporary_password,'')) not between 18 and 128 then
   raise exception 'Invalid staff account details' using errcode='22023';
 end if;
 insert into public.govapps_staff_password_accounts(email,display_name,password_hash,created_by)
 values(normalized_email,trim(p_display_name),
  extensions.crypt(p_temporary_password,extensions.gen_salt('bf',12)),lower(trim(p_actor)));
 insert into public.govapps_control_audit(actor_email,action,detail)
 values(lower(trim(p_actor)),'staff_fallback_account_created',
   jsonb_build_object('email',normalized_email,'method','separate staff password (forced rotation)'));
 return query select normalized_email,trim(p_display_name);
end $$;
revoke all on function public.govapps_staff_create_password_account(text,text,text,text) from public, anon, authenticated;
grant execute on function public.govapps_staff_create_password_account(text,text,text,text) to service_role;
