create or replace function private.erp_assign_primary_activity_from_signup()
returns trigger
language plpgsql
security definer
set search_path = pg_catalog, public, auth
as $$
declare
  v_activity_name text;
  v_activity_code text;
begin
  if new.auth_user_id is null or new.primary_activity_code is not null then
    return new;
  end if;

  select nullif(btrim(u.raw_user_meta_data ->> 'activity_type'), '')
    into v_activity_name
  from auth.users u
  where u.id = new.auth_user_id;

  if v_activity_name is null then
    return new;
  end if;

  select a.code into v_activity_code
  from public.activity_types a
  where a.name = v_activity_name
    and a.is_active = true
    and a.show_in_app = true
  order by a.sort_order
  limit 1;

  if v_activity_code is not null then
    new.primary_activity_code := v_activity_code;
    if cardinality(coalesce(new.allowed_activity_codes, '{}'::text[])) = 0 then
      new.allowed_activity_codes := array[v_activity_code];
    end if;
  end if;
  return new;
end;
$$;

revoke all on function private.erp_assign_primary_activity_from_signup() from public, anon, authenticated;

drop trigger if exists erp_users_assign_signup_activity on public.erp_users;
create trigger erp_users_assign_signup_activity
before insert or update of auth_user_id, primary_activity_code
on public.erp_users
for each row
execute function private.erp_assign_primary_activity_from_signup();

update public.erp_users u
set primary_activity_code = a.code,
    allowed_activity_codes = array[a.code]
from auth.users au
join public.activity_types a
  on a.name = nullif(btrim(au.raw_user_meta_data ->> 'activity_type'), '')
 and a.is_active = true
 and a.show_in_app = true
where u.auth_user_id = au.id
  and (u.primary_activity_code is null
       or u.allowed_activity_codes = array[u.primary_activity_code]);
