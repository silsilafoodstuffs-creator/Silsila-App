-- Keep public directory endpoints as SECURITY INVOKER views/RPCs.
-- Their curated SECURITY DEFINER implementations live in the non-exposed private schema.
-- Every implementation below preserves the current row filters and response shape.

create or replace function private.customer_directory_rows()
returns setof public.customer_directory
language sql stable security definer set search_path=''
as $f$
 select p.id,p.full_name,p.activity_type,coalesce(p.customer_type,ep.customer_type),
        coalesce(p.governorate,ep.governorate),coalesce(p.district,ep.district),p.account_status,
        coalesce(p.minimum_invoice,ep.minimum_invoice),coalesce(p.maximum_invoice,ep.maximum_invoice),
        coalesce(p.minimum_cartons,ep.minimum_cartons),coalesce(p.maximum_cartons,ep.maximum_cartons),
        coalesce(p.customer_credit_preference,ep.customer_credit_preference),p.id
 from public.profiles p
 left join lateral (
   select e.customer_type,e.governorate,e.district,e.minimum_invoice,e.maximum_invoice,
          e.minimum_cartons,e.maximum_cartons,e.customer_credit_preference
   from public.erp_parties e where e.linked_profile_id=p.id and e.can_be_customer=true
     and e.is_active=true and e.is_demo_data=false
   order by e.updated_at desc nulls last,e.created_at desc limit 1
 ) ep on true
 where p.role='customer' and p.account_status in ('approved','active','مفعل','معتمد')
   and (p.id=(select auth.uid()) or exists (
     select 1 from public.profiles me where me.id=(select auth.uid())
       and me.role in ('admin','management')
       and me.account_status in ('approved','active','مفعل','معتمد')));
$f$;

create or replace function private.supplier_app_customer_directory_rows()
returns setof public.supplier_app_customer_directory
language sql stable security definer set search_path=''
as $f$
 with supplier_entities as (
   select coalesce(s.linked_profile_id,s.id) supplier_id,s.id supplier_party_id,s.company_id,s.activity_code
   from public.erp_parties s where s.party_kind in ('supplier','both') and s.is_active=true
   union all
   select sp.id,null::uuid,companies.company_id,null::text from public.profiles sp
   cross join (select distinct company_id from public.erp_parties) companies
   where sp.role='supplier' and sp.account_status in ('approved','active','مفعل','معتمد')
     and not exists(select 1 from public.erp_parties linked where linked.linked_profile_id=sp.id
       and linked.party_kind in ('supplier','both') and linked.is_active=true)
 )
 select se.supplier_id,cp.id,customer_profile.id,customer_profile.full_name,customer_profile.activity_type,
        customer_profile.customer_type,customer_profile.governorate,customer_profile.district,
        cp.is_general_customer,case when cp.is_general_customer then 'عميل عام'::text else 'عميل خاص بك'::text end,
        coalesce(customer_profile.minimum_invoice,cp.minimum_invoice),
        coalesce(customer_profile.maximum_invoice,cp.maximum_invoice),
        coalesce(customer_profile.minimum_cartons,cp.minimum_cartons),
        coalesce(customer_profile.maximum_cartons,cp.maximum_cartons),
        coalesce(customer_profile.customer_credit_preference,cp.customer_credit_preference),customer_profile.id
 from supplier_entities se
 join public.erp_parties cp on cp.company_id=se.company_id and cp.party_kind in ('customer','both') and cp.is_active=true
 join public.profiles customer_profile on customer_profile.id=cp.linked_profile_id
   and customer_profile.role='customer' and customer_profile.account_status in ('approved','active','مفعل','معتمد')
 where (se.activity_code is null or cp.activity_code is null or se.activity_code=cp.activity_code)
   and (cp.is_general_customer=true or exists(select 1 from public.erp_customer_supplier_assignments a
     where a.company_id=cp.company_id and a.customer_party_id=cp.id
       and (a.supplier_party_id=se.supplier_party_id or a.supplier_profile_id=se.supplier_id)))
   and (se.supplier_id=(select auth.uid()) or exists(select 1 from public.profiles me
     where me.id=(select auth.uid()) and me.role in ('admin','management')
       and me.account_status in ('approved','active','مفعل','معتمد')));
