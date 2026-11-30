-- Activity-inherited master-data coding.
-- Additive migration: preserves row UUIDs and existing party records.
-- Codes are contiguous (no hyphens or separators).

-- Durable per-company code counters. Values are never decremented when rows are deleted.
CREATE TABLE IF NOT EXISTS public.erp_code_sequences (
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  sequence_key text NOT NULL,
  last_value bigint NOT NULL DEFAULT 0 CHECK (last_value >= 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (company_id, sequence_key)
);
ALTER TABLE public.erp_code_sequences ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.erp_code_sequences FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.erp_next_code_serial(
  p_company_id uuid, p_sequence_key text, p_max_value bigint
) RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_next bigint;
BEGIN
  IF p_company_id IS NULL OR nullif(btrim(p_sequence_key),'') IS NULL
     OR p_max_value < 1 THEN
    RAISE EXCEPTION 'إعدادات التسلسل التلقائي غير صحيحة';
  END IF;
  INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value,updated_at)
  VALUES(p_company_id,p_sequence_key,1,now())
  ON CONFLICT (company_id,sequence_key) DO UPDATE
    SET last_value=public.erp_code_sequences.last_value+1,updated_at=now()
  RETURNING last_value INTO v_next;
  IF v_next > p_max_value THEN
    RAISE EXCEPTION 'انتهى التسلسل المتاح لهذا النوع من الأكواد';
  END IF;
  RETURN v_next;
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_next_code_serial(uuid,text,bigint) FROM PUBLIC,anon,authenticated;

-- 1) Activity ownership for inventory and units.
ALTER TABLE public.erp_items
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT;
ALTER TABLE public.erp_item_units
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT;

-- Existing catalog units already carry activity_code; make it mandatory for new/updated rows.
ALTER TABLE public.erp_item_unit_catalog
  ALTER COLUMN activity_code SET NOT NULL;

CREATE OR REPLACE FUNCTION public.erp_prevent_manual_item_code_update()
RETURNS trigger LANGUAGE plpgsql SET search_path TO '' AS $function$
BEGIN
  IF NEW.item_code IS DISTINCT FROM OLD.item_code
     AND NEW.category_id IS NOT DISTINCT FROM OLD.category_id
     AND NEW.brand_id IS NOT DISTINCT FROM OLD.brand_id
     AND NEW.activity_code IS NOT DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'كود الصنف آلي وغير قابل للتعديل اليدوي';
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.erp_set_item_activity_and_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_category_code text;
  v_category_activity text;
  v_brand_code text;
  v_brand_group_activity text;
  v_policy jsonb := '{}'::jsonb;
  v_prefix text := 'Itm';
  v_serial_digits integer := 3;
  v_serial bigint;
  v_serial_max numeric;
  v_code_prefix text;
