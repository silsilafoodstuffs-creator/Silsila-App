-- Persist the ordering used by the consumer application's category browser.
alter table public.erp_item_categories
  add column if not exists app_display_order integer not null default 0;

with ranked as (
  select
    id,
    row_number() over (
      partition by company_id, activity_code, parent_id
      order by category_code, id
    )::integer as display_order
  from public.erp_item_categories
)
update public.erp_item_categories as categories
set app_display_order = ranked.display_order
from ranked
where categories.id = ranked.id
  and categories.app_display_order = 0;

create or replace function private.erp_set_category_app_display_order()
returns trigger
language plpgsql
set search_path = pg_catalog, public
as $$
begin
  if new.app_display_order is null or new.app_display_order <= 0 then
    select coalesce(max(category.app_display_order), 0) + 1
      into new.app_display_order
    from public.erp_item_categories as category
    where category.company_id = new.company_id
      and category.activity_code is not distinct from new.activity_code
      and category.parent_id is not distinct from new.parent_id
      and (tg_op <> 'UPDATE' or category.id <> new.id);
  end if;
  return new;
end;
$$;

drop trigger if exists trg_erp_category_app_display_order
  on public.erp_item_categories;

create trigger trg_erp_category_app_display_order
before insert or update of app_display_order, parent_id, activity_code
on public.erp_item_categories
for each row
execute function private.erp_set_category_app_display_order();
