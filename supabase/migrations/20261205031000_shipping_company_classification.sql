-- Add an admin-managed classification to shipping companies for app favorites filters.
ALTER TABLE public.shipping_companies
  ADD COLUMN IF NOT EXISTS classification TEXT NOT NULL DEFAULT 'غير مصنف';

CREATE OR REPLACE FUNCTION public.admin_list_shipping_companies_with_classification()
RETURNS TABLE (
  id UUID,
  profile_id UUID,
  name TEXT,
  phone TEXT,
  is_active BOOLEAN,
  classification TEXT,
  created_at TIMESTAMPTZ
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = auth.uid() AND p.role = 'admin'
  ) THEN
    RAISE EXCEPTION 'هذه العملية متاحة لإدارة النشاط فقط';
  END IF;

  RETURN QUERY
  SELECT sc.id, sc.profile_id, sc.name, sc.phone, sc.is_active,
         COALESCE(NULLIF(btrim(sc.classification), ''), 'غير مصنف'),
         sc.created_at
  FROM public.shipping_companies sc
  ORDER BY sc.name
  LIMIT 200;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_set_shipping_company_classification(
  p_company_id UUID,
  p_classification TEXT
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_result JSONB;
  v_classification TEXT := COALESCE(NULLIF(btrim(p_classification), ''), 'غير مصنف');
BEGIN
  IF auth.uid() IS NULL OR NOT EXISTS (
    SELECT 1 FROM public.profiles p
    WHERE p.id = auth.uid() AND p.role = 'admin'
  ) THEN
    RAISE EXCEPTION 'هذه العملية متاحة لإدارة النشاط فقط';
  END IF;

  IF p_company_id IS NULL THEN
    RAISE EXCEPTION 'معرّف شركة الشحن مطلوب';
  END IF;

  UPDATE public.shipping_companies
     SET classification = v_classification
   WHERE id = p_company_id
   RETURNING to_jsonb(shipping_companies.*) INTO v_result;

  IF v_result IS NULL THEN
    RAISE EXCEPTION 'شركة الشحن غير موجودة';
  END IF;

  RETURN v_result;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_shipping_companies_with_classification() FROM PUBLIC;
REVOKE ALL ON FUNCTION public.admin_set_shipping_company_classification(UUID, TEXT) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.admin_list_shipping_companies_with_classification() TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_shipping_company_classification(UUID, TEXT) TO authenticated;