BEGIN
  IF TG_OP='UPDATE'
     AND NEW.category_id IS NOT DISTINCT FROM OLD.category_id
     AND NEW.brand_id IS NOT DISTINCT FROM OLD.brand_id
     AND NEW.activity_code IS NOT DISTINCT FROM OLD.activity_code THEN
    RETURN NEW;
  END IF;

  SELECT c.category_code, c.activity_code
    INTO v_category_code, v_category_activity
  FROM public.erp_item_categories c
  WHERE c.id = NEW.category_id
    AND c.company_id = NEW.company_id
    AND c.is_active = true
    AND c.parent_id IS NOT NULL
    AND EXISTS (
      SELECT 1 FROM public.erp_item_categories p
      WHERE p.id = c.parent_id AND p.company_id = c.company_id AND p.parent_id IS NOT NULL
    );
  IF v_category_code IS NULL OR v_category_activity IS NULL THEN
    RAISE EXCEPTION 'اختر فئة ثانوية نشطة مرتبطة بنشاط صحيح قبل حفظ الصنف';
  END IF;

  IF NEW.activity_code IS NOT NULL AND NEW.activity_code <> v_category_activity THEN
    RAISE EXCEPTION 'نشاط الصنف يجب أن يطابق نشاط الفئة المختارة';
  END IF;
  NEW.activity_code := v_category_activity;

  IF NEW.brand_id IS NULL AND nullif(btrim(coalesce(NEW.brand_name,'')),'') IS NOT NULL THEN
    SELECT b.id INTO NEW.brand_id
    FROM public.erp_brands b
    WHERE b.company_id = NEW.company_id
      AND lower(btrim(b.brand_name)) = lower(btrim(NEW.brand_name))
      AND b.is_active = true
    ORDER BY b.created_at, b.id
    LIMIT 1;
  END IF;
  IF NEW.brand_id IS NULL THEN
    SELECT b.id INTO NEW.brand_id
    FROM public.erp_brands b
    WHERE b.company_id = NEW.company_id
      AND b.activity_code = NEW.activity_code
      AND b.is_system = true
    ORDER BY b.created_at, b.id LIMIT 1;
  END IF;

  SELECT b.brand_code, g.activity_code
    INTO v_brand_code, v_brand_group_activity
  FROM public.erp_brands b
  LEFT JOIN public.erp_brand_groups g ON g.id = b.brand_group_id
  WHERE b.id = NEW.brand_id AND b.company_id = NEW.company_id AND b.is_active = true;
  IF v_brand_code IS NULL OR v_brand_group_activity IS DISTINCT FROM NEW.activity_code THEN
    RAISE EXCEPTION 'البراند المختار يجب أن يتبع نشاط الصنف نفسه';
  END IF;

  SELECT CASE WHEN left(policy_value,1)='{' THEN policy_value::jsonb ELSE '{}'::jsonb END
    INTO v_policy
  FROM public.erp_program_policies
  WHERE company_id = NEW.company_id AND policy_key = 'code_generation_registry'
  LIMIT 1;
  v_prefix := coalesce(nullif(v_policy->>'item_prefix',''),'Itm');
  v_serial_digits := coalesce(nullif(v_policy #>> '{item_segments,serial}','')::integer,3);
  IF v_prefix !~ '^[A-Za-z]{3}$' OR v_serial_digits NOT BETWEEN 1 AND 8 THEN
    RAISE EXCEPTION 'سياسة تكويد الأصناف غير صحيحة';
  END IF;

  NEW.brand_name := (SELECT brand_name FROM public.erp_brands WHERE id=NEW.brand_id);
  v_code_prefix := v_prefix || NEW.activity_code || v_category_code || v_brand_code;
  PERFORM pg_advisory_xact_lock(hashtextextended(NEW.company_id::text||':item:'||v_code_prefix,0));
  v_serial_max := power(10::numeric,v_serial_digits)-1;
  v_serial := public.erp_next_code_serial(
    NEW.company_id,'item:'||v_code_prefix,v_serial_max::bigint
  );
  NEW.item_code := v_code_prefix || lpad(v_serial::text,v_serial_digits,'0');
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_items_hierarchical_code ON public.erp_items;
CREATE TRIGGER erp_items_hierarchical_code
BEFORE INSERT OR UPDATE OF category_id,brand_id,activity_code
ON public.erp_items
FOR EACH ROW EXECUTE FUNCTION public.erp_set_item_activity_and_code();
DROP TRIGGER IF EXISTS erp_items_item_code_readonly ON public.erp_items;
CREATE TRIGGER erp_items_item_code_readonly
BEFORE UPDATE OF item_code ON public.erp_items
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_manual_item_code_update();

CREATE OR REPLACE FUNCTION public.erp_set_item_unit_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_activity text;
  v_prefix text := 'UNT';
  v_serial bigint;
  v_lock text;
BEGIN
  SELECT i.activity_code INTO v_activity
  FROM public.erp_items i
  WHERE i.id=NEW.item_id AND i.company_id=NEW.company_id;
  IF v_activity IS NULL THEN
    RAISE EXCEPTION 'الصنف المرتبط لا يحمل نشاطًا صالحًا';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code <> v_activity THEN
    RAISE EXCEPTION 'نشاط وحدة الصنف يجب أن يطابق نشاط الصنف';
  END IF;
  NEW.activity_code := v_activity;

  IF TG_OP='UPDATE' AND NEW.unit_code IS DISTINCT FROM OLD.unit_code THEN
    RAISE EXCEPTION 'كود وحدة الصنف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.item_id IS DISTINCT FROM OLD.item_id OR nullif(NEW.unit_code,'') IS NULL THEN
    v_serial := public.erp_next_code_serial(
      NEW.company_id,'item-unit:'||NEW.item_id::text,9999
    );
    NEW.unit_code := 'UNT'||v_activity||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_item_units_activity_code ON public.erp_item_units;
CREATE TRIGGER erp_item_units_activity_code
BEFORE INSERT OR UPDATE OF item_id,activity_code,unit_code
ON public.erp_item_units
FOR EACH ROW EXECUTE FUNCTION public.erp_set_item_unit_activity_code();

CREATE OR REPLACE FUNCTION public.erp_set_unit_catalog_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_serial bigint;
  v_lock text;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (
       SELECT 1 FROM public.activity_types a
       WHERE a.code=NEW.activity_code AND a.is_active=true
     ) THEN
    RAISE EXCEPTION 'اختر نشاطًا صحيحًا وفعالًا لوحدة الصنف';
  END IF;
  IF TG_OP='UPDATE' AND NEW.unit_code IS DISTINCT FROM OLD.unit_code THEN
    RAISE EXCEPTION 'كود الوحدة آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR nullif(NEW.unit_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'unit-catalog:'||NEW.activity_code,9999
    );
    NEW.unit_code:='UNT'||NEW.activity_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
-- Stage unit codes to avoid transient collisions in the company/activity unique key.
UPDATE public.erp_item_unit_catalog
SET unit_code='TMP'||replace(id::text,'-',''),updated_at=now();
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

-- Seed the durable counter from the recoded catalog rows so the next code is
-- strictly greater than every code already issued for this company/activity.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value,updated_at)
SELECT company_id,'unit-catalog:'||activity_code,
       max(substring(unit_code from '([0-9]{4})
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا وفعالًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;

-- The old two-digit group format check is incompatible with activity inheritance.
ALTER TABLE public.erp_brand_groups
  DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format;

-- Stage unique temporary values first so existing unique indexes cannot block
-- a row-by-row transition when a new code matches another row's old code.
UPDATE public.erp_brand_groups
SET group_code='TMP'||replace(id::text,'-',''),updated_at=now();
UPDATE public.erp_brands
SET brand_code='TMP'||replace(id::text,'-',''),updated_at=now();

-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

-- Initialize durable counters from all recoded group and brand codes.
-- The system "without brand" value Bra...0000 is intentionally excluded.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value,updated_at)
SELECT company_id,'brand-group:'||activity_code,
       max(substring(group_code from '([0-9]{2})
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';
)::bigint),now()
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا وفعالًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;

-- The old two-digit group format check is incompatible with activity inheritance.
ALTER TABLE public.erp_brand_groups
  DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format;

-- Stage unique temporary values first so existing unique indexes cannot block
-- a row-by-row transition when a new code matches another row's old code.
UPDATE public.erp_brand_groups
SET group_code='TMP'||replace(id::text,'-',''),updated_at=now();
UPDATE public.erp_brands
SET brand_code='TMP'||replace(id::text,'-',''),updated_at=now();

-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';

GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),
    updated_at=now();

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا وفعالًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;

