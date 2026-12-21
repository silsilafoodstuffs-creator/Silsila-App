-- Extend supplier-scoped customer directory while preserving its existing visibility filters.
create or replace view public.supplier_app_customer_directory as
with supplier_entities as (
 select coalesce(s.linked_profile_id,s.id) as supplier_id,s.id as supplier_party_id,s.company_id,s.activity_code
 from public.erp_parties s where s.party_kind=any(array['supplier','both']) and s.is_active=true
 union all
 select sp.id,null::uuid,companies.company_id,null::text from public.profiles sp
 cross join (select distinct company_id from public.erp_parties) companies
 where sp.role='supplier' and sp.account_status=any(array['approved','active','مفعل','معتمد'])
 and not exists(select 1 from public.erp_parties linked where linked.linked_profile_id=sp.id
  and linked.party_kind=any(array['supplier','both']) and linked.is_active=true)
)
select se.supplier_id,cp.id as customer_party_id,customer_profile.id as customer_profile_id,
 customer_profile.full_name,customer_profile.activity_type,customer_profile.customer_type,
 customer_profile.governorate,customer_profile.district,cp.is_general_customer,
 case when cp.is_general_customer then 'عميل عام'::text else 'عميل خاص بك'::text end as visibility_label,
 coalesce(customer_profile.minimum_invoice,cp.minimum_invoice) as minimum_invoice,
 coalesce(customer_profile.maximum_invoice,cp.maximum_invoice) as maximum_invoice,
 coalesce(customer_profile.minimum_cartons,cp.minimum_cartons) as minimum_cartons,
 coalesce(customer_profile.maximum_cartons,cp.maximum_cartons) as maximum_cartons,
 coalesce(customer_profile.customer_credit_preference,cp.customer_credit_preference) as customer_credit_preference,
 customer_profile.id as rating_profile_id
from supplier_entities se
join public.erp_parties cp on cp.company_id=se.company_id and cp.party_kind=any(array['customer','both']) and cp.is_active=true
join public.profiles customer_profile on customer_profile.id=cp.linked_profile_id and customer_profile.role='customer'
 and customer_profile.account_status=any(array['approved','active','مفعل','معتمد'])
where (se.activity_code is null or cp.activity_code is null or se.activity_code=cp.activity_code)
 and (cp.is_general_customer=true or exists(select 1 from public.erp_customer_supplier_assignments a
  where a.company_id=cp.company_id and a.customer_party_id=cp.id
  and (a.supplier_party_id=se.supplier_party_id or a.supplier_profile_id=se.supplier_id)));
