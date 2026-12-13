create or replace function public.erp_create_supplier_item_settings()
returns trigger language plpgsql security definer set search_path='' as $$
begin
  if new.party_kind in ('supplier','both') then
    insert into public.erp_supplier_item_settings(company_id,supplier_id,selection_mode)
    values(new.company_id,new.id,'selected')
    on conflict(company_id,supplier_id) do nothing;
  end if;
  return new;
end;
$$;
drop trigger if exists erp_parties_supplier_item_settings_init on public.erp_parties;
create trigger erp_parties_supplier_item_settings_init
after insert or update of party_kind on public.erp_parties
for each row execute function public.erp_create_supplier_item_settings();