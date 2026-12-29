-- Supplier-specific sale permissions for the three real item-unit levels.
-- Additive only: existing supplier links default to selling the major unit only.
alter table public.erp_supplier_item_links
  add column if not exists sale_unit_level_1_allowed boolean not null default true,
  add column if not exists sale_unit_level_2_allowed boolean not null default false,
  add column if not exists sale_unit_level_3_allowed boolean not null default false;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.erp_supplier_item_links'::regclass
      and conname = 'erp_supplier_item_links_major_sale_unit_required'
  ) then
    alter table public.erp_supplier_item_links
      add constraint erp_supplier_item_links_major_sale_unit_required
      check (sale_unit_level_1_allowed) not valid;
  end if;
end $$;
alter table public.erp_supplier_item_links
  validate constraint erp_supplier_item_links_major_sale_unit_required;

-- At most one active record per unit level for an item.
create unique index if not exists erp_item_units_one_active_row_per_level
  on public.erp_item_units(item_id, unit_level)
  where is_active = true and unit_level is not null;

-- Keep the same public offer contract and append supplier unit permissions.
create or replace view public.erp_supplier_marketplace_offers
with (security_invoker = true) as
select
  s.supplier_id, i.id as item_id, i.item_name, i.category_id, i.brand_id,
  i.base_unit, i.sale_price, i.image_url, i.is_active as item_is_active,
  p.party_name as supplier_name, l.offer_price,
  coalesce(l.min_quantity, 1::numeric) as min_quantity, l.max_quantity,
  p.minimum_invoice, p.maximum_invoice, p.price_policy,
  p.logo_url as supplier_logo_url,
  coalesce(l.sale_unit_level_1_allowed, true) as sale_unit_level_1_allowed,
  coalesce(l.sale_unit_level_2_allowed, false) as sale_unit_level_2_allowed,
  coalesce(l.sale_unit_level_3_allowed, false) as sale_unit_level_3_allowed
from public.erp_supplier_item_settings s
join public.erp_parties p
  on p.id = s.supplier_id and p.company_id = s.company_id
 and p.party_kind in ('supplier', 'both') and p.is_active = true
 and p.show_in_app = true
join public.erp_items i
  on i.company_id = s.company_id and i.is_active = true
 and i.show_in_app = true
 and exists (
   select 1 from public.erp_item_categories c
   where c.id = i.category_id and c.company_id = i.company_id
     and c.is_active = true and c.show_in_app = true
 )
left join public.erp_supplier_item_links l
  on l.company_id = s.company_id and l.supplier_id = s.supplier_id
 and l.item_id = i.id and l.is_active = true
where
  (s.selection_mode = 'all' or l.id is not null or exists (
    select 1 from public.erp_supplier_category_rules r
    where r.company_id = s.company_id and r.supplier_id = s.supplier_id
      and r.category_id = i.category_id
  ))
  and (not coalesce(s.stock_only, false) or exists (
    select 1 from public.erp_v_inventory_item_stock_status st
    where st.company_id = s.company_id and st.item_id = i.id
      and st.quantity_on_hand > 0
  ));

grant select on public.erp_supplier_marketplace_offers to anon, authenticated;

-- Require the mandatory major unit in the same atomic item-create operation.
create or replace function public.erp_create_item_with_units(p_item jsonb, p_units jsonb)
returns table(id uuid, item_code text)
language plpgsql
security invoker
set search_path = public, pg_temp
as $function$
declare
  v_company_id uuid;
  v_item_id uuid;
  v_item_code text;
  v_image_hex text;
