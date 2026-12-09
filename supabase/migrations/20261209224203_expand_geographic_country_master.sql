begin;

alter table public.erp_countries
  add column if not exists country_display_code text,
  add column if not exists full_name_ar text,
  add column if not exists level_classification text,
  add column if not exists short_ar text,
  add column if not exists short_en text,
  add column if not exists show_in_app boolean not null default false;

alter table public.erp_geographic_data
  add column if not exists country_id uuid,
  add column if not exists show_in_app boolean not null default false,
  add column if not exists short_ar text,
  add column if not exists short_en text;

do $$
begin
  if not exists (
    select 1 from pg_constraint
    where conrelid='public.erp_geographic_data'::regclass
      and conname='erp_geographic_data_country_id_fkey'
  ) then
    alter table public.erp_geographic_data
      add constraint erp_geographic_data_country_id_fkey
      foreign key(country_id) references public.erp_countries(id) on delete restrict;
  end if;
end $$;

-- Preserve the numeric legacy country_code used by existing customer-code
-- generators. The user-facing country code is stored separately as Con01...
with companies as (
  select distinct company_id from public.erp_geographic_data
  union
  select id from public.erp_companies
), countries as (
  select * from (values
    (1,'20','Con01','جمهورية مصر العربية','جمهورية','مصر','EGY'),
    (2,'21','Con02','المملكة العربية السعودية','مملكة','السعودية','KSA'),
    (3,'22','Con03','الإمارات العربية المتحدة','اتحاد إمارات','الإمارات','UAE'),
    (4,'23','Con04','دولة قطر','دولة','قطر','QAT'),
    (5,'24','Con05','دولة الكويت','دولة','الكويت','KWT'),
    (6,'25','Con06','جمهورية السودان','جمهورية','السودان','SDN'),
    (7,'26','Con07','المملكة الأردنية الهاشمية','مملكة','الأردن','JOR'),
    (8,'27','Con08','جمهورية العراق','جمهورية','العراق','IRQ'),
    (9,'28','Con09','دولة فلسطين','دولة','فلسطين','PSE'),
    (10,'29','Con10','الجمهورية اللبنانية','جمهورية','لبنان','LBN')
  ) as v(sort_no,legacy_code,display_code,full_name,classification,short_name,short_en)
)
insert into public.erp_countries
  (company_id,country_code,name_ar,name_en,is_active,country_display_code,
   full_name_ar,level_classification,short_ar,short_en,show_in_app,updated_at)
select c.company_id, x.legacy_code, x.short_name, x.short_en, true,
       x.display_code,x.full_name,x.classification,x.short_name,x.short_en,
       false,now()
from companies c cross join countries x
on conflict(company_id,country_code) do update
set country_display_code=excluded.country_display_code,
    full_name_ar=excluded.full_name_ar,
    level_classification=excluded.level_classification,
    short_ar=excluded.short_ar,
    short_en=excluded.short_en,
    name_ar=excluded.name_ar,
    name_en=excluded.name_en,
    is_active=true,
    updated_at=now();

-- Attach the existing Egyptian hierarchy to the Egypt master row.
update public.erp_geographic_data g
set country_id=c.id
from public.erp_countries c
where c.company_id=g.company_id
  and c.country_display_code='Con01'
  and g.country_id is null;

update public.erp_geographic_data set show_in_app=true where show_in_app=false;
update public.erp_countries set show_in_app=(country_display_code='Con01') where show_in_app is distinct from (country_display_code='Con01');

-- Deterministic new visible geographic codes. The legacy hierarchical_code is
-- deliberately retained because issued customer codes depend on it.
with ranked as (
  select g.id,
         'Con01-GOV-'||lpad(row_number() over(partition by g.company_id order by g.geo_code,g.name_ar,g.id)::text,2,'0') as new_code
  from public.erp_geographic_data g
  where g.level='governorate'
)
update public.erp_geographic_data g
set geo_code=r.new_code
from ranked r where r.id=g.id;

with ranked as (
  select g.id,
         'Con01-DST-'||
         lpad(row_number() over(partition by g.company_id order by p.geo_code,p.name_ar,p.id)::text,3,'0')||
         '-'||lpad(row_number() over(partition by g.parent_id order by g.geo_code,g.name_ar,g.id)::text,2,'0') as new_code
  from public.erp_geographic_data g
  join public.erp_geographic_data p on p.id=g.parent_id and p.company_id=g.company_id
  where g.level='district'
)
update public.erp_geographic_data g
set geo_code=r.new_code
from ranked r where r.id=g.id;

with ranked as (
  select g.id,
         'Con01-ARE-'||
         lpad(row_number() over(partition by g.company_id order by p.geo_code,p.name_ar,p.id)::text,4,'0')||
         '-'||lpad(row_number() over(partition by g.parent_id order by g.geo_code,g.name_ar,g.id)::text,3,'0') as new_code
  from public.erp_geographic_data g
  join public.erp_geographic_data p on p.id=g.parent_id and p.company_id=g.company_id
  where g.level='area'
)
update public.erp_geographic_data g
set geo_code=r.new_code
from ranked r where r.id=g.id;

create index if not exists idx_erp_geo_country_level_code
  on public.erp_geographic_data(company_id,country_id,level,geo_code);
create index if not exists idx_erp_countries_company_display_code
  on public.erp_countries(company_id,country_display_code);

commit;