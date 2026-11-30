begin;

-- Canonical activity identifiers: Act01 ... Act99.
-- Keep UUIDs stable and migrate every dependent activity_code in the same transaction.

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
      if new.code !~ '^Act[0-9]{2}$' then
        raise exception 'كود النشاط الجديد يجب أن يكون Act متبوعًا برقمين';
      end if;
      return new;
    end if;
    if new.code is distinct from old.code then
      raise exception 'كود النشاط يتم توليده تلقائيًا ولا يقبل التعديل اليدوي';
    end if;
    return new;
  end if;

  -- Preserve an existing canonical code as the ON CONFLICT target for catalog upserts.
  if new.code ~ '^Act[0-9]{2}
  select coalesce(max(substring(code from 4)::integer),0)+1 into v_next
  from public.activity_types where code ~ '^Act[0-9]{2}$';
  if v_next > 99 then
    raise exception 'انتهت خانات أكواد الأنشطة؛ الحد الأقصى 99 نشاطًا';
  end if;
  new.code := 'Act' || lpad(v_next::text,2,'0');
  return new;
end;
$function$;

create or replace function public.erp_normalize_activity_reference()
returns trigger
language plpgsql
set search_path to 'public'
as $function$
begin
  if new.activity_code ~ '^ACT[0-9]{2}$' then
    new.activity_code := 'Act' || substring(new.activity_code from 4);
  elsif new.activity_code ~ '^[0-9]{2}$' then
    new.activity_code := 'Act' || new.activity_code;
  end if;
  if new.activity_code is null or new.activity_code !~ '^Act[0-9]{2}$'
     or not exists (select 1 from public.activity_types a where a.code=new.activity_code) then
    raise exception 'كود النشاط المرتبط يجب أن يكون Act متبوعًا برقمين من دليل الأنشطة';
  end if;
  return new;
end;
$function$;

create or replace function public.erp_item_category_inherit_activity()
returns trigger
language plpgsql
security definer
set search_path to 'public'
set row_security = 'off'
as $function$
declare
  v_parent_company uuid;
  v_parent_activity text;
begin
  if new.parent_id is null then
    if new.activity_code is null or new.activity_code !~ '^Act[0-9]{2}$'
       or not exists (select 1 from public.activity_types a where a.code=new.activity_code) then
      raise exception 'اختر نشاطًا صحيحًا؛ كود النشاط هو Act متبوعًا برقمين';
    end if;
    return new;
  end if;

  select p.company_id,p.activity_code into v_parent_company,v_parent_activity
  from public.erp_item_categories p where p.id=new.parent_id;
  if not found then raise exception 'الفئة الأم المحددة غير موجودة'; end if;
  if v_parent_company is distinct from new.company_id then
    raise exception 'الفئة الأم يجب أن تتبع الشركة نفسها';
  end if;
  if v_parent_activity is null or v_parent_activity !~ '^Act[0-9]{2}$' then
    raise exception 'كود نشاط الفئة الأم غير صالح';
  end if;
  new.activity_code := v_parent_activity;
  return new;
end;
$function$;

create or replace function public.erp_item_categories_validate_tree_and_code()
returns trigger
language plpgsql
security definer
set search_path to ''
set row_security to 'off'
as $function$
declare
  v_parent_code text;
  v_parent_parent uuid;
  v_base text;
  v_rank integer;
  v_lock text;
  v_generate boolean := false;
begin
  if tg_op = 'INSERT' then
    v_generate := true;
  else
    if new.company_id is distinct from old.company_id then
      raise exception 'لا يمكن نقل الفئة إلى شركة أخرى؛ كودها مرتبط بالشركة';
    end if;
    if new.parent_id is distinct from old.parent_id
       or new.activity_code is distinct from old.activity_code then
      v_generate := true;
    elsif new.category_code is distinct from old.category_code then
      if new.category_code is null or btrim(new.category_code) = '' then
        v_generate := true;
      else
        raise exception 'كود الفئة يتم توليده تلقائيًا ولا يقبل التعديل اليدوي';
      end if;
    else
      return new;
    end if;
  end if;

  if new.parent_id is null then
    if new.activity_code is null or new.activity_code !~ '^Act[0-9]{2}$'
       or not exists (select 1 from public.activity_types a where a.code=new.activity_code) then
      raise exception 'كود النشاط يجب أن يكون Act ورقمين صحيحين من دليل الأنشطة';
    end if;
    v_base := substring(new.activity_code from 4);
  else
    select p.category_code,p.parent_id into v_parent_code,v_parent_parent
    from public.erp_item_categories p
    where p.id=new.parent_id and p.company_id=new.company_id;
    if not found then raise exception 'الفئة الأم المحددة غير موجودة أو لا تتبع الشركة نفسها'; end if;
    if v_parent_parent is not null and exists (
      select 1 from public.erp_item_categories gp
      where gp.id=v_parent_parent and gp.parent_id is not null
    ) then
      raise exception 'يسمح بثلاثة مستويات فقط: رئيسية وفرعية وثانوية';
    end if;
    v_base := v_parent_code;
  end if;

  if v_base is null or v_base !~ '^[0-9]{2,6}$' then
    raise exception 'تعذر تكوين الجزء الموروث من كود الفئة';
  end if;

  v_lock := new.company_id::text || ':category:' ||
    coalesce(new.parent_id::text,new.activity_code);
  perform pg_advisory_xact_lock(hashtextextended(v_lock,0));

  select coalesce(max(right(c.category_code,2)::integer),0)+1 into v_rank
  from public.erp_item_categories c
  where c.company_id = new.company_id
    and c.parent_id is not distinct from new.parent_id
    and c.id is distinct from new.id
    and c.category_code ~ ('^' || v_base || '[0-9]{2}$');

  if v_rank > 99 then raise exception 'تجاوز عدد الفئات التابعة الحد الأقصى 99'; end if;
  new.category_code := v_base || lpad(v_rank::text,2,'0');
  return new;
