begin;

-- Geographic display codes inherit ONLY the numeric portion of their parent.
-- Two digits are reserved for each level; the current data fits this scheme
-- (maximum 42 districts per governorate and 84 areas per district).
do $$
begin
  if exists (
    select 1
    from (
      select parent_id, count(*) as child_count
      from public.erp_geographic_data
      where level in ('district','area')
      group by parent_id
    ) children
    where child_count > 99
  ) then
    raise exception 'Geographic numeric code segment overflow: a parent has more than 99 children.';
  end if;
end $$;

-- Country Con01 becomes numeric root 01; governorates append their 2-digit
-- sequence, e.g. 0101. Keep hierarchical_code untouched for legacy references.
with ranked as (
  select g.id,
         right(regexp_replace(c.country_display_code, '[^0-9]', '', 'g'), 2) ||
         lpad(row_number() over (
           partition by g.company_id, g.country_id
           order by right(regexp_replace(g.hierarchical_code, '[^0-9]', '', 'g'), 2)::integer,
                    g.name_ar, g.id
         )::text, 2, '0') as new_code
  from public.erp_geographic_data g
  join public.erp_countries c
    on c.id = g.country_id and c.company_id = g.company_id
  where g.level = 'governorate'
)
update public.erp_geographic_data g
set geo_code = ranked.new_code
from ranked
where ranked.id = g.id;

-- Districts append a 2-digit sequence to the numeric governorate code.
with ranked as (
  select g.id,
         p.geo_code ||
         lpad(row_number() over (
           partition by g.parent_id
           order by right(regexp_replace(g.hierarchical_code, '[^0-9]', '', 'g'), 2)::integer,
                    g.name_ar, g.id
         )::text, 2, '0') as new_code
  from public.erp_geographic_data g
  join public.erp_geographic_data p
    on p.id = g.parent_id and p.company_id = g.company_id
  where g.level = 'district'
)
update public.erp_geographic_data g
set geo_code = ranked.new_code
from ranked
where ranked.id = g.id;

-- Areas append a 2-digit sequence to the numeric district code.
with ranked as (
  select g.id,
         p.geo_code ||
         lpad(row_number() over (
           partition by g.parent_id
           order by right(regexp_replace(g.hierarchical_code, '[^0-9]', '', 'g'), 2)::integer,
                    g.name_ar, g.id
         )::text, 2, '0') as new_code
  from public.erp_geographic_data g
  join public.erp_geographic_data p
    on p.id = g.parent_id and p.company_id = g.company_id
  where g.level = 'area'
)
update public.erp_geographic_data g
set geo_code = ranked.new_code
from ranked
where ranked.id = g.id;

-- Fail the migration rather than leave ambiguous duplicate visible codes.
do $$
begin
  if exists (
    select 1
    from public.erp_geographic_data
    group by company_id, geo_code
    having count(*) > 1
  ) then
    raise exception 'Duplicate numeric geographic codes detected; migration rolled back.';
  end if;
  if exists (
    select 1
    from public.erp_geographic_data
    where geo_code !~ '^[0-9]+$'
  ) then
    raise exception 'Non-numeric geographic code remains; migration rolled back.';
  end if;
end $$;

commit;