-- The old two-digit group format check is incompatible with activity inheritance.
ALTER TABLE public.erp_brand_groups
  DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format;

-- Stage unique temporary values first so existing unique indexes cannot block
-- a row-by-row transition when a new code matches another row's old code.
UPDATE public.erp_brand_groups
SET group_code='TMP'||replace(id::text,'-',''),updated_at=now();
UPDATE public.erp_brands
SET brand_code='TMP'||replace(id::text,'-',''),updated_at=now();

-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';
)::bigint),now()
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';
)::bigint),now()
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا وفعالًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;

-- The old two-digit group format check is incompatible with activity inheritance.
ALTER TABLE public.erp_brand_groups
  DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format;

-- Stage unique temporary values first so existing unique indexes cannot block
-- a row-by-row transition when a new code matches another row's old code.
UPDATE public.erp_brand_groups
SET group_code='TMP'||replace(id::text,'-',''),updated_at=now();
UPDATE public.erp_brands
SET brand_code='TMP'||replace(id::text,'-',''),updated_at=now();

-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';

GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),
    updated_at=now();

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا وفعالًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;

-- The old two-digit group format check is incompatible with activity inheritance.
ALTER TABLE public.erp_brand_groups
  DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format;

-- Stage unique temporary values first so existing unique indexes cannot block
-- a row-by-row transition when a new code matches another row's old code.
UPDATE public.erp_brand_groups
SET group_code='TMP'||replace(id::text,'-',''),updated_at=now();
UPDATE public.erp_brands
SET brand_code='TMP'||replace(id::text,'-',''),updated_at=now();

-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';

GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),
    updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value,updated_at)
SELECT company_id,'brand:'||brand_group_id::text,
       max(substring(brand_code from '([0-9]{4})
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';
)::bigint),now()
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا وفعالًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;

-- The old two-digit group format check is incompatible with activity inheritance.
ALTER TABLE public.erp_brand_groups
  DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format;

-- Stage unique temporary values first so existing unique indexes cannot block
-- a row-by-row transition when a new code matches another row's old code.
UPDATE public.erp_brand_groups
SET group_code='TMP'||replace(id::text,'-',''),updated_at=now();
UPDATE public.erp_brands
SET brand_code='TMP'||replace(id::text,'-',''),updated_at=now();

-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';

GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),
    updated_at=now();

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا وفعالًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;

-- The old two-digit group format check is incompatible with activity inheritance.
ALTER TABLE public.erp_brand_groups
  DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format;