begin
  if auth.uid() is null then
    raise exception 'Authentication required' using errcode = '28000';
  end if;
  if jsonb_typeof(p_item) <> 'object' or jsonb_typeof(p_units) <> 'array' then
    raise exception 'Invalid item payload or units array' using errcode = '22023';
  end if;
  v_company_id := nullif(p_item->>'company_id','')::uuid;
  if v_company_id is null then
    raise exception 'Company is required' using errcode = '22023';
  end if;
  if not public.erp_user_has_company_role(
    v_company_id,
    array['owner','admin','manager','operator','accountant']::text[]
  ) then
    raise exception 'Insufficient company role to create items' using errcode = '42501';
  end if;
  if nullif(btrim(p_item->>'item_name'),'') is null then
    raise exception 'Item name is required' using errcode = '22023';
  end if;
  if nullif(p_item->>'category_id','') is null then
    raise exception 'Item category is required' using errcode = '22023';
  end if;
  if not exists (
    select 1 from public.erp_item_categories c
    where c.id = (p_item->>'category_id')::uuid
      and c.company_id = v_company_id and c.is_active = true
  ) then
    raise exception 'Selected category is unavailable for this company' using errcode = '23503';
  end if;
  if nullif(p_item->>'brand_id','') is not null and not exists (
    select 1 from public.erp_brands b
    where b.id = (p_item->>'brand_id')::uuid
      and b.company_id = v_company_id and b.is_active = true
  ) then
    raise exception 'Selected brand is unavailable for this company' using errcode = '23503';
  end if;
  if jsonb_array_length(p_units) < 1 or jsonb_array_length(p_units) > 3 then
    raise exception 'An item must define between one and three unit levels' using errcode = '22023';
  end if;
  if not exists (
    select 1 from jsonb_to_recordset(p_units) as u(unit_level smallint)
    where u.unit_level = 1
  ) then
    raise exception 'The major item unit (level 1) is required' using errcode = '22023';
  end if;
  if exists (
    select 1 from jsonb_to_recordset(p_units) as u(
      unit_level smallint, unit_name text, conversion_factor numeric
    )
    where u.unit_level not between 1 and 3
       or nullif(btrim(u.unit_name),'') is null
       or u.conversion_factor is null or u.conversion_factor <= 0
  ) then
    raise exception 'Invalid item unit definition' using errcode = '22023';
  end if;
  if (select count(distinct x.unit_level)
      from jsonb_to_recordset(p_units) as x(unit_level smallint))
     <> jsonb_array_length(p_units) then
    raise exception 'Duplicate or missing unit level' using errcode = '22023';
  end if;
  v_image_hex := nullif(p_item->>'image_data','');
  insert into public.erp_items (
    company_id, item_code, item_name, item_name_en, category_id, brand_id,
    barcode, base_unit, purchase_price, sale_price, tax_rate, reorder_level,
    expiry_tracking, image_data, image_mime_type, image_url, is_active
  ) values (
    v_company_id, '', btrim(p_item->>'item_name'),
    coalesce(p_item->>'item_name_en',''),
    (p_item->>'category_id')::uuid,
    nullif(p_item->>'brand_id','')::uuid,
    nullif(btrim(p_item->>'barcode'),''),
    coalesce(nullif(btrim(p_item->>'base_unit'),''),'وحدة'),
    coalesce(nullif(p_item->>'purchase_price','')::numeric,0),
    coalesce(nullif(p_item->>'sale_price','')::numeric,0),
    coalesce(nullif(p_item->>'tax_rate','')::numeric,0),
    coalesce(nullif(p_item->>'reorder_level','')::numeric,0),
    coalesce((p_item->>'expiry_tracking')::boolean,false),
    case when v_image_hex is null then null
         else decode(replace(v_image_hex, E'\\\\x',''),'hex') end,
    nullif(p_item->>'image_mime_type',''), null, true
  )
  returning erp_items.id, erp_items.item_code into v_item_id, v_item_code;
  insert into public.erp_item_units (
    company_id, item_id, unit_code, unit_name, conversion_factor,
    is_base_unit, is_active, unit_level, inner_quantity, is_implicit, is_selectable
  )
  select v_company_id, v_item_id, u.unit_code, btrim(u.unit_name),
         u.conversion_factor, coalesce(u.is_base_unit,false), true,
         u.unit_level, u.inner_quantity, coalesce(u.is_implicit,false),
         coalesce(u.is_selectable,true)
  from jsonb_to_recordset(p_units) as u(
    unit_code text, unit_name text, conversion_factor numeric,
    is_base_unit boolean, unit_level smallint, inner_quantity numeric,
    is_implicit boolean, is_selectable boolean
  );
  return query select v_item_id, v_item_code;
end;
$function$;

revoke all on function public.erp_create_item_with_units(jsonb,jsonb) from public;
revoke all on function public.erp_create_item_with_units(jsonb,jsonb) from anon;
grant execute on function public.erp_create_item_with_units(jsonb,jsonb) to authenticated;
