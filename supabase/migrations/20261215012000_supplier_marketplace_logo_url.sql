alter table public.erp_parties add column if not exists logo_url text;
create or replace view public.erp_supplier_visible_items
with (security_invoker = true)
as
select s.company_id,
       s.supplier_id,
       i.id as item_id,
       i.item_code,
       i.item_name,
       i.category_id,
       i.brand_id,
       i.barcode,
       i.base_unit,
       i.purchase_price,
       i.sale_price,
       i.image_url,
       i.is_active as item_is_active,
       coalesce(l.supplier_item_code, '') as supplier_item_code,
       case
         when coalesce(s.selection_mode, 'selected') = 'all' then 'all'
         when l.id is not null then l.source
         else 'category'
       end as link_source,
       p.party_name as supplier_name,
       l.offer_price,
       coalesce(l.min_quantity, 1) as min_quantity,
       l.max_quantity,
       p.minimum_invoice,
       p.maximum_invoice,
       p.price_policy,
       p.logo_url as supplier_logo_url
from public.erp_supplier_item_settings s
join public.erp_parties p
  on p.id = s.supplier_id
 and p.company_id = s.company_id
 and p.party_kind = any (array['supplier','both']::text[])
 and p.is_active = true
join public.erp_items i on i.company_id = s.company_id
left join public.erp_supplier_item_links l
  on l.company_id = s.company_id
 and l.supplier_id = s.supplier_id
 and l.item_id = i.id
 and l.is_active = true
where (s.selection_mode = 'all'
   or l.id is not null
   or exists (
      select 1
      from public.erp_supplier_category_rules r
      where r.company_id = s.company_id
        and r.supplier_id = s.supplier_id
        and r.category_id = i.category_id
   ))
  and i.is_active = true;