$f$;

create or replace function private.supplier_directory_rows()
returns setof public.supplier_directory
language sql stable security definer set search_path=''
as $f$
 select p.id,p.full_name,p.activity_type,coalesce(sd.classification,p.supplier_type),p.governorate,p.district,
        p.account_status,coalesce(sd.minimum_invoice,sd.min_invoice,sd.minimum_order_amount),
        sd.maximum_invoice,sd.minimum_cartons,sd.maximum_cartons,
        coalesce(sd.price_policy,sd.pricing_policy,case when coalesce(sd.accepts_negotiation,true)
          then 'negotiable'::text else 'fixed'::text end),
        coalesce(sd.accepts_negotiation,coalesce(sd.price_policy,sd.pricing_policy,'negotiable'::text)='negotiable'::text),
        p.id
 from public.profiles p left join public.supplier_details sd on sd.user_id=p.id
 where p.role='supplier' and p.account_status in ('approved','active','مفعل','معتمد')
 union all
 select e.id,e.party_name,a.name,e.business_classification,e.governorate,e.district,'active'::text,
        e.minimum_invoice,e.maximum_invoice,e.minimum_cartons,e.maximum_cartons,e.price_policy,
        (e.price_policy='negotiable'::text),coalesce(e.linked_profile_id,e.id)
 from public.erp_parties e join public.activity_types a on a.code=e.activity_code and a.is_active=true
 where e.party_kind in ('supplier','both') and e.is_active=true and e.is_demo_data=false
   and not exists(select 1 from public.profiles p where p.role='supplier'
     and lower(trim(p.full_name))=lower(trim(e.party_name))
     and p.account_status in ('approved','active','مفعل','معتمد'));
$f$;

create or replace function private.erp_supplier_public_directory_rows()
returns setof public.erp_supplier_public_directory
language sql stable security definer set search_path=''
as $f$
 select p.id,p.party_code,p.party_name,p.business_classification,p.activity_code,a.name
 from public.erp_parties p join public.activity_types a on a.code=p.activity_code
   and a.is_active=true and a.show_in_app=true
 where p.show_in_app=true and p.is_active=true and p.is_demo_data=false
   and p.party_kind in ('supplier','both');
$f$;

create or replace function private.get_silsila_public_ads_impl(p_activity_code text)
returns table(display_name text,storage_path text,target_type text,target_code text,duration_seconds integer,mime_type text,activity_code text)
language sql stable security definer set search_path=''
as $f$
 select 'إعلان '||slots.slot_number::text,chosen.storage_path,chosen.target_type,chosen.target_code,
        chosen.duration_seconds,chosen.mime_type,chosen.activity_code
 from generate_series(1,10) slots(slot_number)
 cross join lateral (
   select a.storage_path,a.target_type,a.target_code,a.duration_seconds,a.mime_type,a.activity_code
   from public.erp_app_assets a join public.erp_managed_apps app on app.id=a.app_id and app.app_key='silsila'
   where a.asset_type='banner_ad' and a.display_name='إعلان '||slots.slot_number::text and a.is_enabled is true
     and ((p_activity_code is null and a.activity_code is null) or
          (p_activity_code is not null and (a.activity_code=p_activity_code or a.activity_code is null)))
   order by case when p_activity_code is not null and a.activity_code=p_activity_code then 0 else 1 end,
            a.created_at desc limit 1
 ) chosen order by slots.slot_number;
$f$;

create or replace function private.get_silsila_public_intro_ad_impl(p_activity_code text)
returns table(display_name text,storage_path text,duration_seconds integer,mime_type text,activity_code text)
language sql stable security definer set search_path=''
as $f$
 select chosen.display_name,chosen.storage_path,chosen.duration_seconds,chosen.mime_type,chosen.activity_code
 from (
   select a.display_name,a.storage_path,a.duration_seconds,a.mime_type,a.activity_code
   from public.erp_app_assets a join public.erp_managed_apps app on app.id=a.app_id and app.app_key='silsila'
   where a.asset_type='intro_ad' and a.display_name='إعلان البداية' and a.is_enabled is true
     and ((p_activity_code is null and a.activity_code is null) or
          (p_activity_code is not null and (a.activity_code=p_activity_code or a.activity_code is null)))
   order by case when p_activity_code is not null and a.activity_code=p_activity_code then 0 else 1 end,
            a.created_at desc limit 1
 ) chosen;
