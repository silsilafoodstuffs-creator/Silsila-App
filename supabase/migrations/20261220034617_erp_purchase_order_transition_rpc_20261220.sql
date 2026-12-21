begin;

-- Serialize source-document creation against approval/cancellation of the referenced order.
create or replace function public.erp_enforce_purchase_document_chain_policy()
returns trigger
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_key text;
  v_source_type text;
  v_source_count integer;
  v_valid_count integer;
begin
  if new.document_type = 'order' then
    v_key := 'skip_supply_order';
    v_source_type := 'receipt';
  elsif new.document_type = 'invoice' then
    v_key := 'skip_purchase_order';
    v_source_type := 'order';
  else
    return new;
  end if;

  v_source_count := coalesce(cardinality(new.source_document_ids), 0);
  if v_source_count = 0 then
    if not public.erp_program_policy_applies(new.company_id, v_key, auth.uid()) then
      if v_key = 'skip_supply_order' then
        raise exception 'يجب ربط أمر الشراء بأمر توريد؛ سياسة تخطي أمر التوريد غير مفعلة لهذا المستخدم.';
      else
        raise exception 'يجب ربط فاتورة الشراء بأمر شراء؛ سياسة تخطي أمر الشراء غير مفعلة لهذا المستخدم.';
      end if;
    end if;
    return new;
  end if;

  select count(*)::integer into v_valid_count
  from (
    select src.id
    from public.erp_purchase_documents as src
    where src.id = any(new.source_document_ids)
      and src.company_id = new.company_id
      and src.supplier_id = new.supplier_id
      and src.document_type = v_source_type
      and src.status in ('draft','approved','posted')
    order by src.id
    for key share of src
  ) as locked_sources;

  if v_valid_count <> v_source_count then
    raise exception 'مستند المصدر غير صالح أو لا يتبع نفس الشركة والمورد أو نوع المستند المطلوب.';
  end if;
  return new;
end;
$function$;

create or replace function public.erp_transition_purchase_order(
  p_document_id uuid,
  p_action text
)
returns uuid
language plpgsql
security definer
set search_path = ''
as $function$
declare
  v_doc public.erp_purchase_documents%rowtype;
  v_warehouse public.erp_warehouses%rowtype;
  v_action text;
  v_line_count integer := 0;
  v_source_count integer := 0;
  v_valid_source_count integer := 0;
