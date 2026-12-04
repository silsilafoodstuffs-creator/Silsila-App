-- Restore the canonical supplier classification set in ERP and keep it aligned with the app.
begin;

alter table public.supplier_details
  drop constraint if exists supplier_details_classification_check;

alter table public.supplier_details
  add constraint supplier_details_classification_check
  check (classification = any (array[
    'تاجر جملة جملة',
    'تاجر جملة',
    'شركة تصنيع',
    'موزع معتمد',
    'مندوب شركة',
    'مستورد',
    'شركة توزيع',
    'شركة منتجة',
    'جملة جملة',
    'جملة'
  ]::text[]));

-- Seed every company's supplier tab from the same canonical list already used by the app.
insert into public.erp_user_classifications
  (company_id, user_type_id, name_ar, name_en, is_active, show_in_app)
select
  t.company_id,
  t.id,
  v.name_ar,
  '',
  true,
  true
from public.erp_user_types t
cross join (values
  ('تاجر جملة جملة'),
  ('تاجر جملة'),
  ('شركة تصنيع'),
  ('موزع معتمد'),
  ('مندوب شركة'),
  ('مستورد')
) as v(name_ar)
where t.name_ar = 'مورد'
on conflict (user_type_id, name_ar)
do update set is_active = true, show_in_app = true, updated_at = now();

-- Retire legacy labels in the ERP master list without deleting historical rows.
update public.erp_user_classifications c
set is_active = false, show_in_app = false, updated_at = now()
from public.erp_user_types t
where c.user_type_id = t.id
  and c.company_id = t.company_id
  and t.name_ar = 'مورد'
  and c.name_ar in ('شركة منتجة', 'جملة جملة', 'جملة');

commit;