$f$;

create or replace function private.get_silsila_public_ticker_ads_impl(p_activity_code text)
returns table(slot_no integer,brand_id uuid,brand_code text,brand_name text,logo_data bytea,logo_mime_type text,activity_code text)
language sql stable security definer set search_path=''
as $f$
 with app_scope as (select app.company_id from public.erp_managed_apps app where app.app_key='silsila' and app.status='active'),
 visible_brands as (
   select b.id,b.brand_code,b.brand_name,b.logo_data,b.logo_mime_type,b.activity_code,b.display_order
   from public.erp_brands b join app_scope scope on scope.company_id=b.company_id
   where b.is_active=true and b.is_system=false and b.show_in_app=true
     and (nullif(btrim(p_activity_code),'') is null or b.activity_code=nullif(btrim(p_activity_code),''))
 )
 select row_number() over(order by display_order nulls last,brand_code,id)::integer,id,brand_code,brand_name,
        logo_data,logo_mime_type,activity_code
 from visible_brands order by display_order nulls last,brand_code,id;
$f$;

create or replace function private.get_silsila_public_ticker_enabled_impl()
returns boolean language sql stable security definer set search_path=''
as $f$
 select coalesce((select app.ticker_enabled from public.erp_managed_apps app
   where app.app_key='silsila' and app.status='active' order by app.created_at limit 1),true);
$f$;

create or replace function private.get_targeted_active_offers_impl(p_activity_type text,p_limit integer)
returns setof public.offers language sql stable security definer set search_path=''
as $f$
 select o.* from public.offers o left join public.profiles p on p.id=auth.uid()
 where o.is_active=true and (o.start_at is null or o.start_at<=now()) and (o.ends_at is null or o.ends_at>=now())
   and (nullif(btrim(p_activity_type),'') is null or o.activity_type=p_activity_type)
   and (coalesce(o.target_customer_types,'[]'::jsonb)='[]'::jsonb or
     (p.id is not null and exists(select 1 from jsonb_array_elements_text(coalesce(o.target_customer_types,'[]'::jsonb)) t(value)
       where t.value=p.customer_type)))
   and ((coalesce(o.target_governorates,'[]'::jsonb)='[]'::jsonb and
         coalesce(o.target_districts,'[]'::jsonb)='[]'::jsonb and coalesce(o.target_areas,'[]'::jsonb)='[]'::jsonb)
     or (p.id is not null and (
       exists(select 1 from jsonb_array_elements_text(coalesce(o.target_governorates,'[]'::jsonb)) g(value) where g.value=p.governorate)
       or exists(select 1 from jsonb_array_elements_text(coalesce(o.target_districts,'[]'::jsonb)) d(value) where d.value=p.district)
       or exists(select 1 from jsonb_array_elements_text(coalesce(o.target_areas,'[]'::jsonb)) a(value) where a.value=p.area))))
 order by o.created_at desc limit greatest(1,least(coalesce(p_limit,50),200));
$f$;

grant usage on schema private to anon,authenticated;
revoke all on function private.customer_directory_rows() from public,anon,authenticated;
revoke all on function private.supplier_app_customer_directory_rows() from public,anon,authenticated;
revoke all on function private.supplier_directory_rows() from public,anon,authenticated;
revoke all on function private.erp_supplier_public_directory_rows() from public,anon,authenticated;
revoke all on function private.get_silsila_public_ads_impl(text) from public,anon,authenticated;
revoke all on function private.get_silsila_public_intro_ad_impl(text) from public,anon,authenticated;
revoke all on function private.get_silsila_public_ticker_ads_impl(text) from public,anon,authenticated;
revoke all on function private.get_silsila_public_ticker_enabled_impl() from public,anon,authenticated;
revoke all on function private.get_targeted_active_offers_impl(text,integer) from public,anon,authenticated;
grant execute on function private.customer_directory_rows() to authenticated;
grant execute on function private.supplier_app_customer_directory_rows() to authenticated;
grant execute on function private.supplier_directory_rows() to anon,authenticated;
grant execute on function private.erp_supplier_public_directory_rows() to anon,authenticated;
grant execute on function private.get_silsila_public_ads_impl(text) to anon,authenticated;
grant execute on function private.get_silsila_public_intro_ad_impl(text) to anon,authenticated;
grant execute on function private.get_silsila_public_ticker_ads_impl(text) to anon,authenticated;
grant execute on function private.get_silsila_public_ticker_enabled_impl() to anon,authenticated;
grant execute on function private.get_targeted_active_offers_impl(text,integer) to anon,authenticated;

