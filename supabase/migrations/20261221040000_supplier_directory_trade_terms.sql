-- Expose only the supplier's intended commercial terms through the existing invoker-secured directory view.
-- The new profile columns are public trade terms, not authentication or identity secrets.
begin;

grant select (minimum_invoice, maximum_invoice, minimum_cartons, maximum_cartons)
  on public.profiles to anon, authenticated;
grant select (price_policy)
  on public.supplier_details to anon, authenticated;

create or replace view public.supplier_directory
with (security_invoker = true)
as
select
  p.id,
  p.full_name,
  p.activity_type,
  p.supplier_type,
  p.governorate,
  p.district,
  p.account_status,
  coalesce(p.minimum_invoice, sd.minimum_invoice) as minimum_invoice,
  coalesce(p.maximum_invoice, sd.maximum_invoice) as maximum_invoice,
  p.minimum_cartons,
  p.maximum_cartons,
  sd.price_policy,
  sd.accepts_negotiation,
  p.id as rating_profile_id
from public.profiles p
left join public.supplier_details sd
  on sd.supplier_id = p.id
 and sd.is_active = true
where p.role = 'supplier'
  and p.account_status = any (array['approved','active','مفعل','معتمد']::text[])
  and (sd.is_active is null or sd.is_active = true);

grant select on public.supplier_directory to anon, authenticated;

commit;
