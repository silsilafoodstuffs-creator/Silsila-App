drop function if exists public.get_app_visible_brands();

drop policy if exists erp_brands_public_app_catalog_read on public.erp_brands;
create policy erp_brands_public_app_catalog_read
on public.erp_brands
for select
to anon, authenticated
using (
  company_id = '47278c99-7743-4dd4-9ce6-d11f28e02504'::uuid
  and is_active is true
  and show_in_app is true
);
