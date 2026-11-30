-- Restore the ACT prefix for the central activity catalog.
-- Keep activity IDs stable and update all live activity-code references atomically.

create or replace function public.erp_assign_activity_code()
returns trigger
language plpgsql
security definer
set search_path to ''
as $function$
declare
  v_next integer;
begin
  if tg_op = 'UPDATE' then
    if current_setting('silsila.allow_activity_recode', true) = 'on' then
      if new.code !~ '^ACT[0-9]{2}$' then
        raise exception 'كود النشاط الجديد يجب أن يكون ACT متبوعًا برقمين';
      end if;
      return new;
    end if;
    if new.code is distinct from old.code then
      raise exception 'كود النشاط يتم توليده تلقائيًا ولا يقبل التعديل اليدوي';
    end if;
    return new;
  end if;

  perform pg_advisory_xact_lock(hashtextextended('silsila:activity:act-two-digit',0));
  select coalesce(max(substring(code from 4)::integer),0)+1 into v_next
  from public.activity_types where code ~ '^ACT[0-9]{2}$';
  if v_next > 99 then
    raise exception 'انتهت خانات أكواد الأنشطة؛ الحد الأقصى 99 نشاطًا';
  end if;
  new.code := 'ACT' || lpad(v_next::text,2,'0');
  return new;
end;
$function$;

create or replace function public.erp_normalize_activity_reference()
returns trigger
language plpgsql
set search_path to 'public'
as $function$
declare
  v_numeric text;
begin
  v_numeric := substring(coalesce(new.activity_code,'') from '^(?:ACT)?([0-9]{1,2})$');
  if v_numeric is not null then
    new.activity_code := 'ACT' || lpad(v_numeric,2,'0');
  end if;
  if new.activity_code is null or new.activity_code !~ '^ACT[0-9]{2}$'
     or not exists (select 1 from public.activity_types a where a.code=new.activity_code) then
    raise exception 'كود النشاط المرتبط يجب أن يكون ACT متبوعًا برقمين من دليل الأنشطة';
  end if;
  return new;
end;
$function$;

select set_config('silsila.allow_activity_recode','on',true);

update public.activity_types
set code = 'ACT' || lpad(code,2,'0')
where code ~ '^[0-9]{2}$';

update public.erp_brands
set activity_code = 'ACT' || substring(activity_code from '[0-9]{2}$')
where activity_code ~ '^[0-9]{2}$';

update public.erp_brand_groups
set activity_code = 'ACT' || substring(activity_code from '[0-9]{2}$')
where activity_code ~ '^[0-9]{2}$';

update public.erp_item_categories
set activity_code = 'ACT' || substring(activity_code from '[0-9]{2}$')
where activity_code ~ '^[0-9]{2}$';

update public.erp_item_unit_catalog
set activity_code = 'ACT' || substring(activity_code from '[0-9]{2}$')
where activity_code ~ '^[0-9]{2}$';

update public.erp_app_assets
set activity_code = 'ACT' || substring(activity_code from '[0-9]{2}$')
where activity_code ~ '^[0-9]{2}$';

update public.erp_program_policies
set policy_value = jsonb_set(policy_value::jsonb, '{types,activity,prefix}', '"ACT"'::jsonb)::text
where policy_key = 'code_generation_registry';
