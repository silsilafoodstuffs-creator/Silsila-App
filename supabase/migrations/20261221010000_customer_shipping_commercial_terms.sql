-- Customer and shipping-company commercial terms shared by ZED ERP and Silsila.
-- Additive only: preserve all existing records, RLS policies, and authentication settings.

alter table public.erp_parties
  add column if not exists customer_credit_preference text
    check (customer_credit_preference is null or customer_credit_preference in ('simple_credit','cash_only'));

alter table public.profiles
  add column if not exists minimum_invoice numeric
    check (minimum_invoice is null or minimum_invoice >= 0),
  add column if not exists maximum_invoice numeric
    check (maximum_invoice is null or maximum_invoice >= 0),
  add column if not exists minimum_cartons integer
    check (minimum_cartons is null or minimum_cartons >= 0),
  add column if not exists maximum_cartons integer
    check (maximum_cartons is null or maximum_cartons >= 0),
  add column if not exists customer_credit_preference text
    check (customer_credit_preference is null or customer_credit_preference in ('simple_credit','cash_only'));

alter table public.shipping_companies
  add column if not exists governorate text,
  add column if not exists district text,
  add column if not exists minimum_invoice numeric
    check (minimum_invoice is null or minimum_invoice >= 0),
  add column if not exists maximum_invoice numeric
    check (maximum_invoice is null or maximum_invoice >= 0),
  add column if not exists minimum_cartons integer
    check (minimum_cartons is null or minimum_cartons >= 0),
  add column if not exists maximum_cartons integer
    check (maximum_cartons is null or maximum_cartons >= 0),
  add column if not exists pricing_method text
    check (pricing_method is null or pricing_method in ('fixed_area','by_value','by_cartons'));

create or replace view public.customer_directory as
select p.id,p.full_name,p.activity_type,p.customer_type,p.governorate,p.district,p.account_status,
       p.minimum_invoice,p.maximum_invoice,p.minimum_cartons,p.maximum_cartons,
       p.customer_credit_preference,p.id as rating_profile_id
from public.profiles p
where p.role='customer'
  and p.account_status=any(array['approved','active','مفعل','معتمد']);

create or replace function public.admin_list_shipping_companies_with_terms()
returns table(id uuid,profile_id uuid,name text,phone text,is_active boolean,created_at timestamptz,
 classification text,governorate text,district text,minimum_invoice numeric,maximum_invoice numeric,
 minimum_cartons integer,maximum_cartons integer,pricing_method text)
language plpgsql security definer set search_path to 'public'
as $function$
begin
 if auth.uid() is null or not exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin') then
  raise exception 'هذه العملية متاحة لإدارة النشاط فقط';
 end if;
 return query select sc.id,sc.profile_id,sc.name,sc.phone,sc.is_active,sc.created_at,sc.classification,
  sc.governorate,sc.district,sc.minimum_invoice,sc.maximum_invoice,sc.minimum_cartons,sc.maximum_cartons,sc.pricing_method
 from public.shipping_companies sc order by sc.name limit 500;
end;
$function$;

