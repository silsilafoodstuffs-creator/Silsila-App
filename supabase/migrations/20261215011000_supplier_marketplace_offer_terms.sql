alter table public.erp_parties
  add column if not exists minimum_invoice numeric(14,2),
  add column if not exists maximum_invoice numeric(14,2),
  add column if not exists price_policy text not null default 'fixed';
do $$
begin
  if not exists (select 1 from pg_constraint where conname='erp_parties_invoice_limits_valid') then
    alter table public.erp_parties add constraint erp_parties_invoice_limits_valid
      check ((minimum_invoice is null or minimum_invoice >= 0)
         and (maximum_invoice is null or maximum_invoice >= 0)
         and (minimum_invoice is null or maximum_invoice is null or maximum_invoice >= minimum_invoice)) not valid;
  end if;
  if not exists (select 1 from pg_constraint where conname='erp_parties_price_policy_valid') then
    alter table public.erp_parties add constraint erp_parties_price_policy_valid
      check (price_policy in ('fixed','negotiable')) not valid;
  end if;
end $$;
alter table public.erp_parties validate constraint erp_parties_invoice_limits_valid;
alter table public.erp_parties validate constraint erp_parties_price_policy_valid;

alter table public.erp_supplier_item_links
  add column if not exists offer_price numeric(14,4),
  add column if not exists min_quantity numeric(14,3) not null default 1,
  add column if not exists max_quantity numeric(14,3);
do $$
begin
  if not exists (select 1 from pg_constraint where conname='erp_supplier_item_links_offer_price_valid') then
    alter table public.erp_supplier_item_links add constraint erp_supplier_item_links_offer_price_valid
      check (offer_price is null or offer_price >= 0) not valid;
  end if;
  if not exists (select 1 from pg_constraint where conname='erp_supplier_item_links_quantity_limits_valid') then
    alter table public.erp_supplier_item_links add constraint erp_supplier_item_links_quantity_limits_valid
      check (min_quantity > 0 and (max_quantity is null or max_quantity >= min_quantity)) not valid;
  end if;
end $$;
alter table public.erp_supplier_item_links validate constraint erp_supplier_item_links_offer_price_valid;
alter table public.erp_supplier_item_links validate constraint erp_supplier_item_links_quantity_limits_valid;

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
       p.price_policy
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

grant select on public.erp_supplier_visible_items to anon, authenticated;
