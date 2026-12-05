-- Company-scoped, read-only directory for ERP supplier parties.
-- The underlying erp_parties RLS policy restricts rows to company members.
create or replace view public.erp_supplier_marketplace_directory
with (security_invoker = true)
as
select
  id,
  company_id,
  party_code,
  party_name,
  business_classification
from public.erp_parties
where party_kind in ('supplier', 'both')
  and is_active = true;

revoke all privileges on table public.erp_supplier_marketplace_directory
  from anon, authenticated;
grant select on table public.erp_supplier_marketplace_directory
  to authenticated;
