-- Apply the approved global ERP layout dimensions to every company policy.
-- A row is 36px high; its 32px field is vertically inset by 2px on each side.
-- Adjacent columns and vertical row gaps are both 2px.
UPDATE public.erp_program_policies
SET policy_value = jsonb_build_object(
  'row_height', 36,
  'field_height', 32,
  'column_spacing', 2,
  'vertical_spacing', 2
)::text,
    is_enabled = true,
    apply_to_all = true,
    user_ids = '{}'::uuid[],
    updated_at = now()
WHERE policy_key = 'ui_layout_standard';
