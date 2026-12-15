alter table public.erp_customer_supplier_assignments
  alter column supplier_party_id drop not null;

alter table public.erp_customer_supplier_assignments
  add column if not exists supplier_profile_id uuid null
  references public.profiles(id) on delete cascade;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid = 'public.erp_customer_supplier_assignments'::regclass
      and conname = 'erp_customer_supplier_assignments_one_supplier_target'
  ) then
    alter table public.erp_customer_supplier_assignments
      add constraint erp_customer_supplier_assignments_one_supplier_target
      check ((supplier_party_id is not null) <> (supplier_profile_id is not null));
  end if;
end $$;

create unique index if not exists erp_customer_supplier_assignments_profile_unique
  on public.erp_customer_supplier_assignments(company_id, customer_party_id, supplier_profile_id)
  where supplier_profile_id is not null;

create or replace view public.supplier_app_customer_directory as
with supplier_entities as (
  select
    coalesce(s.linked_profile_id, s.id) as supplier_id,
    s.id as supplier_party_id,
    s.company_id,
    s.activity_code
  from public.erp_parties s
  where s.party_kind in ('supplier', 'both')
    and s.is_active = true

  union all

  select
    sp.id as supplier_id,
    null::uuid as supplier_party_id,
    companies.company_id,
    null::text as activity_code
  from public.profiles sp
  cross join (select distinct company_id from public.erp_parties) companies
  where sp.role = 'supplier'
    and sp.account_status in ('approved', 'active', 'مفعل', 'معتمد')
    and not exists (
      select 1 from public.erp_parties linked
      where linked.linked_profile_id = sp.id
        and linked.party_kind in ('supplier', 'both')
        and linked.is_active = true
    )
)
select
  se.supplier_id,
  cp.id as customer_party_id,
  customer_profile.id as customer_profile_id,
  customer_profile.full_name,
  customer_profile.activity_type,
  customer_profile.customer_type,
  customer_profile.governorate,
  customer_profile.district,
  cp.is_general_customer,
  case when cp.is_general_customer then 'عميل عام' else 'عميل خاص بك' end as visibility_label
from supplier_entities se
join public.erp_parties cp
  on cp.company_id = se.company_id
 and cp.party_kind in ('customer', 'both')
 and cp.is_active = true
join public.profiles customer_profile
  on customer_profile.id = cp.linked_profile_id
 and customer_profile.role = 'customer'
 and customer_profile.account_status in ('approved', 'active', 'مفعل', 'معتمد')
where
  (se.activity_code is null or cp.activity_code is null or se.activity_code = cp.activity_code)
  and (
    cp.is_general_customer = true
    or exists (
      select 1
      from public.erp_customer_supplier_assignments a
      where a.company_id = cp.company_id
        and a.customer_party_id = cp.id
        and (
          a.supplier_party_id = se.supplier_party_id
          or a.supplier_profile_id = se.supplier_id
        )
    )
  );

grant select on public.supplier_app_customer_directory to anon, authenticated;
