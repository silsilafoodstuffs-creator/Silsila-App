-- Supplier app catalog visibility: all assigned items or items with positive available stock.
begin;

alter table public.erp_supplier_item_settings
  add column if not exists stock_only boolean not null default false;

create or replace view public.erp_supplier_visible_items
with (security_invoker = true) as
select
  s.company_id, s.supplier_id, i.id as item_id, i.item_code, i.item_name,
  i.category_id, i.brand_id, i.barcode, i.base_unit, i.purchase_price,
  i.sale_price, i.image_url, i.is_active as item_is_active,
  coalesce(l.supplier_item_code, '') as supplier_item_code,
  case
    when coalesce(s.selection_mode, 'selected') = 'all' then 'all'
    when l.id is not null then l.source
    else 'category'
  end as link_source,
  p.party_name as supplier_name, l.offer_price,
  coalesce(l.min_quantity, 1::numeric) as min_quantity, l.max_quantity,
  p.minimum_invoice, p.maximum_invoice, p.price_policy,
  p.logo_url as supplier_logo_url
from public.erp_supplier_item_settings s
join public.erp_parties p
  on p.id = s.supplier_id and p.company_id = s.company_id
 and p.party_kind in ('supplier', 'both') and p.is_active = true
join public.erp_items i on i.company_id = s.company_id
left join public.erp_supplier_item_links l
  on l.company_id = s.company_id and l.supplier_id = s.supplier_id
 and l.item_id = i.id and l.is_active = true
where
  (s.selection_mode = 'all' or l.id is not null or exists (
    select 1 from public.erp_supplier_category_rules r
    where r.company_id = s.company_id and r.supplier_id = s.supplier_id
      and r.category_id = i.category_id
  ))
  and i.is_active = true
  and (not coalesce(s.stock_only, false) or exists (
    select 1 from public.erp_v_inventory_item_stock_status st
    where st.company_id = s.company_id and st.item_id = i.id
      and st.available_quantity > 0
  ));

create or replace view public.erp_supplier_marketplace_offers
with (security_invoker = true) as
select
  s.supplier_id, i.id as item_id, i.item_name, i.category_id, i.brand_id,
  i.base_unit, i.sale_price, i.image_url, i.is_active as item_is_active,
  p.party_name as supplier_name, l.offer_price,
  coalesce(l.min_quantity, 1::numeric) as min_quantity, l.max_quantity,
  p.minimum_invoice, p.maximum_invoice, p.price_policy,
  p.logo_url as supplier_logo_url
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
      and st.available_quantity > 0
  ));

grant select on public.erp_supplier_visible_items, public.erp_supplier_marketplace_offers to authenticated;
commit;