create or replace view public.customer_directory with (security_invoker=true) as select * from private.customer_directory_rows();
create or replace view public.supplier_app_customer_directory with (security_invoker=true) as select * from private.supplier_app_customer_directory_rows();
create or replace view public.supplier_directory with (security_invoker=true) as select * from private.supplier_directory_rows();
create or replace view public.erp_supplier_public_directory with (security_invoker=true) as select * from private.erp_supplier_public_directory_rows();
revoke all on public.customer_directory from public,anon;
revoke all on public.supplier_app_customer_directory from public,anon;
grant select on public.customer_directory to authenticated;
grant select on public.supplier_app_customer_directory to authenticated;
grant select on public.supplier_directory,public.erp_supplier_public_directory to anon,authenticated;

create or replace function public.get_silsila_public_ads(p_activity_code text default null)
returns table(display_name text,storage_path text,target_type text,target_code text,duration_seconds integer,mime_type text,activity_code text)
language sql stable security invoker set search_path=''
as $f$ select * from private.get_silsila_public_ads_impl(p_activity_code); $f$;
create or replace function public.get_silsila_public_intro_ad(p_activity_code text default null)
returns table(display_name text,storage_path text,duration_seconds integer,mime_type text,activity_code text)
language sql stable security invoker set search_path=''
as $f$ select * from private.get_silsila_public_intro_ad_impl(p_activity_code); $f$;
create or replace function public.get_silsila_public_ticker_ads(p_activity_code text default null)
returns table(slot_no integer,brand_id uuid,brand_code text,brand_name text,logo_data bytea,logo_mime_type text,activity_code text)
language sql stable security invoker set search_path=''
as $f$ select * from private.get_silsila_public_ticker_ads_impl(p_activity_code); $f$;
create or replace function public.get_silsila_public_ticker_enabled()
returns boolean language sql stable security invoker set search_path=''
as $f$ select private.get_silsila_public_ticker_enabled_impl(); $f$;
create or replace function public.get_targeted_active_offers(p_activity_type text default null,p_limit integer default 50)
returns setof public.offers language sql stable security invoker set search_path=''
as $f$ select * from private.get_targeted_active_offers_impl(p_activity_type,p_limit); $f$;

revoke execute on function public.get_silsila_public_ads(text) from public;
revoke execute on function public.get_silsila_public_intro_ad(text) from public;
revoke execute on function public.get_silsila_public_ticker_ads(text) from public;
revoke execute on function public.get_silsila_public_ticker_enabled() from public;
revoke execute on function public.get_targeted_active_offers(text,integer) from public;
grant execute on function public.get_silsila_public_ads(text) to anon,authenticated;
grant execute on function public.get_silsila_public_intro_ad(text) to anon,authenticated;
grant execute on function public.get_silsila_public_ticker_ads(text) to anon,authenticated;
grant execute on function public.get_silsila_public_ticker_enabled() to anon,authenticated;
grant execute on function public.get_targeted_active_offers(text,integer) to anon,authenticated;

comment on schema private is 'Internal helper schema; do not expose through the Supabase Data API. Public directory views and RPCs delegate to narrowly filtered helpers here.';
comment on view public.customer_directory is 'Caller-facing invoker view; customer rows are scoped to the owner or approved management.';
comment on view public.supplier_app_customer_directory is 'Caller-facing invoker view; customer rows are scoped to the signed-in supplier or approved management.';
comment on view public.supplier_directory is 'Caller-facing invoker view over the curated public supplier directory.';
comment on view public.erp_supplier_public_directory is 'Caller-facing invoker view over approved public ERP supplier fields.';