-- Stage unique temporary values first so existing unique indexes cannot block
-- a row-by-row transition when a new code matches another row's old code.
UPDATE public.erp_brand_groups
SET group_code='TMP'||replace(id::text,'-',''),updated_at=now();
UPDATE public.erp_brands
SET brand_code='TMP'||replace(id::text,'-',''),updated_at=now();

-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';
)::bigint),now()
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';
)::bigint),now()
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا وفعالًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;

-- The old two-digit group format check is incompatible with activity inheritance.
ALTER TABLE public.erp_brand_groups
  DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format;

-- Stage unique temporary values first so existing unique indexes cannot block
-- a row-by-row transition when a new code matches another row's old code.
UPDATE public.erp_brand_groups
SET group_code='TMP'||replace(id::text,'-',''),updated_at=now();
UPDATE public.erp_brands
SET brand_code='TMP'||replace(id::text,'-',''),updated_at=now();

-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';

GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),
    updated_at=now();

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا وفعالًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;

-- The old two-digit group format check is incompatible with activity inheritance.
ALTER TABLE public.erp_brand_groups
  DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format;

-- Stage unique temporary values first so existing unique indexes cannot block
-- a row-by-row transition when a new code matches another row's old code.
UPDATE public.erp_brand_groups
SET group_code='TMP'||replace(id::text,'-',''),updated_at=now();
UPDATE public.erp_brands
SET brand_code='TMP'||replace(id::text,'-',''),updated_at=now();

-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';

  AND right(brand_code,4)<>'0000'
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),
    updated_at=now();

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';
)::bigint),now()
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا وفعالًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;

-- The old two-digit group format check is incompatible with activity inheritance.
ALTER TABLE public.erp_brand_groups
  DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format;

-- Stage unique temporary values first so existing unique indexes cannot block
-- a row-by-row transition when a new code matches another row's old code.
UPDATE public.erp_brand_groups
SET group_code='TMP'||replace(id::text,'-',''),updated_at=now();
UPDATE public.erp_brands
SET brand_code='TMP'||replace(id::text,'-',''),updated_at=now();

-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';

GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),
    updated_at=now();

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا وفعالًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;

-- The old two-digit group format check is incompatible with activity inheritance.
ALTER TABLE public.erp_brand_groups
  DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format;

-- Stage unique temporary values first so existing unique indexes cannot block
-- a row-by-row transition when a new code matches another row's old code.
UPDATE public.erp_brand_groups
SET group_code='TMP'||replace(id::text,'-',''),updated_at=now();
UPDATE public.erp_brands
SET brand_code='TMP'||replace(id::text,'-',''),updated_at=now();

-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';


DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
WITH ranked AS (
  SELECT id,'UNT'||activity_code||lpad(row_number() OVER (
    PARTITION BY company_id,activity_code ORDER BY created_at,id
  )::text,4,'0') AS new_code
  FROM public.erp_item_unit_catalog
)
UPDATE public.erp_item_unit_catalog u SET unit_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=u.id;

DROP TRIGGER IF EXISTS erp_item_unit_catalog_central_code ON public.erp_item_unit_catalog;
CREATE TRIGGER erp_item_unit_catalog_activity_code
BEFORE INSERT OR UPDATE OF activity_code,unit_code
ON public.erp_item_unit_catalog
FOR EACH ROW EXECUTE FUNCTION public.erp_set_unit_catalog_activity_code();

CREATE OR REPLACE FUNCTION public.erp_preview_next_activity_unit_code(
  p_company_id uuid,
  p_activity_code text
)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF auth.uid() IS NULL OR NOT public.erp_user_can_access_company(p_company_id) THEN
    RAISE EXCEPTION 'غير مصرح بمعاينة كود وحدات هذا النشاط';
  END IF;

  IF p_activity_code IS NULL OR p_activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=p_activity_code AND a.is_active=true) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا وصحيحًا';
  END IF;
  SELECT coalesce(s.last_value,0) INTO v_serial
  FROM public.erp_code_sequences s
  WHERE s.company_id=p_company_id
    AND s.sequence_key='unit-catalog:'||p_activity_code;
  RETURN 'UNT'||p_activity_code||lpad((coalesce(v_serial,0)+1)::text,4,'0');
END;
$function$;
REVOKE ALL ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.erp_preview_next_activity_unit_code(uuid,text) TO authenticated;

