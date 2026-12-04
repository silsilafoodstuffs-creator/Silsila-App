begin;

alter table public.erp_parties
  add column if not exists show_in_app boolean not null default false,
  add column if not exists activity_code text;

comment on column public.erp_parties.show_in_app is
  'Explicit approval to publish the supplier name and classification in the Silsila marketplace directory.';
comment on column public.erp_parties.activity_code is
  'Activity code used to scope this party in the Silsila marketplace.';

update public.erp_parties
set show_in_app = true,
    activity_code = 'Act01',
    updated_at = now()
where company_id = '47278c99-7743-4dd4-9ce6-d11f28e02504'::uuid
  and party_code in (
    'Ven00001','Ven00002','Ven00003','Ven00004',
    'Ven00005','Ven00006','Ven00007','Ven00008'
  )
  and party_kind in ('supplier','both')
  and is_active = true
  and is_demo_data = false;

create or replace view public.erp_supplier_public_directory
with (security_barrier = true, security_invoker = false)
as
select
  p.id,
  p.party_code,
  p.party_name,
  p.business_classification,
  p.activity_code,
  a.name as activity_name
from public.erp_parties p
join public.activity_types a
  on a.code = p.activity_code
 and a.is_active = true
 and a.show_in_app = true
where p.show_in_app = true
  and p.is_active = true
  and p.is_demo_data = false
  and p.party_kind in ('supplier','both');

revoke all on public.erp_supplier_public_directory from public, anon, authenticated;
grant select on public.erp_supplier_public_directory to anon, authenticated;

commit;