create or replace function public.admin_save_shipping_company_with_terms(
 p_company_id uuid,p_profile_id uuid,p_name text,p_phone text,p_is_active boolean,p_classification text,
 p_governorate text,p_district text,p_minimum_invoice numeric,p_maximum_invoice numeric,
 p_minimum_cartons integer,p_maximum_cartons integer,p_pricing_method text
) returns jsonb language plpgsql security definer set search_path to 'public'
as $function$
declare v_id uuid;
begin
 if auth.uid() is null or not exists(select 1 from public.profiles p where p.id=auth.uid() and p.role='admin') then
  raise exception 'هذه العملية متاحة لإدارة النشاط فقط';
 end if;
 if nullif(btrim(coalesce(p_name,'')),'') is null then raise exception 'اسم شركة الشحن مطلوب'; end if;
 if (p_minimum_invoice is not null and p_minimum_invoice<0) or (p_maximum_invoice is not null and p_maximum_invoice<0)
  or (p_minimum_cartons is not null and p_minimum_cartons<0) or (p_maximum_cartons is not null and p_maximum_cartons<0) then
  raise exception 'حدود الفاتورة والكراتين لا تقبل قيماً سالبة';
 end if;
 if p_minimum_invoice is not null and p_maximum_invoice is not null and p_minimum_invoice>p_maximum_invoice then
  raise exception 'الحد الأدنى لقيمة الفاتورة يتجاوز الحد الأقصى';
 end if;
 if p_minimum_cartons is not null and p_maximum_cartons is not null and p_minimum_cartons>p_maximum_cartons then
  raise exception 'الحد الأدنى للكراتين يتجاوز الحد الأقصى';
 end if;
 if p_pricing_method is not null and p_pricing_method not in ('fixed_area','by_value','by_cartons') then raise exception 'طريقة احتساب الشحن غير صحيحة'; end if;
 if p_profile_id is not null and not exists(select 1 from public.profiles p where p.id=p_profile_id and p.role='shipping_company') then
  raise exception 'يجب ربط شركة الشحن بحساب من نوع شركة شحن';
 end if;
 if p_company_id is not null then
  update public.shipping_companies set profile_id=p_profile_id,name=btrim(p_name),phone=nullif(btrim(coalesce(p_phone,'')),''),
   is_active=coalesce(p_is_active,true),classification=nullif(btrim(coalesce(p_classification,'')),''),
   governorate=nullif(btrim(coalesce(p_governorate,'')),''),district=nullif(btrim(coalesce(p_district,'')),''),
   minimum_invoice=p_minimum_invoice,maximum_invoice=p_maximum_invoice,minimum_cartons=p_minimum_cartons,
   maximum_cartons=p_maximum_cartons,pricing_method=p_pricing_method where id=p_company_id returning id into v_id;
 end if;
 if v_id is null and p_profile_id is not null then
  insert into public.shipping_companies(profile_id,name,phone,is_active,classification,governorate,district,minimum_invoice,maximum_invoice,minimum_cartons,maximum_cartons,pricing_method)
  values(p_profile_id,btrim(p_name),nullif(btrim(coalesce(p_phone,'')),''),coalesce(p_is_active,true),nullif(btrim(coalesce(p_classification,'')),''),
   nullif(btrim(coalesce(p_governorate,'')),''),nullif(btrim(coalesce(p_district,'')),''),p_minimum_invoice,p_maximum_invoice,p_minimum_cartons,p_maximum_cartons,p_pricing_method)
  on conflict(profile_id) where profile_id is not null do update set name=excluded.name,phone=excluded.phone,is_active=excluded.is_active,
   classification=excluded.classification,governorate=excluded.governorate,district=excluded.district,minimum_invoice=excluded.minimum_invoice,
   maximum_invoice=excluded.maximum_invoice,minimum_cartons=excluded.minimum_cartons,maximum_cartons=excluded.maximum_cartons,pricing_method=excluded.pricing_method
  returning id into v_id;
 end if;
 if v_id is null then
  insert into public.shipping_companies(name,phone,is_active,classification,governorate,district,minimum_invoice,maximum_invoice,minimum_cartons,maximum_cartons,pricing_method)
  values(btrim(p_name),nullif(btrim(coalesce(p_phone,'')),''),coalesce(p_is_active,true),nullif(btrim(coalesce(p_classification,'')),''),
   nullif(btrim(coalesce(p_governorate,'')),''),nullif(btrim(coalesce(p_district,'')),''),p_minimum_invoice,p_maximum_invoice,p_minimum_cartons,p_maximum_cartons,p_pricing_method)
  returning id into v_id;
 end if;
 return (select to_jsonb(sc) from public.shipping_companies sc where sc.id=v_id);
end;
$function$;
