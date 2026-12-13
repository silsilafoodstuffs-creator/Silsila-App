-- Supplier-specific exposure of the company-owned ERP item catalog.
-- Existing items remain owned by the company; no item rows are copied or reassigned.
begin;

create table if not exists public.erp_supplier_item_settings (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.erp_companies(id) on delete restrict,
  supplier_id uuid not null references public.erp_parties(id) on delete cascade,
  selection_mode text not null default 'selected' check (selection_mode in ('all','selected')),
  default_source text not null default 'manual' check (default_source in ('manual','excel','api')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(company_id, supplier_id)
);

create table if not exists public.erp_supplier_item_links (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.erp_companies(id) on delete restrict,
  supplier_id uuid not null references public.erp_parties(id) on delete cascade,
  item_id uuid not null references public.erp_items(id) on delete cascade,
  supplier_item_code text,
  source text not null default 'manual' check (source in ('manual','excel','api')),
  is_active boolean not null default true,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(company_id, supplier_id, item_id)
);
create unique index if not exists erp_supplier_item_links_supplier_code_uq
  on public.erp_supplier_item_links(company_id, supplier_id, supplier_item_code)
  where supplier_item_code is not null and btrim(supplier_item_code) <> '';
create index if not exists erp_supplier_item_links_item_idx
  on public.erp_supplier_item_links(company_id, item_id);

create table if not exists public.erp_supplier_category_rules (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.erp_companies(id) on delete restrict,
  supplier_id uuid not null references public.erp_parties(id) on delete cascade,
  category_id uuid not null references public.erp_item_categories(id) on delete cascade,
  include_future boolean not null default true,
  source text not null default 'manual' check (source in ('manual','excel','api')),
  created_at timestamptz not null default now(),
  unique(company_id, supplier_id, category_id)
);

create table if not exists public.erp_supplier_catalog_integrations (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.erp_companies(id) on delete restrict,
  supplier_id uuid not null references public.erp_parties(id) on delete cascade,
  integration_name text not null default 'ربط كتالوج المورد',
  endpoint_url text,
  auth_type text not null default 'none' check (auth_type in ('none','api_key','bearer','basic','oauth2')),
  credential_secret_ref text,
  field_mapping jsonb not null default '{"item_code":"supplier_item_code","item_name":"supplier_item_name","category":"supplier_category"}'::jsonb,
  request_config jsonb not null default '{}'::jsonb,
  sync_enabled boolean not null default false,
  last_synced_at timestamptz,
  last_sync_status text,
  last_sync_message text,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  unique(company_id, supplier_id)
);

create or replace function public.erp_validate_supplier_item_link()
returns trigger language plpgsql set search_path = '' as $$
begin
  if not exists (select 1 from public.erp_parties p where p.id = new.supplier_id and p.company_id = new.company_id and p.party_kind in ('supplier','both')) then
    raise exception 'المورد غير موجود داخل الشركة المحددة';
  end if;
  if tg_table_name = 'erp_supplier_item_links' then
    if not exists (select 1 from public.erp_items i where i.id = new.item_id and i.company_id = new.company_id) then
      raise exception 'الصنف غير موجود داخل الشركة المحددة';
    end if;
  elsif tg_table_name = 'erp_supplier_category_rules' then
    if not exists (select 1 from public.erp_item_categories c where c.id = new.category_id and c.company_id = new.company_id) then
      raise exception 'فئة الصنف لا تتبع الشركة المحددة';
    end if;
  end if;
  return new;
end;
$$;

drop trigger if exists erp_supplier_item_links_company_guard on public.erp_supplier_item_links;
create trigger erp_supplier_item_links_company_guard before insert or update of company_id,supplier_id,item_id on public.erp_supplier_item_links for each row execute function public.erp_validate_supplier_item_link();
drop trigger if exists erp_supplier_category_rules_company_guard on public.erp_supplier_category_rules;
create trigger erp_supplier_category_rules_company_guard before insert or update of company_id,supplier_id,category_id on public.erp_supplier_category_rules for each row execute function public.erp_validate_supplier_item_link();
drop trigger if exists erp_supplier_item_settings_company_guard on public.erp_supplier_item_settings;
create trigger erp_supplier_item_settings_company_guard before insert or update of company_id,supplier_id on public.erp_supplier_item_settings for each row execute function public.erp_validate_supplier_item_link();

alter table public.erp_supplier_item_settings enable row level security;
alter table public.erp_supplier_item_links enable row level security;
alter table public.erp_supplier_category_rules enable row level security;
alter table public.erp_supplier_catalog_integrations enable row level security;

drop policy if exists erp_supplier_item_settings_read on public.erp_supplier_item_settings;
create policy erp_supplier_item_settings_read on public.erp_supplier_item_settings for select to authenticated using (public.erp_user_can_access_company(company_id));
drop policy if exists erp_supplier_item_settings_write on public.erp_supplier_item_settings;
create policy erp_supplier_item_settings_write on public.erp_supplier_item_settings for all to authenticated using (public.erp_user_has_company_role(company_id,array['owner','admin','manager','operator']::text[])) with check (public.erp_user_has_company_role(company_id,array['owner','admin','manager','operator']::text[]));

drop policy if exists erp_supplier_item_links_read on public.erp_supplier_item_links;
create policy erp_supplier_item_links_read on public.erp_supplier_item_links for select to authenticated using (public.erp_user_can_access_company(company_id));
drop policy if exists erp_supplier_item_links_write on public.erp_supplier_item_links;
create policy erp_supplier_item_links_write on public.erp_supplier_item_links for all to authenticated using (public.erp_user_has_company_role(company_id,array['owner','admin','manager','operator']::text[])) with check (public.erp_user_has_company_role(company_id,array['owner','admin','manager','operator']::text[]));

drop policy if exists erp_supplier_category_rules_read on public.erp_supplier_category_rules;
create policy erp_supplier_category_rules_read on public.erp_supplier_category_rules for select to authenticated using (public.erp_user_can_access_company(company_id));
drop policy if exists erp_supplier_category_rules_write on public.erp_supplier_category_rules;
create policy erp_supplier_category_rules_write on public.erp_supplier_category_rules for all to authenticated using (public.erp_user_has_company_role(company_id,array['owner','admin','manager','operator']::text[])) with check (public.erp_user_has_company_role(company_id,array['owner','admin','manager','operator']::text[]));

drop policy if exists erp_supplier_catalog_integrations_read on public.erp_supplier_catalog_integrations;
create policy erp_supplier_catalog_integrations_read on public.erp_supplier_catalog_integrations for select to authenticated using (public.erp_user_can_access_company(company_id));
drop policy if exists erp_supplier_catalog_integrations_write on public.erp_supplier_catalog_integrations;
create policy erp_supplier_catalog_integrations_write on public.erp_supplier_catalog_integrations for all to authenticated using (public.erp_user_has_company_role(company_id,array['owner','admin']::text[])) with check (public.erp_user_has_company_role(company_id,array['owner','admin']::text[]));

grant select,insert,update,delete on public.erp_supplier_item_settings,public.erp_supplier_item_links,public.erp_supplier_category_rules,public.erp_supplier_catalog_integrations to authenticated;

create or replace view public.erp_supplier_visible_items with (security_invoker=true) as
select s.company_id,s.supplier_id,i.id as item_id,i.item_code,i.item_name,i.category_id,i.brand_id,i.barcode,i.base_unit,i.purchase_price,i.sale_price,i.image_url,i.is_active as item_is_active,coalesce(l.supplier_item_code,'') as supplier_item_code,
case when coalesce(s.selection_mode,'selected')='all' then 'all' when l.id is not null then l.source else 'category' end as link_source
from public.erp_supplier_item_settings s
join public.erp_items i on i.company_id=s.company_id
left join public.erp_supplier_item_links l on l.company_id=s.company_id and l.supplier_id=s.supplier_id and l.item_id=i.id and l.is_active=true
where (s.selection_mode='all' or l.id is not null or exists(select 1 from public.erp_supplier_category_rules r where r.company_id=s.company_id and r.supplier_id=s.supplier_id and r.category_id=i.category_id)) and i.is_active=true;
grant select on public.erp_supplier_visible_items to authenticated;

-- Every existing supplier starts with an explicit selected-only policy.
insert into public.erp_supplier_item_settings(company_id,supplier_id,selection_mode)
select p.company_id,p.id,'selected' from public.erp_parties p where p.party_kind in ('supplier','both')
on conflict(company_id,supplier_id) do nothing;

commit;
