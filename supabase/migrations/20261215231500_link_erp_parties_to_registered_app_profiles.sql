alter table public.erp_parties
  add column if not exists linked_profile_id uuid null
  references public.profiles(id) on delete set null;

create index if not exists erp_parties_linked_profile_id_idx
  on public.erp_parties(linked_profile_id)
  where linked_profile_id is not null;