CREATE OR REPLACE FUNCTION public.erp_assign_brand_group_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'مجموعة البراند يجب أن تتبع نشاطًا صحيحًا';
  END IF;
  IF TG_OP='UPDATE' AND NEW.activity_code IS DISTINCT FROM OLD.activity_code THEN
    RAISE EXCEPTION 'لا يمكن تغيير نشاط مجموعة براند بعد إنشائها؛ أنشئ مجموعة جديدة بالنشاط المطلوب';
  END IF;
  IF TG_OP='UPDATE' AND NEW.group_code IS DISTINCT FROM OLD.group_code THEN
    RAISE EXCEPTION 'كود مجموعة البراند آلي وغير قابل للتعديل';
  END IF;
  IF TG_OP='INSERT' OR nullif(NEW.group_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'brand-group:'||NEW.activity_code,99
    );
    NEW.group_code:='Brg'||NEW.activity_code||lpad(v_serial::text,2,'0');
  END IF;
  RETURN NEW;
END;
$function$;

-- Suspend legacy code triggers while preserving row IDs and relationships.
DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
-- Recode existing group/brand rows without changing UUIDs or their relationships.
WITH ranked AS (
  SELECT g.id,
         'Brg'||g.activity_code||lpad(row_number() OVER (
           PARTITION BY g.company_id,g.activity_code
           ORDER BY (g.group_name='بدون مجموعة') DESC,g.created_at,g.id
         )::text,2,'0') AS new_code
  FROM public.erp_brand_groups g
)
UPDATE public.erp_brand_groups g SET group_code=r.new_code,updated_at=now()
FROM ranked r WHERE r.id=g.id;

WITH ranked AS (
  SELECT b.id,g.activity_code AS new_activity_code,
         'Bra'||g.group_code||
         CASE WHEN b.is_system AND b.brand_name='بدون علامة تجارية' THEN '0000'
              ELSE lpad((row_number() OVER (
                PARTITION BY b.company_id,b.brand_group_id
                ORDER BY (b.is_system AND b.brand_name='بدون علامة تجارية') DESC,b.created_at,b.id
              ) - CASE WHEN bool_or(b.is_system AND b.brand_name='بدون علامة تجارية') OVER (PARTITION BY b.company_id,b.brand_group_id) THEN 1 ELSE 0 END)::text,4,'0') END AS new_code
  FROM public.erp_brands b
  JOIN public.erp_brand_groups g ON g.id=b.brand_group_id
)
UPDATE public.erp_brands b SET brand_code=r.new_code,activity_code=r.new_activity_code,updated_at=now()
FROM ranked r WHERE b.id=r.id;

DROP TRIGGER IF EXISTS erp_brand_groups_assign_code ON public.erp_brand_groups;
CREATE TRIGGER erp_brand_groups_assign_code
BEFORE INSERT OR UPDATE OF activity_code,group_code
ON public.erp_brand_groups
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_group_code();

CREATE OR REPLACE FUNCTION public.erp_assign_brand_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_group_code text; v_group_activity text; v_serial bigint;
BEGIN
  SELECT g.group_code,g.activity_code INTO v_group_code,v_group_activity
  FROM public.erp_brand_groups g
  WHERE g.id=NEW.brand_group_id AND g.company_id=NEW.company_id AND g.is_active=true;
  IF v_group_code IS NULL OR v_group_activity IS NULL THEN
    RAISE EXCEPTION 'اختر مجموعة براند نشطة تابعة للشركة';
  END IF;
  IF NEW.activity_code IS NOT NULL AND NEW.activity_code<>v_group_activity THEN
    RAISE EXCEPTION 'نشاط البراند يجب أن يطابق نشاط مجموعته';
  END IF;
  NEW.activity_code:=v_group_activity;
  IF TG_OP='UPDATE' AND NEW.brand_code IS DISTINCT FROM OLD.brand_code THEN
    RAISE EXCEPTION 'كود البراند آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.brand_group_id IS DISTINCT FROM OLD.brand_group_id OR nullif(NEW.brand_code,'') IS NULL THEN
    IF NEW.is_system=true AND NEW.brand_name='بدون علامة تجارية' THEN
      NEW.brand_code:='Bra'||v_group_code||'0000';
    ELSE
      v_serial:=public.erp_next_code_serial(
        NEW.company_id,'brand:'||NEW.brand_group_id::text,9999
      );
      NEW.brand_code:='Bra'||v_group_code||lpad(v_serial::text,4,'0');
    END IF;
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_brands_assign_code ON public.erp_brands;
CREATE TRIGGER erp_brands_assign_code
BEFORE INSERT OR UPDATE OF brand_group_id,activity_code,brand_code
ON public.erp_brands
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_brand_code();

