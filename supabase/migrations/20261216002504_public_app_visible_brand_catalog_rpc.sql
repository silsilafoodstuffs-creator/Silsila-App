create or replace function public.get_app_visible_brands()
returns table (
  brand_name text,
  brand_code text,
  display_order integer,
  activity_code text
)
language sql
stable
security definer
set search_path = ''
as $function$
  select b.brand_name, b.brand_code, b.display_order, b.activity_code
  from public.erp_brands as b
  where b.company_id = '47278c99-7743-4dd4-9ce6-d11f28e02504'::uuid
    and b.is_active is true
    and b.show_in_app is true
  order by b.activity_code, b.display_order, b.brand_code;
$function$;

revoke all on function public.get_app_visible_brands() from public;
revoke all on function public.get_app_visible_brands() from anon;
revoke all on function public.get_app_visible_brands() from authenticated;
grant execute on function public.get_app_visible_brands() to anon, authenticated;
