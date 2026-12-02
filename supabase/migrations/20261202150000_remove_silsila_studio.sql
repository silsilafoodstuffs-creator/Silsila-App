-- Remove Silsila Studio database objects after the Studio UI and repositories
-- have been removed from the application. Historical migrations are retained.
begin;

drop table if exists public.erp_studio_design_versions cascade;
drop table if exists public.erp_studio_audit_log cascade;
drop table if exists public.erp_studio_layout_profiles cascade;
drop table if exists public.erp_studio_designs cascade;

drop function if exists public.erp_studio_validate_document_metadata();
drop function if exists public.erp_studio_validate_payload();
drop function if exists public.erp_studio_has_action_permission(uuid, text);
drop function if exists public.erp_studio_save_draft(uuid, uuid, text, text, text, integer, jsonb, jsonb, integer, text);
drop function if exists public.erp_studio_approve_design(uuid, uuid, integer);
drop function if exists public.erp_studio_publish_design(uuid, uuid, integer);
drop function if exists public.erp_studio_restore_version(uuid, uuid, integer, integer);

commit;
