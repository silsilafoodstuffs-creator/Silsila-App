begin;

alter table public.erp_countries
  add column if not exists nationality_ar text not null default '';

update public.erp_countries
set nationality_ar = case country_display_code
  when 'Con01' then 'مصري'
  when 'Con02' then 'سعودي'
  when 'Con03' then 'إماراتي'
  when 'Con04' then 'قطري'
  when 'Con05' then 'كويتي'
  when 'Con06' then 'سوداني'
  when 'Con07' then 'أردني'
  when 'Con08' then 'عراقي'
  when 'Con09' then 'فلسطيني'
  when 'Con10' then 'لبناني'
  else coalesce(nullif(nationality_ar, ''), short_ar, name_ar, '')
end
where nationality_ar = '';

create index if not exists idx_erp_countries_company_nationality
  on public.erp_countries(company_id, nationality_ar);

commit;