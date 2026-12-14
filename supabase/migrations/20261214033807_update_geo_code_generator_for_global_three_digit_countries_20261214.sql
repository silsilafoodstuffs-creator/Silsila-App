create or replace function public.erp_assign_geo_hierarchical_code()
returns trigger language plpgsql security definer set search_path to ''
as $function$
declare v_country_digits text; v_parent_code text; v_parent_country uuid; v_next bigint; v_lock text;
begin
 if tg_op='UPDATE' and new.parent_id is not distinct from old.parent_id and new.level is not distinct from old.level and new.hierarchical_code is not null then return new; end if;
 if new.level='governorate' then
  if new.parent_id is not null then raise exception 'المحافظة يجب أن تكون مستوى رئيسيًا دون أب جغرافي'; end if;
  select right(c.country_display_code,3) into v_country_digits from public.erp_countries c where c.id=new.country_id and c.company_id=new.company_id and c.is_active=true;
  if v_country_digits is null or v_country_digits !~ '^[0-9]{3}$' then raise exception 'يجب ربط المحافظة بدولة ذات كود Con من ثلاثة أرقام'; end if;
  if new.geo_code ~ ('^'||v_country_digits||'[0-9]{2}$') then new.hierarchical_code:=new.geo_code; return new; end if;
  v_lock:=new.company_id::text||':'||new.country_id::text||':governorate';perform pg_advisory_xact_lock(hashtextextended(v_lock,0));
  select coalesce(max(substring(g.geo_code from 4)::bigint),0)+1 into v_next from public.erp_geographic_data g where g.company_id=new.company_id and g.country_id=new.country_id and g.level='governorate' and length(g.geo_code)=5 and left(g.geo_code,3)=v_country_digits and substring(g.geo_code from 4) ~ '^[0-9]{2}$';
  if v_next>99 then raise exception 'تم استنفاد أكواد المحافظات لهذه الدولة';end if;
  new.geo_code:=v_country_digits||lpad(v_next::text,2,'0');new.hierarchical_code:=new.geo_code;return new;
 end if;
 if new.level in ('district','area') then
  if new.parent_id is null then raise exception 'يجب ربط المركز/الحي أو المنطقة بالمستوى الجغرافي الأعلى';end if;
  select g.geo_code,g.country_id into v_parent_code,v_parent_country from public.erp_geographic_data g where g.id=new.parent_id and g.company_id=new.company_id and g.level=case when new.level='district' then 'governorate' else 'district' end;
  if v_parent_code is null or v_parent_code !~ '^[0-9]+$' then raise exception 'التسلسل الجغرافي غير صحيح: اربط كل مستوى بأبيه الصحيح';end if;
  new.country_id:=v_parent_country;
  if new.geo_code ~ ('^'||v_parent_code||'[0-9]{2}$') then new.hierarchical_code:=new.geo_code;return new;end if;
  v_lock:=new.company_id::text||':'||new.parent_id::text||':'||new.level;perform pg_advisory_xact_lock(hashtextextended(v_lock,0));
  select coalesce(max(substring(g.geo_code from length(v_parent_code)+1)::bigint),0)+1 into v_next from public.erp_geographic_data g where g.company_id=new.company_id and g.parent_id=new.parent_id and g.level=new.level and left(g.geo_code,length(v_parent_code))=v_parent_code and length(g.geo_code)=length(v_parent_code)+2 and substring(g.geo_code from length(v_parent_code)+1) ~ '^[0-9]{2}$';
  if v_next>99 then raise exception 'تم استنفاد الأكواد التابعة لهذا المستوى';end if;
  new.geo_code:=v_parent_code||lpad(v_next::text,2,'0');new.hierarchical_code:=new.geo_code;return new;
 end if;
 raise exception 'مستوى جغرافي غير مدعوم: %',new.level;
end;
$function$;
update public.erp_program_policies set policy_value=jsonb_set(jsonb_set(jsonb_set(jsonb_set(jsonb_set(jsonb_set(jsonb_set(policy_value::jsonb,'{geo_segments,country}','"3"'::jsonb,true),'{geo_segments,governorate}','"5"'::jsonb,true),'{geo_segments,center}','"7"'::jsonb,true),'{geo_segments,area}','"9"'::jsonb,true),'{geo_segment_lengths,country}','3'::jsonb,true),'{geo_segment_lengths,governorate}','2'::jsonb,true),'{geo_segment_lengths,center}','2'::jsonb,true)::text
where policy_key='code_generation_registry';
update public.erp_program_policies set policy_value=jsonb_set(jsonb_set(policy_value::jsonb,'{geo_segment_lengths,area}','2'::jsonb,true),'{customer_code,geo_digits}','9'::jsonb,true)::text where policy_key='code_generation_registry';
update public.erp_program_policies set policy_value=jsonb_set(policy_value::jsonb,'{geo_digits}','9'::jsonb,true)::text where policy_key='customer_code';
update public.erp_program_policies set name_ar='تكويد الدول',policy_value='{"prefix":"Con","digits":3,"parent_digits":0,"parent_level":"none","inherit_parent_digits":false}' where policy_key='geo_code.country';
update public.erp_program_policies set name_ar='تكويد المحافظات (يرث كود الدولة)',policy_value='{"prefix":"Gov","digits":2,"parent_digits":3,"parent_level":"country","inherit_parent_digits":true}' where policy_key='geo_code.governorate';
update public.erp_program_policies set name_ar='تكويد الحي أو المركز (يرث كود المحافظة)',policy_value='{"prefix":"Dis","digits":2,"parent_digits":5,"parent_level":"governorate","inherit_parent_digits":true}' where policy_key='geo_code.district';
update public.erp_program_policies set name_ar='تكويد المنطقة أو القرية (يرث كود الحي أو المركز)',policy_value='{"prefix":"Rig","digits":2,"parent_digits":7,"parent_level":"district","inherit_parent_digits":true}' where policy_key='geo_code.area';
