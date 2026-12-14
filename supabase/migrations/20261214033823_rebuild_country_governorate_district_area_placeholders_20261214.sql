do $geo$
declare c record; g record; d record; p_id uuid; seq integer; next_code text;
begin
 for c in select id,company_id,right(country_display_code,3) digits from public.erp_countries order by company_id,country_display_code loop
  select id into p_id from public.erp_geographic_data where company_id=c.company_id and country_id=c.id and level='governorate' and name_ar in ('بدون محافظة','خارج الزمام') order by case when name_ar='بدون محافظة' then 0 else 1 end,geo_code limit 1;
  if p_id is null then
   insert into public.erp_geographic_data(company_id,country_id,parent_id,geo_code,hierarchical_code,name_ar,name_en,level,admin_type,is_active,show_in_app,updated_at) values(c.company_id,c.id,null,c.digits||'01',c.digits||'01','بدون محافظة','No Governorate','governorate','governorate',true,true,now()) returning id into p_id;
  else
   update public.erp_geographic_data set name_ar='بدون محافظة',name_en='No Governorate',parent_id=null,geo_code=c.digits||'01',hierarchical_code=c.digits||'01',country_id=c.id,admin_type='governorate',is_active=true,show_in_app=true,updated_at=now() where id=p_id;
  end if;
  seq:=1;
  for g in select id from public.erp_geographic_data where company_id=c.company_id and country_id=c.id and level='governorate' and id<>p_id order by geo_code,id loop
   seq:=seq+1;next_code:=c.digits||lpad(seq::text,2,'0');update public.erp_geographic_data set geo_code=next_code,hierarchical_code=next_code,updated_at=now() where id=g.id;
  end loop;
  for g in select id,geo_code from public.erp_geographic_data where company_id=c.company_id and country_id=c.id and level='governorate' order by geo_code loop
   p_id:=null;
   select id into p_id from public.erp_geographic_data where company_id=c.company_id and parent_id=g.id and level='district' and name_ar in ('بدون حي أو مركز','خارج الزمام') order by case when name_ar='بدون حي أو مركز' then 0 else 1 end,geo_code limit 1;
   if p_id is null then
    insert into public.erp_geographic_data(company_id,country_id,parent_id,geo_code,hierarchical_code,name_ar,name_en,level,admin_type,is_active,show_in_app,updated_at) values(c.company_id,c.id,g.id,g.geo_code||'01',g.geo_code||'01','بدون حي أو مركز','No District or Center','district','markaz',true,true,now()) returning id into p_id;
   else
    update public.erp_geographic_data set name_ar='بدون حي أو مركز',name_en='No District or Center',geo_code=g.geo_code||'01',hierarchical_code=g.geo_code||'01',country_id=c.id,admin_type='markaz',is_active=true,show_in_app=true,updated_at=now() where id=p_id;
   end if;
   seq:=1;
   for d in select id from public.erp_geographic_data where company_id=c.company_id and parent_id=g.id and level='district' and id<>p_id order by geo_code,id loop
    seq:=seq+1;next_code:=g.geo_code||lpad(seq::text,2,'0');update public.erp_geographic_data set geo_code=next_code,hierarchical_code=next_code,country_id=c.id,updated_at=now() where id=d.id;
   end loop;
   for d in select id,geo_code from public.erp_geographic_data where company_id=c.company_id and parent_id=g.id and level='district' order by geo_code loop
    p_id:=null;
    select id into p_id from public.erp_geographic_data where company_id=c.company_id and parent_id=d.id and level='area' and name_ar in ('بدون منطقة أو قرية','بدون منطقة','خارج الزمام') order by case when name_ar='بدون منطقة أو قرية' then 0 when name_ar='بدون منطقة' then 1 else 2 end,geo_code limit 1;
    if p_id is null then
     insert into public.erp_geographic_data(company_id,country_id,parent_id,geo_code,hierarchical_code,name_ar,name_en,level,admin_type,is_active,show_in_app,updated_at) values(c.company_id,c.id,d.id,d.geo_code||'01',d.geo_code||'01','بدون منطقة أو قرية','No Area or Village','area','urban_locality',true,true,now()) returning id into p_id;
    else
     update public.erp_geographic_data set name_ar='بدون منطقة أو قرية',name_en='No Area or Village',geo_code=d.geo_code||'01',hierarchical_code=d.geo_code||'01',country_id=c.id,admin_type='urban_locality',is_active=true,show_in_app=true,updated_at=now() where id=p_id;
    end if;
    seq:=1;
    for g in select id from public.erp_geographic_data where company_id=c.company_id and parent_id=d.id and level='area' and id<>p_id order by geo_code,id loop
     seq:=seq+1;next_code:=d.geo_code||lpad(seq::text,2,'0');update public.erp_geographic_data set geo_code=next_code,hierarchical_code=next_code,country_id=c.id,updated_at=now() where id=g.id;
    end loop;
   end loop;
  end loop;
 end loop;
end
$geo$;
