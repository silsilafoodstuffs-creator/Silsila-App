begin;

-- Canonical activity codes are two digits (01..99). Existing foreign keys
-- from brand/group activity_code use ON UPDATE CASCADE.
update public.activity_types
set code = lpad(sort_order::text, 2, '0')
where code ~ '^ACT[0-9]{3}$'
  and sort_order between 1 and 99;

create or replace function public.erp_assign_activity_code()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare v_next integer;
begin
  if tg_op = 'UPDATE' then
    if new.code is distinct from old.code then
      raise exception 'كود النشاط يتم توليده تلقائيًا ولا يقبل التعديل اليدوي';
    end if;
    return new;
  end if;

  -- Permit UPSERT to target an existing canonical code; unused manual codes
  -- are ignored and replaced by the next database-generated identifier.
  if new.code ~ '^[0-9]{2}$'
     and exists (select 1 from public.activity_types a where a.code = new.code) then
    return new;
  end if;

  perform pg_advisory_xact_lock(hashtextextended('silsila:activity:two-digit', 0));
  select coalesce(max(code::integer), 0) + 1 into v_next
  from public.activity_types where code ~ '^[0-9]{2}$';
  if v_next > 99 then raise exception 'انتهت خانات أكواد الأنشطة؛ الحد الأقصى 99 نشاطًا'; end if;
  new.code := lpad(v_next::text, 2, '0');
  return new;
end;
$function$;

drop trigger if exists activity_types_auto_code on public.activity_types;
create trigger activity_types_auto_code
before insert or update of code on public.activity_types
for each row execute function public.erp_assign_activity_code();

update public.erp_program_policies p
set policy_value = jsonb_set(
  jsonb_set(
    case when left(p.policy_value,1)='{' then p.policy_value::jsonb else '{}'::jsonb end,
    '{types,activity}',
    '{"prefix":"","digits":2,"automatic":true,"composite":false}'::jsonb,
    true
  ),
  '{types,category}',
  '{"prefix":"","digits":2,"automatic":true,"composite":true,"hierarchy_levels":3,"inherits_activity":true}'::jsonb,
  true
)::text,
updated_at = now()
where p.policy_key = 'code_generation_registry' and left(p.policy_value,1)='{';

update public.erp_program_policies p
set policy_value = jsonb_set(p.policy_value::jsonb,'{automatic}','true'::jsonb,true)::text,
updated_at = now()
where p.policy_key in ('category_code.main','category_code.sub','category_code.secondary','brand_code')
  and left(p.policy_value,1)='{';

update public.erp_program_policies p
set policy_value = jsonb_set(p.policy_value::jsonb,'{category_digits}','8'::jsonb,true)::text,
updated_at = now()
where p.policy_key = 'item_code' and left(p.policy_value,1)='{';

alter table public.erp_brands alter column activity_code set default '01';
alter table public.erp_item_categories alter column activity_code set default '01';

create or replace function public.erp_item_category_inherit_activity()
returns trigger
language plpgsql
security definer
set search_path = 'public'
set row_security = 'off'
as $function$
declare v_parent_company uuid; v_parent_activity text;
begin
  if new.parent_id is null then
    if new.activity_code is null or new.activity_code !~ '^[0-9]{2}$'
       or not exists (select 1 from public.activity_types a where a.code = new.activity_code) then
      raise exception 'اختر نشاطًا صحيحًا؛ كود النشاط يتكون من رقمين ويُولد تلقائيًا';
    end if;
    return new;
  end if;

  select p.company_id,p.activity_code into v_parent_company,v_parent_activity
  from public.erp_item_categories p where p.id = new.parent_id;
  if not found then raise exception 'الفئة الأم المحددة غير موجودة'; end if;
  if v_parent_company is distinct from new.company_id then
    raise exception 'الفئة الأم يجب أن تتبع الشركة نفسها';
  end if;
  if v_parent_activity is null or v_parent_activity !~ '^[0-9]{2}$' then
    raise exception 'كود نشاط الفئة الأم غير صالح';
  end if;
  new.activity_code := v_parent_activity;
  return new;
