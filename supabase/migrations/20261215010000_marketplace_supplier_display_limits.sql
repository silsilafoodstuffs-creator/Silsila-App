alter table public.supplier_details
  add column if not exists maximum_invoice numeric(12,2);
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'supplier_details_maximum_invoice_nonnegative') then
    alter table public.supplier_details add constraint supplier_details_maximum_invoice_nonnegative
      check (maximum_invoice is null or maximum_invoice >= 0) not valid;
  end if;
end $$;
alter table public.supplier_details validate constraint supplier_details_maximum_invoice_nonnegative;

alter table public.products
  add column if not exists max_quantity numeric(12,3);
do $$
begin
  if not exists (select 1 from pg_constraint where conname = 'products_max_quantity_valid') then
    alter table public.products add constraint products_max_quantity_valid
      check (max_quantity is null or (max_quantity > 0 and max_quantity >= coalesce(minimum_quantity, min_quantity, 1))) not valid;
  end if;
end $$;
alter table public.products validate constraint products_max_quantity_valid;

create or replace view public.supplier_public_details
with (security_invoker = true)
as
select sd.supplier_id, sd.business_name, sd.description, sd.logo_url, sd.cover_url,
       sd.supplier_type, sd.activity_type, sd.pricing_policy,
       coalesce(sd.minimum_invoice, sd.min_invoice, sd.minimum_order_amount) as minimum_invoice,
       sd.minimum_items, sd.accepts_negotiation, sd.is_verified, sd.rating, sd.created_at,
       sd.maximum_invoice, sd.price_policy
from public.supplier_details sd
join public.profiles p on p.id = sd.supplier_id
where sd.is_active = true
  and p.role = 'supplier'
  and p.account_status = any (array['approved','active','مفعل','معتمد']::text[]);

grant select (maximum_invoice) on public.supplier_details to anon, authenticated;