end;
$function$;

-- Enable the narrowly-scoped, trigger-guarded migration of issued activity codes.
select set_config('silsila.allow_activity_recode','on',true);

update public.activity_types
set code = 'Act' || substring(code from 4)
where code ~ '^ACT[0-9]{2}$';

update public.erp_brands
set activity_code = 'Act' || substring(activity_code from 4)
where activity_code ~ '^ACT[0-9]{2}$';

update public.erp_brand_groups
set activity_code = 'Act' || substring(activity_code from 4)
where activity_code ~ '^ACT[0-9]{2}$';

update public.erp_item_categories
set activity_code = 'Act' || substring(activity_code from 4)
where activity_code ~ '^ACT[0-9]{2}$';

update public.erp_item_unit_catalog
set activity_code = 'Act' || substring(activity_code from 4)
where activity_code ~ '^ACT[0-9]{2}$';

update public.erp_app_assets
set activity_code = 'Act' || substring(activity_code from 4)
where activity_code ~ '^ACT[0-9]{2}$';

update public.erp_program_policies
set policy_value = jsonb_set(policy_value::jsonb, '{types,activity,prefix}', '"Act"'::jsonb)::text,
    updated_at = now()
where policy_key = 'code_generation_registry'
  and left(policy_value,1)='{';

update public.erp_program_policies
set policy_value = 'Act + رقمان متتاليان؛ توليد تلقائي حسب الترتيب: Act01، Act02، Act03 ... حتى Act99. الكود للعرض فقط ولا يقبل التعديل اليدوي.',
    updated_at = now()
where policy_key = 'activity_code';

commit;

     and exists (select 1 from public.activity_types a where a.code=new.code) then
    return new;
  end if;

  perform pg_advisory_xact_lock(hashtextextended('silsila:activity:act-two-digit',0));
  select coalesce(max(substring(code from 4)::integer),0)+1 into v_next
  from public.activity_types where code ~ '^Act[0-9]{2}$';
  if v_next > 99 then
    raise exception 'انتهت خانات أكواد الأنشطة؛ الحد الأقصى 99 نشاطًا';
  end if;
  new.code := 'Act' || lpad(v_next::text,2,'0');
  return new;
end;
$function$;

create or replace function public.erp_normalize_activity_reference()
returns trigger
language plpgsql
set search_path to 'public'
as $function$
begin
  if new.activity_code ~ '^ACT[0-9]{2}$' then
    new.activity_code := 'Act' || substring(new.activity_code from 4);
  elsif new.activity_code ~ '^[0-9]{2}$' then
    new.activity_code := 'Act' || new.activity_code;
  end if;
  if new.activity_code is null or new.activity_code !~ '^Act[0-9]{2}$'
     or not exists (select 1 from public.activity_types a where a.code=new.activity_code) then
    raise exception 'كود النشاط المرتبط يجب أن يكون Act متبوعًا برقمين من دليل الأنشطة';
  end if;
  return new;
end;
$function$;

create or replace function public.erp_item_category_inherit_activity()
returns trigger
language plpgsql
security definer
set search_path to 'public'
set row_security = 'off'
as $function$
declare
  v_parent_company uuid;
  v_parent_activity text;
begin
  if new.parent_id is null then
    if new.activity_code is null or new.activity_code !~ '^Act[0-9]{2}$'
       or not exists (select 1 from public.activity_types a where a.code=new.activity_code) then
      raise exception 'اختر نشاطًا صحيحًا؛ كود النشاط هو Act متبوعًا برقمين';
    end if;
    return new;
  end if;

  select p.company_id,p.activity_code into v_parent_company,v_parent_activity
  from public.erp_item_categories p where p.id=new.parent_id;
  if not found then raise exception 'الفئة الأم المحددة غير موجودة'; end if;
  if v_parent_company is distinct from new.company_id then
    raise exception 'الفئة الأم يجب أن تتبع الشركة نفسها';
  end if;
  if v_parent_activity is null or v_parent_activity !~ '^Act[0-9]{2}$' then
    raise exception 'كود نشاط الفئة الأم غير صالح';
  end if;
  new.activity_code := v_parent_activity;
  return new;