end;
$function$;

drop trigger if exists aaa_erp_item_category_inherit_activity on public.erp_item_categories;
create trigger aaa_erp_item_category_inherit_activity
before insert or update of company_id,parent_id,activity_code
on public.erp_item_categories
for each row execute function public.erp_item_category_inherit_activity();

create or replace function public.erp_item_categories_validate_tree_and_code()
returns trigger
language plpgsql
security definer
set search_path = ''
set row_security = 'off'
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
    if new.activity_code is null or new.activity_code !~ '^[0-9]{2}$'
       or not exists (select 1 from public.activity_types a where a.code = new.activity_code) then
      raise exception 'كود النشاط يجب أن يكون رقمين صحيحين من دليل الأنشطة';
    end if;
    v_base := new.activity_code;
  else
    select p.category_code,p.parent_id into v_parent_code,v_parent_parent
    from public.erp_item_categories p
    where p.id = new.parent_id and p.company_id = new.company_id;
    if not found then raise exception 'الفئة الأم المحددة غير موجودة أو لا تتبع الشركة نفسها'; end if;
    if v_parent_parent is not null and exists (
      select 1 from public.erp_item_categories gp
      where gp.id = v_parent_parent and gp.parent_id is not null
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

create or replace function public.erp_assign_brand_code()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_prefix text;
  v_digits integer;
  v_max bigint;
  v_lock text;
begin
  if tg_op = 'UPDATE' then
    if new.brand_code is distinct from old.brand_code then
      raise exception 'كود البراند يتم توليده تلقائيًا ولا يقبل التعديل اليدوي';
    end if;
    return new;
  end if;

  if new.company_id is null then raise exception 'الشركة مطلوبة لتوليد كود البراند'; end if;
  select c.prefix,c.digits into v_prefix,v_digits
  from public.erp_code_policy_config(new.company_id,'brand','Bra',4) c;
  if v_prefix is null or v_prefix !~ '^[A-Za-z]{3}$' or v_digits <> 4 then
    raise exception 'سياسة تكويد البراند يجب أن تكون بادئة Bra وأربعة أرقام';
  end if;

  if new.is_system = true and new.brand_name = 'بدون علامة تجارية' then
    new.brand_code := v_prefix || '0000';
    return new;
  end if;

  v_lock := new.company_id::text || ':brand:' || v_prefix;
  perform pg_advisory_xact_lock(hashtextextended(v_lock,0));
  select coalesce(max(substring(b.brand_code from (length(v_prefix)+1))::bigint),0)
    into v_max
  from public.erp_brands b
  where b.company_id = new.company_id
    and b.brand_code ~ ('^' || v_prefix || '[0-9]{4}$')
    and b.brand_code <> v_prefix || '0000';

  if v_max >= 9999 then raise exception 'انتهت خانات أكواد البراند؛ الحد الأقصى 9999'; end if;
  new.brand_code := v_prefix || lpad((v_max+1)::text,4,'0');
  return new;
end;
$function$;

drop trigger if exists erp_brands_assign_code on public.erp_brands;
create trigger erp_brands_assign_code
before insert or update of brand_code on public.erp_brands
for each row execute function public.erp_assign_brand_code();

-- Re-parenting or changing an activity/category code propagates new inherited
-- codes down the complete tree, preserving stable UUID relationships.
create or replace function public.erp_propagate_item_category_codes()
returns trigger
language plpgsql
security definer
set search_path = 'public'
set row_security = 'off'
as $function$
begin
  if new.category_code is distinct from old.category_code
     or new.parent_id is distinct from old.parent_id
     or new.activity_code is distinct from old.activity_code then
    update public.erp_item_categories child
    set activity_code = new.activity_code,
        category_code = ''
    where child.parent_id = new.id
      and child.company_id = new.company_id;
  end if;
  return new;
end;
$function$;

drop trigger if exists zzz_erp_item_categories_propagate_code on public.erp_item_categories;
create trigger zzz_erp_item_categories_propagate_code
after update of category_code,parent_id,activity_code
on public.erp_item_categories
for each row execute function public.erp_propagate_item_category_codes();

-- Accept legacy ACT### references from older installed clients, normalize them
-- to two digits, then persist only canonical activity codes.
create or replace function public.erp_assign_activity_code()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare v_next integer; v_legacy text;
begin
  v_legacy := substring(coalesce(new.code,'') from '^ACT0*([0-9]{1,2})
);
  if v_legacy is not null then new.code := lpad(v_legacy,2,'0'); end if;

  if tg_op = 'UPDATE' then
    if new.code is distinct from old.code then
      raise exception 'كود النشاط يتم توليده تلقائيًا ولا يقبل التعديل اليدوي';
    end if;
    return new;
  end if;

  if new.code ~ '^[0-9]{2}

     and exists (select 1 from public.activity_types a where a.code=new.code) then
    return new;
  end if;

  perform pg_advisory_xact_lock(hashtextextended('silsila:activity:two-digit',0));
  select coalesce(max(code::integer),0)+1 into v_next
  from public.activity_types where code ~ '^[0-9]{2}
;
  if v_next > 99 then raise exception 'انتهت خانات أكواد الأنشطة؛ الحد الأقصى 99 نشاطًا'; end if;
  new.code := lpad(v_next::text,2,'0');
  return new;
end;
$function$;

create or replace function public.erp_item_category_inherit_activity()
returns trigger
language plpgsql
security definer
set search_path = 'public'
set row_security = 'off'
as $function$
declare v_parent_company uuid; v_parent_activity text; v_legacy text;
begin
  if new.parent_id is null then
    v_legacy := substring(coalesce(new.activity_code,'') from '^ACT0*([0-9]{1,2})
);
    if v_legacy is not null then new.activity_code := lpad(v_legacy,2,'0'); end if;
    if new.activity_code is null or new.activity_code !~ '^[0-9]{2}

       or not exists (select 1 from public.activity_types a where a.code=new.activity_code) then
      raise exception 'اختر نشاطًا صحيحًا؛ كود النشاط يتكون من رقمين ويُولد تلقائيًا';
    end if;
    return new;
  end if;

  select p.company_id,p.activity_code into v_parent_company,v_parent_activity
  from public.erp_item_categories p where p.id=new.parent_id;
  if not found then raise exception 'الفئة الأم المحددة غير موجودة'; end if;
  if v_parent_company is distinct from new.company_id then
    raise exception 'الفئة الأم يجب أن تتبع الشركة نفسها';
  end if;
  if v_parent_activity is null or v_parent_activity !~ '^[0-9]{2}
 then
    raise exception 'كود نشاط الفئة الأم غير صالح';
  end if;
  new.activity_code := v_parent_activity;
  return new;
end;
$function$;

create or replace function public.erp_normalize_activity_reference()
returns trigger
language plpgsql
set search_path = 'public'
as $function$
declare v_legacy text;
begin
  v_legacy := substring(coalesce(new.activity_code,'') from '^ACT0*([0-9]{1,2})
);
  if v_legacy is not null then new.activity_code := lpad(v_legacy,2,'0'); end if;
  if new.activity_code is null or new.activity_code !~ '^[0-9]{2}

     or not exists (select 1 from public.activity_types a where a.code=new.activity_code) then
    raise exception 'كود النشاط المرتبط يجب أن يكون رقمين من دليل الأنشطة';
  end if;
  return new;
end;
$function$;

drop trigger if exists aaa_erp_brands_normalize_activity on public.erp_brands;
create trigger aaa_erp_brands_normalize_activity
before insert or update of activity_code on public.erp_brands
for each row execute function public.erp_normalize_activity_reference();

drop trigger if exists aaa_erp_brand_groups_normalize_activity on public.erp_brand_groups;
create trigger aaa_erp_brand_groups_normalize_activity
before insert or update of activity_code on public.erp_brand_groups
for each row execute function public.erp_normalize_activity_reference();

commit;
