-- Per-user favorites for registered shipping companies.
BEGIN;

CREATE TABLE IF NOT EXISTS public.shipping_company_favorites (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  shipping_company_id UUID NOT NULL REFERENCES public.shipping_companies(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT shipping_company_favorites_user_company_unique
    UNIQUE (user_id, shipping_company_id)
);

CREATE INDEX IF NOT EXISTS idx_shipping_company_favorites_company
  ON public.shipping_company_favorites(shipping_company_id);

ALTER TABLE public.shipping_company_favorites ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS shipping_company_favorites_select_own
  ON public.shipping_company_favorites;
CREATE POLICY shipping_company_favorites_select_own
  ON public.shipping_company_favorites
  FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

DROP POLICY IF EXISTS shipping_company_favorites_insert_own
  ON public.shipping_company_favorites;
CREATE POLICY shipping_company_favorites_insert_own
  ON public.shipping_company_favorites
  FOR INSERT TO authenticated
  WITH CHECK ((SELECT auth.uid()) = user_id);

DROP POLICY IF EXISTS shipping_company_favorites_delete_own
  ON public.shipping_company_favorites;
CREATE POLICY shipping_company_favorites_delete_own
  ON public.shipping_company_favorites
  FOR DELETE TO authenticated
  USING ((SELECT auth.uid()) = user_id);

GRANT SELECT, INSERT, DELETE ON public.shipping_company_favorites TO authenticated;

COMMIT;
