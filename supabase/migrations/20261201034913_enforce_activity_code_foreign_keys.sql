begin;

-- Enforce activity-code references on every live ERP table that stores activity_code.
-- RESTRICT protects linked records from activity deletion; CASCADE keeps references
-- aligned if a controlled activity-code migration is performed.
alter table public.erp_app_assets
  add constraint erp_app_assets_activity_code_fkey
  foreign key (activity_code) references public.activity_types(code)
  on update cascade on delete restrict not valid;
alter table public.erp_app_ticker_ads
  add constraint erp_app_ticker_ads_activity_code_fkey
  foreign key (activity_code) references public.activity_types(code)
  on update cascade on delete restrict not valid;
alter table public.erp_crm_activities
  add constraint erp_crm_activities_activity_code_fkey
  foreign key (activity_code) references public.activity_types(code)
  on update cascade on delete restrict not valid;
alter table public.erp_einvoice_settings
  add constraint erp_einvoice_settings_activity_code_fkey
  foreign key (activity_code) references public.activity_types(code)
  on update cascade on delete restrict not valid;
alter table public.erp_item_categories
  add constraint erp_item_categories_activity_code_fkey
  foreign key (activity_code) references public.activity_types(code)
  on update cascade on delete restrict not valid;
alter table public.erp_item_unit_catalog
  add constraint erp_item_unit_catalog_activity_code_fkey
  foreign key (activity_code) references public.activity_types(code)
  on update cascade on delete restrict not valid;

create index if not exists erp_app_assets_activity_code_fk_idx on public.erp_app_assets(activity_code) where activity_code is not null;
create index if not exists erp_app_ticker_ads_activity_code_fk_idx on public.erp_app_ticker_ads(activity_code) where activity_code is not null;
create index if not exists erp_crm_activities_activity_code_fk_idx on public.erp_crm_activities(activity_code);
create index if not exists erp_einvoice_settings_activity_code_fk_idx on public.erp_einvoice_settings(activity_code) where activity_code is not null;
create index if not exists erp_item_categories_activity_code_fk_idx on public.erp_item_categories(activity_code) where activity_code is not null;
create index if not exists erp_item_unit_catalog_activity_code_fk_idx on public.erp_item_unit_catalog(activity_code);

alter table public.erp_app_assets validate constraint erp_app_assets_activity_code_fkey;
alter table public.erp_app_ticker_ads validate constraint erp_app_ticker_ads_activity_code_fkey;
alter table public.erp_crm_activities validate constraint erp_crm_activities_activity_code_fkey;
alter table public.erp_einvoice_settings validate constraint erp_einvoice_settings_activity_code_fkey;
alter table public.erp_item_categories validate constraint erp_item_categories_activity_code_fkey;
alter table public.erp_item_unit_catalog validate constraint erp_item_unit_catalog_activity_code_fkey;

commit;
