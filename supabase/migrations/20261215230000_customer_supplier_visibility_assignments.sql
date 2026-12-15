alter table public.erp_parties
  add column if not exists is_general_customer boolean not null default false;

create table if not exists public.erp_customer_supplier_assignments (
  id uuid primary key default gen_random_uuid(),
  company_id uuid not null references public.erp_companies(id) on delete restrict,
  customer_party_id uuid not null references public.erp_parties(id) on delete restrict,
  supplier_party_id uuid not null references public.erp_parties(id) on delete restrict,
  created_at timestamptz not null default now(),
  unique (company_id, customer_party_id, supplier_party_id),
  check (customer_party_id <> supplier_party_id)
);

create index if not exists erp_customer_supplier_assignments_customer_idx
  on public.erp_customer_supplier_assignments(company_id, customer_party_id);
create index if not exists erp_customer_supplier_assignments_supplier_idx
  on public.erp_customer_supplier_assignments(company_id, supplier_party_id);

alter table public.erp_customer_supplier_assignments enable row level security;

drop policy if exists erp_customer_supplier_assignments_select_member
  on public.erp_customer_supplier_assignments;
create policy erp_customer_supplier_assignments_select_member
  on public.erp_customer_supplier_assignments for select to authenticated
  using (public.erp_user_can_access_company(company_id));

drop policy if exists erp_customer_supplier_assignments_insert_operator
  on public.erp_customer_supplier_assignments;
create policy erp_customer_supplier_assignments_insert_operator
  on public.erp_customer_supplier_assignments for insert to authenticated
  with check (public.erp_user_has_company_role(company_id, array['owner','admin','manager','operator','accountant']::text[]));

drop policy if exists erp_customer_supplier_assignments_delete_operator
  on public.erp_customer_supplier_assignments;
create policy erp_customer_supplier_assignments_delete_operator
  on public.erp_customer_supplier_assignments for delete to authenticated
  using (public.erp_user_has_company_role(company_id, array['owner','admin','manager','operator','accountant']::text[]));

grant select, insert, delete on public.erp_customer_supplier_assignments to authenticated;