-- 3) Activity-scoped classifications and party/activity/geography links.
ALTER TABLE public.erp_party_classifications
  ADD COLUMN IF NOT EXISTS activity_code text REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  ADD COLUMN IF NOT EXISTS classification_code text;

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_party_kind_check;
ALTER TABLE public.erp_party_classifications
  ADD CONSTRAINT erp_party_classifications_party_kind_check
  CHECK (party_kind IN ('customer','supplier','shipping_company'));

ALTER TABLE public.erp_parties
  DROP CONSTRAINT IF EXISTS erp_parties_party_kind_check;
ALTER TABLE public.erp_parties
  ADD CONSTRAINT erp_parties_party_kind_check
  CHECK (party_kind IN ('supplier','customer','both','shipping_company'));

ALTER TABLE public.erp_party_classifications
  DROP CONSTRAINT IF EXISTS erp_party_classifications_company_kind_name;
-- The legacy uniqueness object is a standalone index, not a table constraint.
DROP INDEX IF EXISTS public.erp_party_classifications_company_kind_name;

CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_activity_name_uidx
ON public.erp_party_classifications(company_id,activity_code,party_kind,name_ar)
WHERE activity_code IS NOT NULL;
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_classifications_code_uidx
ON public.erp_party_classifications(company_id,classification_code)
WHERE classification_code IS NOT NULL AND classification_code<>'';