end;
$function$;

create or replace function public.erp_item_categories_validate_tree_and_code()
returns trigger
language plpgsql
security definer
set search_path to ''
set row_security to 'off'
as $function$
declare
  v_parent_code text;
  v_parent_parent uuid;
  v_base text;
  v_rank integer;
  v_lock text;
  v_generate boolean := false;
begin
  if tg_op = 'INSERT' then
    v_generate := true;
  else
    if new.company_id is distinct from old.company_id then
      raise exception 'لا يمكن نقل الفئة إلى شركة أخرى؛ كودها مرتبط بالشركة';
    end if;
    if new.parent_id is distinct from old.parent_id
       or new.activity_code is distinct from old.activity_code then
      v_generate := true;
    elsif new.category_code is distinct from old.category_code then
      if new.category_code is null or btrim(new.category_code) = '' then
        v_generate := true;
      else
        raise exception 'كود الفئة يتم توليده تلقائيًا ولا يقبل التعديل اليدوي';
      end if;
    else
      return new;
    end if;
  end if;

  if new.parent_id is null then
    if new.activity_code is null or new.activity_code !~ '^Act[0-9]{2}$'
       or not exists (select 1 from public.activity_types a where a.code=new.activity_code) then
      raise exception 'كود النشاط يجب أن يكون Act ورقمين صحيحين من دليل الأنشطة';
    end if;
    v_base := substring(new.activity_code from 4);
  else
    select p.category_code,p.parent_id into v_parent_code,v_parent_parent
    from public.erp_item_categories p
    where p.id=new.parent_id and p.company_id=new.company_id;
    if not found then raise exception 'الفئة الأم المحددة غير موجودة أو لا تتبع الشركة نفسها'; end if;
    if v_parent_parent is not null and exists (
      select 1 from public.erp_item_categories gp
      where gp.id=v_parent_parent and gp.parent_id is not null
    ) then
      raise exception 'يسمح بثلاثة مستويات فقط: رئيسية وفرعية وثانوية';
    end if;
    v_base := v_parent_code;
  end if;

  if v_base is null or v_base !~ '^[0-9]{2,6}$' then
    raise exception 'تعذر تكوين الجزء الموروث من كود الفئة';
  end if;

  v_lock := new.company_id::text || ':category:' ||
    coalesce(new.parent_id::text,new.activity_code);
  perform pg_advisory_xact_lock(hashtextextended(v_lock,0));

  select coalesce(max(right(c.category_code,2)::integer),0)+1 into v_rank
  from public.erp_item_categories c
  where c.company_id = new.company_id
    and c.parent_id is not distinct from new.parent_id
    and c.id is distinct from new.id
    and c.category_code ~ ('^' || v_base || '[0-9]{2}$');

  if v_rank > 99 then raise exception 'تجاوز عدد الفئات التابعة الحد الأقصى 99'; end if;
  new.category_code := v_base || lpad(v_rank::text,2,'0');
  return new;
end;
$function$;

-- Enable the narrowly-scoped, trigger-guarded migration of issued activity codes.
select set_config('silsila.allow_activity_recode','on',true);

update public.activity_types
set code = 'Act' || substring(code from 4)
where code ~ '^ACT[0-9]{2}$';

update public.erp_brands
set activity_code = 'Act' || substring(activity_code from 4)
where activity_code ~ '^ACT[0-9]{2}$';

update public.erp_brand_groups
set activity_code = 'Act' || substring(activity_code from 4)
where activity_code ~ '^ACT[0-9]{2}$';

update public.erp_item_categories
set activity_code = 'Act' || substring(activity_code from 4)
where activity_code ~ '^ACT[0-9]{2}$';

update public.erp_item_unit_catalog
set activity_code = 'Act' || substring(activity_code from 4)
where activity_code ~ '^ACT[0-9]{2}$';

update public.erp_app_assets
set activity_code = 'Act' || substring(activity_code from 4)
where activity_code ~ '^ACT[0-9]{2}$';

update public.erp_program_policies
set policy_value = jsonb_set(policy_value::jsonb, '{types,activity,prefix}', '"Act"'::jsonb)::text,
    updated_at = now()
where policy_key = 'code_generation_registry'
  and left(policy_value,1)='{';

update public.erp_program_policies
set policy_value = 'Act + رقمان متتاليان؛ توليد تلقائي حسب الترتيب: Act01، Act02، Act03 ... حتى Act99. الكود للعرض فقط ولا يقبل التعديل اليدوي.',
    updated_at = now()
where policy_key = 'activity_code';

commit;
