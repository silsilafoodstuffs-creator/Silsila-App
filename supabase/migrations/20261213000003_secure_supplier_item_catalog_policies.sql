create or replace function public.erp_create_supplier_item_settings()
returns trigger language plpgsql set search_path='' as $$
begin
  if new.party_kind in ('supplier','both') then
    insert into public.erp_supplier_item_settings(company_id,supplier_id,selection_mode)
    values(new.company_id,new.id,'selected')
    on conflict(company_id,supplier_id) do nothing;
  end if;
  return new;
end;
$$;
revoke all on function public.erp_create_supplier_item_settings() from public, anon, authenticated;

drop policy if exists erp_supplier_item_settings_write on public.erp_supplier_item_settings;
create policy erp_supplier_item_settings_write on public.erp_supplier_item_settings for all to authenticated
using (public.erp_user_has_company_role(company_id,array['owner','admin','manager','operator','accountant']::text[]))
with check (public.erp_user_has_company_role(company_id,array['owner','admin','manager','operator','accountant']::text[]));

drop policy if exists erp_supplier_item_links_write on public.erp_supplier_item_links;
create policy erp_supplier_item_links_write on public.erp_supplier_item_links for all to authenticated
using (public.erp_user_has_company_role(company_id,array['owner','admin','manager','operator','accountant']::text[]))
with check (public.erp_user_has_company_role(company_id,array['owner','admin','manager','operator','accountant']::text[]));

drop policy if exists erp_supplier_category_rules_write on public.erp_supplier_category_rules;
create policy erp_supplier_category_rules_write on public.erp_supplier_category_rules for all to authenticated
using (public.erp_user_has_company_role(company_id,array['owner','admin','manager','operator','accountant']::text[]))
with check (public.erp_user_has_company_role(company_id,array['owner','admin','manager','operator','accountant']::text[]));