CREATE OR REPLACE FUNCTION public.erp_assign_party_classification_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE v_prefix text; v_serial bigint;
BEGIN
  IF NEW.activity_code IS NULL OR NEW.activity_code !~ '^Act[0-9]{2}$'
     OR NOT EXISTS (SELECT 1 FROM public.activity_types a WHERE a.code=NEW.activity_code) THEN
    RAISE EXCEPTION 'تصنيف العميل أو المورد أو شركة الشحن يجب أن يتبع نشاطًا صحيحًا';
  END IF;
  v_prefix:=CASE NEW.party_kind WHEN 'customer' THEN 'Ccl'
    WHEN 'supplier' THEN 'Scl' WHEN 'shipping_company' THEN 'Tcl' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع التصنيف غير مدعوم'; END IF;
  IF TG_OP='UPDATE' AND NEW.classification_code IS DISTINCT FROM OLD.classification_code THEN
    RAISE EXCEPTION 'كود التصنيف آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.activity_code IS DISTINCT FROM OLD.activity_code OR NEW.party_kind IS DISTINCT FROM OLD.party_kind OR nullif(NEW.classification_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-class:'||NEW.activity_code||':'||NEW.party_kind,999
    );
    NEW.classification_code:=v_prefix||NEW.activity_code||lpad(v_serial::text,3,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_classifications_activity_code ON public.erp_party_classifications;
CREATE TRIGGER erp_party_classifications_activity_code
BEFORE INSERT OR UPDATE OF activity_code,party_kind,classification_code
ON public.erp_party_classifications
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_classification_code();

CREATE TABLE IF NOT EXISTS public.erp_party_activities (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  company_id uuid NOT NULL REFERENCES public.erp_companies(id) ON DELETE RESTRICT,
  party_id uuid NOT NULL REFERENCES public.erp_parties(id) ON DELETE RESTRICT,
  party_kind text NOT NULL CHECK (party_kind IN ('customer','supplier','shipping_company')),
  activity_code text NOT NULL REFERENCES public.activity_types(code) ON UPDATE RESTRICT ON DELETE RESTRICT,
  geographic_area_id uuid NOT NULL REFERENCES public.erp_geographic_data(id) ON DELETE RESTRICT,
  classification_id uuid REFERENCES public.erp_party_classifications(id) ON DELETE RESTRICT,
  party_activity_code text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT erp_party_activities_unique_party_activity UNIQUE(company_id,party_id,activity_code,party_kind)
);

CREATE INDEX IF NOT EXISTS erp_party_activities_activity_geo_idx
ON public.erp_party_activities(company_id,activity_code,geographic_area_id,party_kind);
CREATE UNIQUE INDEX IF NOT EXISTS erp_party_activities_code_uidx
ON public.erp_party_activities(company_id,party_activity_code);

CREATE OR REPLACE FUNCTION public.erp_prevent_party_kind_with_activity_links()
RETURNS trigger
LANGUAGE plpgsql
SET search_path TO ''
AS $function$
BEGIN
  IF NEW.party_kind IS DISTINCT FROM OLD.party_kind
     AND NEW.party_kind <> 'both'
     AND EXISTS (
       SELECT 1
       FROM public.erp_party_activities a
       WHERE a.company_id=NEW.company_id
         AND a.party_id=NEW.id
         AND a.party_kind<>NEW.party_kind
     ) THEN
    RAISE EXCEPTION 'لا يمكن تغيير صفة الطرف إلى نوع واحد لوجود ارتباطات محفوظة بالنوع الآخر؛ استخدم صفة عميل ومورد';
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_parties_prevent_party_kind_with_activity_links ON public.erp_parties;
CREATE TRIGGER erp_parties_prevent_party_kind_with_activity_links
BEFORE UPDATE OF party_kind ON public.erp_parties
FOR EACH ROW EXECUTE FUNCTION public.erp_prevent_party_kind_with_activity_links();

CREATE OR REPLACE FUNCTION public.erp_assign_party_activity_code()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO ''
AS $function$
DECLARE
  v_kind text := NEW.party_kind; v_party_master_kind text; v_geo_code text; v_geo_level text; v_geo_company uuid;
  v_prefix text; v_serial bigint; v_class_activity text; v_class_kind text;
BEGIN
  SELECT p.party_kind INTO v_party_master_kind
  FROM public.erp_parties p
  WHERE p.id=NEW.party_id AND p.company_id=NEW.company_id;
  IF v_party_master_kind IS NULL THEN RAISE EXCEPTION 'الطرف المرتبط غير موجود في الشركة'; END IF;
  IF v_party_master_kind NOT IN (v_kind,'both') THEN
    RAISE EXCEPTION 'نوع ارتباط النشاط لا يطابق نوع الطرف الأساسي';
  END IF;
  SELECT g.hierarchical_code,g.level,g.company_id
    INTO v_geo_code,v_geo_level,v_geo_company
  FROM public.erp_geographic_data g
  WHERE g.id=NEW.geographic_area_id AND g.is_active=true;
  IF v_geo_code IS NULL OR v_geo_company IS DISTINCT FROM NEW.company_id OR v_geo_level<>'area' THEN
    RAISE EXCEPTION 'اختر منطقة جغرافية نهائية فعالة تابعة للشركة';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.activity_types a
    WHERE a.code=NEW.activity_code AND a.is_active=true
  ) THEN
    RAISE EXCEPTION 'اختر نشاطًا فعالًا قبل ربط الطرف به';
  END IF;
  IF NEW.classification_id IS NOT NULL THEN
    SELECT c.activity_code,c.party_kind INTO v_class_activity,v_class_kind
    FROM public.erp_party_classifications c
    WHERE c.id=NEW.classification_id AND c.company_id=NEW.company_id AND c.is_active=true;
    IF v_class_activity IS DISTINCT FROM NEW.activity_code OR v_class_kind IS DISTINCT FROM v_kind THEN
      RAISE EXCEPTION 'تصنيف الطرف يجب أن يتبع النشاط ونوع الطرف نفسيهما';
    END IF;
  END IF;
  v_prefix:=CASE v_kind WHEN 'customer' THEN 'Cus' WHEN 'supplier' THEN 'Ven'
    WHEN 'shipping_company' THEN 'Shp' END;
  IF v_prefix IS NULL THEN RAISE EXCEPTION 'نوع الطرف غير مدعوم في التكويد'; END IF;
  IF TG_OP='UPDATE' AND NEW.party_activity_code IS DISTINCT FROM OLD.party_activity_code THEN
    RAISE EXCEPTION 'كود ارتباط الطرف بالنشاط آلي وغير قابل للتعديل اليدوي';
  END IF;
  IF TG_OP='INSERT' OR NEW.party_kind IS DISTINCT FROM OLD.party_kind
     OR NEW.activity_code IS DISTINCT FROM OLD.activity_code
     OR NEW.geographic_area_id IS DISTINCT FROM OLD.geographic_area_id
     OR nullif(NEW.party_activity_code,'') IS NULL THEN
    v_serial:=public.erp_next_code_serial(
      NEW.company_id,'party-activity:'||v_kind||':'||NEW.activity_code||':'||v_geo_code,9999
    );
    NEW.party_activity_code:=v_prefix||NEW.activity_code||v_geo_code||lpad(v_serial::text,4,'0');
  END IF;
  RETURN NEW;
END;
$function$;

DROP TRIGGER IF EXISTS erp_party_activities_code ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_code
BEFORE INSERT OR UPDATE OF party_id,party_kind,activity_code,geographic_area_id,classification_id,party_activity_code
ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_assign_party_activity_code();

DROP TRIGGER IF EXISTS erp_party_activities_updated_at ON public.erp_party_activities;
CREATE TRIGGER erp_party_activities_updated_at
BEFORE UPDATE ON public.erp_party_activities
FOR EACH ROW EXECUTE FUNCTION public.erp_set_updated_at();

