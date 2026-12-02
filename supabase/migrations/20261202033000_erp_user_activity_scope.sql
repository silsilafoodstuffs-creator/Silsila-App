alter table public.erp_users
  add column if not exists primary_activity_code text,
  add column if not exists allowed_activity_codes text[] not null default '{}'::text[];

-- Initialize legacy ERP users with the first active, app-visible activity only
-- when no activity preference has been configured yet.
with first_activity as (
  select code from public.activity_types
  where is_active = true and show_in_app = true
  order by sort_order, code limit 1
)
update public.erp_users u
set primary_activity_code = coalesce(u.primary_activity_code, (select code from first_activity)),
    allowed_activity_codes = case
      when cardinality(coalesce(u.allowed_activity_codes, '{}'::text[])) > 0
        then u.allowed_activity_codes
      when coalesce(u.primary_activity_code, (select code from first_activity)) is not null
        then array[coalesce(u.primary_activity_code, (select code from first_activity))]
      else '{}'::text[]
    end
where u.primary_activity_code is null
   or cardinality(coalesce(u.allowed_activity_codes, '{}'::text[])) = 0;

create index if not exists erp_users_auth_activity_scope_idx
  on public.erp_users(auth_user_id, company_id)
  where is_active = true;
