-- Keep subcategory codes aligned with the saved in-app display order.
-- Parent codes and parent_id relationships are intentionally unchanged.
do $$
declare
  v_count integer;
begin
  create temporary table _category_code_reorder on commit drop as
  select c.id,
         c.company_id,
         c.category_code as old_code,
         p.category_code || lpad(
           row_number() over (
             partition by c.company_id, c.parent_id
             order by c.app_display_order asc nulls last, c.category_code asc, c.id
           )::text,
           2,
           '0'
         ) as new_code
  from public.erp_item_categories c
  join public.erp_item_categories p on p.id = c.parent_id
  where c.parent_id is not null;

  select count(*) into v_count from _category_code_reorder;
  if v_count = 0 then
    raise notice 'No child categories found; nothing to recode.';
    return;
  end if;

  if exists (
    select 1 from _category_code_reorder
    group by company_id, new_code having count(*) > 1
  ) then
    raise exception 'Duplicate target category codes detected; recode aborted.';
  end if;

  alter table public.erp_item_categories disable trigger erp_item_categories_validate_tree_and_code;
  alter table public.erp_item_categories disable trigger zzz_erp_item_categories_propagate_code;

  -- Temporary unique codes avoid collisions while siblings exchange positions.
  update public.erp_item_categories c
     set category_code = 'TMP' || replace(c.id::text, '-', '')
    from _category_code_reorder m
   where c.id = m.id;

  update public.erp_item_categories c
     set category_code = m.new_code
    from _category_code_reorder m
   where c.id = m.id;

  alter table public.erp_item_categories enable trigger erp_item_categories_validate_tree_and_code;
  alter table public.erp_item_categories enable trigger zzz_erp_item_categories_propagate_code;

  if exists (
    select 1
      from public.erp_item_categories c
      join _category_code_reorder m on m.id = c.id
     where c.category_code <> m.new_code
  ) then
    raise exception 'Category code verification failed after recoding.';
  end if;
end $$;