ALTER TABLE public.erp_party_activities ENABLE ROW LEVEL SECURITY;
GRANT SELECT,INSERT,UPDATE,DELETE ON public.erp_party_activities TO authenticated;
DROP POLICY IF EXISTS erp_party_activities_company_access ON public.erp_party_activities;
CREATE POLICY erp_party_activities_company_access
ON public.erp_party_activities
FOR ALL TO authenticated
USING (public.erp_user_can_access_company(company_id))
WITH CHECK (public.erp_user_can_access_company(company_id));

-- Seed durable counters from all currently assigned codes. Later deletes do not lower these values.
INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT u.company_id,'item-unit:'||u.item_id::text,
       max(substring(u.unit_code from '^UNT[A-Za-z0-9]+([0-9]{4})$')::bigint)
FROM public.erp_item_units u
WHERE u.unit_code ~ '^UNT[A-Za-z0-9]+[0-9]{4}$'
GROUP BY u.company_id,u.item_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT i.company_id,'item:'||left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3)),
       max(right(i.item_code,coalesce(cfg.serial_digits,3))::bigint)
FROM public.erp_items i
LEFT JOIN LATERAL (
  SELECT coalesce(nullif(
    (CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END)
      #>> '{item_segments,serial}','')::integer,3) AS serial_digits
  FROM public.erp_program_policies p
  WHERE p.company_id=i.company_id AND p.policy_key='code_generation_registry'
  ORDER BY p.updated_at DESC
  LIMIT 1
) cfg ON true
WHERE coalesce(cfg.serial_digits,3) BETWEEN 1 AND 8
  AND length(i.item_code)>coalesce(cfg.serial_digits,3)
  AND right(i.item_code,coalesce(cfg.serial_digits,3)) ~ '^[0-9]+$'
GROUP BY i.company_id,left(i.item_code,length(i.item_code)-coalesce(cfg.serial_digits,3))
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'unit-catalog:'||activity_code,max(right(unit_code,4)::bigint)
FROM public.erp_item_unit_catalog
WHERE unit_code ~ '^UNTAct[0-9]{2}[0-9]{4}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand-group:'||activity_code,max(right(group_code,2)::bigint)
FROM public.erp_brand_groups
WHERE group_code ~ '^BrgAct[0-9]{2}[0-9]{2}$'
GROUP BY company_id,activity_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'brand:'||brand_group_id::text,max(right(brand_code,4)::bigint)
FROM public.erp_brands
WHERE brand_code ~ '^BraBrgAct[0-9]{2}[0-9]{2}[0-9]{4}$'
  AND NOT (is_system=true AND brand_name='بدون علامة تجارية')
GROUP BY company_id,brand_group_id
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT company_id,'party-class:'||activity_code||':'||party_kind,max(right(classification_code,3)::bigint)
FROM public.erp_party_classifications
WHERE activity_code IS NOT NULL AND classification_code ~ '^(Ccl|Scl|Tcl)Act[0-9]{2}[0-9]{3}$'
GROUP BY company_id,activity_code,party_kind
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

INSERT INTO public.erp_code_sequences(company_id,sequence_key,last_value)
SELECT a.company_id,'party-activity:'||a.party_kind||':'||a.activity_code||':'||g.hierarchical_code,
       max(right(a.party_activity_code,4)::bigint)
FROM public.erp_party_activities a
JOIN public.erp_geographic_data g ON g.id=a.geographic_area_id AND g.company_id=a.company_id
WHERE a.party_activity_code ~ '^(Cus|Ven|Shp)Act[0-9]{2}[A-Za-z0-9]+[0-9]{4}$'
GROUP BY a.company_id,a.party_kind,a.activity_code,g.hierarchical_code
ON CONFLICT(company_id,sequence_key) DO UPDATE
SET last_value=greatest(public.erp_code_sequences.last_value,excluded.last_value),updated_at=now();

-- Record the revised policy structure without discarding existing policy keys.
UPDATE public.erp_program_policies p
SET policy_value=(
  CASE WHEN left(p.policy_value,1)='{' THEN p.policy_value::jsonb ELSE '{}'::jsonb END
  || jsonb_build_object(
    'activity_inheritance',jsonb_build_object(
      'item',true,'item_unit_catalog',true,'item_unit',true,
      'brand_group',true,'brand',true,'party_activity',true,'party_classification',true),
    'party_activity_code',jsonb_build_object(
      'customer_prefix','Cus','supplier_prefix','Ven','shipping_company_prefix','Shp',
      'geography','country_governorate_city_area','separator','none','serial_digits',4),
    'party_classification_code',jsonb_build_object(
      'customer_prefix','Ccl','supplier_prefix','Scl','shipping_company_prefix','Tcl',
      'activity_inherited',true,'separator','none')
  )
)::text,
updated_at=now()
WHERE p.policy_key='code_generation_registry';
