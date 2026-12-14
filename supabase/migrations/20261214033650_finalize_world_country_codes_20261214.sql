do $codes$
declare v_company uuid;
begin
 for v_company in select distinct company_id from public.erp_countries loop
  with numbered as (select id,row_number() over(order by id) n from public.erp_countries where company_id=v_company and country_display_code<>'Con001')
  update public.erp_countries c set country_display_code='TMP'||lpad(n::text,3,'0') from numbered x where c.id=x.id;
  update public.erp_countries set country_code='275',country_display_code='Con008',name_ar='فلسطين',name_en='Palestine',full_name_ar='دولة فلسطين',nationality_ar='فلسطيني',level_classification='دولة',short_ar='فلسطين',short_en='PSE',iso2_code='PS',iso3_code='PSE',iso_numeric_code='275',currency_iso_code='ILS',currency_short_en='IL',currency_name_ar='شيكل جديد',phone_calling_code='+970',is_active=true,show_in_app=true,updated_at=now() where company_id=v_company and short_en='PSE';
  update public.erp_countries set country_display_code='Con002' where company_id=v_company and iso2_code='EG';
  update public.erp_countries set country_display_code='Con003' where company_id=v_company and iso2_code='SA';
  update public.erp_countries set country_display_code='Con004' where company_id=v_company and iso2_code='AE';
  update public.erp_countries set country_display_code='Con005' where company_id=v_company and iso2_code='QA';
  update public.erp_countries set country_display_code='Con006' where company_id=v_company and iso2_code='KW';
  update public.erp_countries set country_display_code='Con007' where company_id=v_company and iso2_code='JO';
  update public.erp_countries set country_display_code='Con009' where company_id=v_company and iso2_code='SD';
  update public.erp_countries set country_display_code='Con010' where company_id=v_company and iso2_code='IQ';
  update public.erp_countries set country_display_code='Con011' where company_id=v_company and iso2_code='LB';
  with ordered as (select id,row_number() over(order by iso2_code) n from public.erp_countries where company_id=v_company and iso2_code is not null and iso2_code not in ('EG','SA','AE','QA','KW','JO','PS','SD','IQ','LB'))
  update public.erp_countries c set country_display_code='Con'||lpad((11+o.n)::text,3,'0'),updated_at=now() from ordered o where c.id=o.id;
 end loop;
end
$codes$;
alter table public.erp_countries add constraint erp_countries_code_format check(country_code ~ '^[0-9]{3}$');