begin
  if auth.uid() is null then
    raise exception 'يلزم تسجيل الدخول لتنفيذ الإجراء.' using errcode = '42501';
  end if;
  if p_document_id is null then
    raise exception 'رقم مستند الشراء مطلوب.' using errcode = '22023';
  end if;

  v_action := lower(btrim(coalesce(p_action, '')));
  if v_action not in ('approve', 'cancel') then
    raise exception 'الإجراء غير صالح؛ استخدم approve أو cancel.' using errcode = '22023';
  end if;

  select d.* into v_doc
  from public.erp_purchase_documents as d
  where d.id = p_document_id
  for update;
  if not found then
    raise exception 'مستند الشراء غير موجود.' using errcode = 'P0002';
  end if;
  if v_doc.document_type <> 'order' then
    raise exception 'هذا الإجراء مخصص لطلبات وأوامر الشراء فقط.' using errcode = '22023';
  end if;

  if not public.erp_user_has_company_role(
    v_doc.company_id,
    array['owner','admin','manager','accountant']::text[]
  ) then
    raise exception 'ليست لديك صلاحية اعتماد أو إلغاء مستند الشراء.' using errcode = '42501';
  end if;

  if v_doc.warehouse_id is null then
    raise exception 'لا يمكن اعتماد أو إلغاء المستند دون مخزن محدد.' using errcode = '22023';
  end if;

  select w.* into v_warehouse
  from public.erp_warehouses as w
  where w.id = v_doc.warehouse_id
    and w.company_id = v_doc.company_id
    and w.is_active = true;
  if not found then
    raise exception 'المخزن غير نشط أو لا يتبع المنشأة.' using errcode = '22023';
  end if;

  if v_doc.branch_id is not null
     and v_doc.branch_id is distinct from v_warehouse.branch_id then
    raise exception 'فرع المستند لا يطابق فرع المخزن.' using errcode = '22023';
  end if;

  if not public.erp_user_can_access_warehouse_scope(
    v_doc.company_id, v_warehouse.branch_id, v_warehouse.id
  ) then
    raise exception 'لا تملك صلاحية الوصول إلى مخزن المستند.' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.erp_parties as p
    where p.id = v_doc.supplier_id
      and p.company_id = v_doc.company_id
      and p.is_active = true
      and p.can_be_supplier = true
  ) then
    raise exception 'المورد غير نشط أو لم يعد مسجلاً كمورد للمنشأة.' using errcode = '22023';
  end if;

  if v_action = 'approve' then
    if v_doc.status = 'approved' then return v_doc.id; end if;
    if v_doc.status <> 'draft' then
      raise exception 'يمكن اعتماد المسودة فقط؛ حالة المستند الحالية لا تسمح بالاعتماد.' using errcode = '22023';
    end if;

    select count(*)::integer into v_line_count
    from public.erp_purchase_lines as l
    where l.document_id = v_doc.id;
    if v_line_count = 0 then
      raise exception 'لا يمكن اعتماد طلب شراء بلا بنود.' using errcode = '22023';
    end if;

    v_source_count := coalesce(cardinality(v_doc.source_document_ids), 0);
    if v_source_count > 0 then
      select count(*)::integer into v_valid_source_count
      from (
        select src.id
        from public.erp_purchase_documents as src
        where src.id = any(v_doc.source_document_ids)
          and src.company_id = v_doc.company_id
          and src.supplier_id = v_doc.supplier_id
          and src.document_type = 'receipt'
          and src.status in ('draft','approved','posted')
        order by src.id
        for key share of src
      ) as locked_sources;
      if v_valid_source_count <> v_source_count then
        raise exception 'مستند التوريد المصدر غير صالح أو لم يعد متاحًا للاعتماد.' using errcode = '22023';
      end if;
    end if;

    update public.erp_purchase_documents
       set status = 'approved', updated_at = now()
     where id = v_doc.id and status = 'draft';

  elsif v_action = 'cancel' then
    if v_doc.status = 'cancelled' then return v_doc.id; end if;
    if v_doc.status not in ('draft','approved') then
      raise exception 'لا يمكن إلغاء مستند مرحّل أو في حالة غير قابلة للإلغاء.' using errcode = '22023';
    end if;
    if coalesce(v_doc.paid_total, 0) > 0 then
      raise exception 'لا يمكن إلغاء أمر شراء عليه مدفوعات؛ يجب معالجة التسوية أولاً.' using errcode = '22023';
    end if;
    if exists (
      select 1
      from public.erp_purchase_documents as downstream
      where downstream.company_id = v_doc.company_id
        and downstream.document_type = 'invoice'
        and downstream.status <> 'cancelled'
        and v_doc.id = any(downstream.source_document_ids)
    ) then
      raise exception 'لا يمكن إلغاء أمر شراء مرتبط بفاتورة شراء غير ملغاة.' using errcode = '23503';
    end if;

    update public.erp_purchase_documents
       set status = 'cancelled', updated_at = now()
     where id = v_doc.id and status in ('draft','approved');
  end if;

  return v_doc.id;
end;
$function$;

revoke all on function public.erp_transition_purchase_order(uuid, text) from public, anon;
grant execute on function public.erp_transition_purchase_order(uuid, text) to authenticated;

comment on function public.erp_transition_purchase_order(uuid, text) is
'Authenticated, role- and warehouse-scoped lifecycle transition for purchase order/requisition drafts. Approve draft or cancel draft/approved; does not post inventory or accounting.';

commit;
