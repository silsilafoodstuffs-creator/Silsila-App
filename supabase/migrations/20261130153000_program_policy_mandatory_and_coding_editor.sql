alter table public.erp_program_policies
  add column if not exists is_mandatory boolean not null default false;

update public.erp_program_policies
set is_mandatory = policy_key in (
  'visual_identity.program_name','visual_identity.logo','code_generation_registry','activity_code',
  'geo_code.country','geo_code.governorate','geo_code.district','geo_code.area','customer_code',
  'category_code.main','category_code.sub','category_code.secondary','brand_code','code_type.brand_group',
  'item_code','code_policy.company','code_policy.program_policy','code_policy.employee','code_policy.user',
  'code_policy.supplier','code_policy.representative','code_policy.branch','code_policy.storage_location',
  'code_policy.department','code_policy.section','code_policy.work_location','code_policy.job',
  'code_policy.grade','code_policy.salary_element','data_integrity.prevent_delete_with_references',
  'fiscal_year','inventory_valuation','inventory_count','depreciation','inventory.stocktake.valuation_basis',
  'appearance.theme_preset','appearance.dark_mode','appearance.language','appearance.header_background',
  'appearance.screen_background','appearance.header_text','appearance.main_heading',
  'appearance.subheading_1','appearance.subheading_2','appearance.subheading_3','appearance.body_text'
);

update public.erp_program_policies
set policy_value = '{"prefix":"ACT","digits":2,"automatic":true,"composite":false}'
where policy_key = 'activity_code';

update public.erp_program_policies
set policy_value = jsonb_set(
  policy_value::jsonb, '{types,activity}',
  coalesce(policy_value::jsonb #> '{types,activity}', '{}'::jsonb)
    || '{"prefix":"ACT","digits":2,"automatic":true,"composite":false}'::jsonb, true
)::text
where policy_key = 'code_generation_registry';

update public.erp_program_policies
set policy_value = jsonb_set(policy_value::jsonb, '{prefix}', '"Cat"'::jsonb, true)::text
where policy_key in ('category_code.main','category_code.sub','category_code.secondary');

update public.erp_program_policies
set policy_value = jsonb_set(
  jsonb_set(policy_value::jsonb, '{types,category,prefix}', '"Cat"'::jsonb, true),
  '{category_prefix}', '"Cat"'::jsonb, true
)::text
where policy_key = 'code_generation_registry';
