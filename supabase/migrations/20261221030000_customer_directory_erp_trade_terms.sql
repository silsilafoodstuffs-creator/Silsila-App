-- Prefer the linked ZED customer master record when profile trade fields are not populated.
create or replace view public.customer_directory as
select p.id,p.full_name,p.activity_type,
 coalesce(p.customer_type,ep.customer_type) as customer_type,
 coalesce(p.governorate,ep.governorate) as governorate,
 coalesce(p.district,ep.district) as district,p.account_status,
 coalesce(p.minimum_invoice,ep.minimum_invoice) as minimum_invoice,
 coalesce(p.maximum_invoice,ep.maximum_invoice) as maximum_invoice,
 coalesce(p.minimum_cartons,ep.minimum_cartons) as minimum_cartons,
 coalesce(p.maximum_cartons,ep.maximum_cartons) as maximum_cartons,
 coalesce(p.customer_credit_preference,ep.customer_credit_preference) as customer_credit_preference,
 p.id as rating_profile_id
from public.profiles p
left join lateral (
 select e.customer_type,e.governorate,e.district,e.minimum_invoice,e.maximum_invoice,
  e.minimum_cartons,e.maximum_cartons,e.customer_credit_preference
 from public.erp_parties e
 where e.linked_profile_id=p.id and e.can_be_customer=true and e.is_active=true and e.is_demo_data=false
 order by e.updated_at desc nulls last,e.created_at desc limit 1
) ep on true
where p.role='customer' and p.account_status=any(array['approved','active','مفعل','معتمد']);
