begin;

-- These are internal trigger functions, not client RPCs.
-- Existing trigger bindings continue to invoke them; direct RPC execution is denied.
revoke all on function public.erp_assign_activity_code() from public, anon, authenticated;
revoke all on function public.erp_item_categories_validate_tree_and_code() from public, anon, authenticated;
revoke all on function public.erp_item_category_inherit_activity() from public, anon, authenticated;
revoke all on function public.erp_propagate_item_category_codes() from public, anon, authenticated;

commit;
