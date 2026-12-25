-- WCSA PERSAL Book v2.0 — audit minimisation.
-- Keep the fact of every change while ensuring audit payloads never store salaries,
-- identity numbers, bank details, contact data, payslip values, or credentials.
begin;

alter table public.persal_audit_log add column if not exists changed_columns text[];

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
  v_changed_columns text[];
begin
  if tg_op='DELETE' then v_before:=to_jsonb(old); v_after:=null;
  elsif tg_op='UPDATE' then v_before:=to_jsonb(old); v_after:=to_jsonb(new);
  else v_before:=null; v_after:=to_jsonb(new); end if;

  v_actor_text:=coalesce(nullif(current_setting('app.persal_actor_id',true),''),
    v_after->>'updated_by',v_after->>'created_by',v_after->>'approved_by',v_after->>'decided_by',
    v_before->>'updated_by',v_before->>'created_by',v_before->>'approved_by',v_before->>'decided_by');
  if v_actor_text ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' then v_actor:=v_actor_text::uuid; end if;
  v_role:=coalesce(nullif(current_setting('app.persal_role',true),''),'system');
  v_row_id:=coalesce(v_after->>'id',v_before->>'id',v_after->>'persal_no',v_before->>'persal_no',v_after->>'persal_number',v_before->>'persal_number');

  select array_agg(k order by k) into v_changed_columns
  from (
    select coalesce(a.key,b.key) as k
    from jsonb_each(coalesce(v_after,'{}'::jsonb)) a
    full join jsonb_each(coalesce(v_before,'{}'::jsonb)) b using(key)
    where a.value is distinct from b.value
  ) changes;

  -- Never persist values for PII, financial amounts, case payloads, or credentials.
  if v_before is not null then
    v_before:=v_before-array[
      'id_number_enc','id_last4','passport_no_enc','account_no_enc','account_last4',
      'email','cell_e164','address','social_services_uid','first_name','last_name','title','initials',
      'bank_name','amount_cents','annual_cents','gross_cents','deductions_cents','net_cents',
      'annual_salary','gross','deductions','net','salary','rate','value','formula','lines','fields',
      'token','access_token','refresh_token','secret','password','api_key'
    ];
  end if;
  if v_after is not null then
    v_after:=v_after-array[
      'id_number_enc','id_last4','passport_no_enc','account_no_enc','account_last4',
      'email','cell_e164','address','social_services_uid','first_name','last_name','title','initials',
      'bank_name','amount_cents','annual_cents','gross_cents','deductions_cents','net_cents',
      'annual_salary','gross','deductions','net','salary','rate','value','formula','lines','fields',
      'token','access_token','refresh_token','secret','password','api_key'
    ];
  end if;

  insert into public.persal_audit_log(actor,role,table_name,row_id,action,"before","after",ip,changed_columns)
  values(v_actor,v_role,tg_table_name,v_row_id,tg_op,v_before,v_after,null,v_changed_columns);
  if tg_op='DELETE' then return old; end if;
  return new;
end
$fn$;
revoke all on function public.persal_audit_row() from public,anon,authenticated;

commit;
