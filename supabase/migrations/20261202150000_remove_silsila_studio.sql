-- Remove Silsila Studio database objects after the Studio UI and repositories
-- have been removed from the application. Historical migrations are retained.
-- Deliberately avoid CASCADE: only the inspected Studio-owned objects are removed.
begin;

-- Remove public RPC wrappers first because they delegate to private Studio RPCs.
drop function if exists public.erp_studio_save_draft(uuid, uuid, text, text, text, integer, jsonb, jsonb, integer, text);
drop function if exists public.erp_studio_approve_design(uuid, uuid, integer);
drop function if exists public.erp_studio_publish_design(uuid, uuid, integer);
drop function if exists public.erp_studio_restore_version(uuid, uuid, integer, integer);
drop function if exists public.erp_studio_has_action_permission(uuid, text);

-- Child tables first; the only foreign keys between Studio tables point to designs.
drop table if exists public.erp_studio_design_versions;
drop table if exists public.erp_studio_audit_log;
drop table if exists public.erp_studio_layout_profiles;
drop table if exists public.erp_studio_designs;

-- Remove Studio-only private RPC implementations and trigger validators.
drop function if exists private.erp_studio_save_draft(uuid, uuid, text, text, text, integer, jsonb, jsonb, integer, text);
drop function if exists private.erp_studio_approve_design(uuid, uuid, integer);
drop function if exists private.erp_studio_publish_design(uuid, uuid, integer);
drop function if exists private.erp_studio_restore_version(uuid, uuid, integer, integer);
drop function if exists private.erp_studio_has_action_permission(uuid, text);
drop function if exists public.erp_studio_validate_document_metadata();
drop function if exists public.erp_studio_validate_payload();

commit;
