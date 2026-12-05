-- Support ERP-backed supplier IDs in favorites and add customer favorites.
-- supplier_directory combines profiles and ERP parties, so supplier_id cannot
-- be constrained to profiles(id) only.
ALTER TABLE public.supplier_favorites
  DROP CONSTRAINT IF EXISTS supplier_favorites_supplier_id_fkey;

-- Customer directory is profile-backed; user_id/customer_id remain profile FKs.
CREATE TABLE IF NOT EXISTS public.customer_favorites (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  customer_id UUID NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  CONSTRAINT customer_favorites_user_customer_unique UNIQUE (user_id, customer_id),
  CONSTRAINT customer_favorites_not_self CHECK (user_id <> customer_id)
);

CREATE INDEX IF NOT EXISTS idx_customer_favorites_customer
  ON public.customer_favorites(customer_id);

ALTER TABLE public.customer_favorites ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS customer_favorites_select_own ON public.customer_favorites;
CREATE POLICY customer_favorites_select_own
  ON public.customer_favorites FOR SELECT TO authenticated
  USING ((SELECT auth.uid()) = user_id);

DROP POLICY IF EXISTS customer_favorites_insert_own ON public.customer_favorites;
CREATE POLICY customer_favorites_insert_own
  ON public.customer_favorites FOR INSERT TO authenticated
  WITH CHECK ((SELECT auth.uid()) = user_id);

DROP POLICY IF EXISTS customer_favorites_delete_own ON public.customer_favorites;
CREATE POLICY customer_favorites_delete_own
  ON public.customer_favorites FOR DELETE TO authenticated
  USING ((SELECT auth.uid()) = user_id);

GRANT SELECT, INSERT, DELETE ON public.customer_favorites TO authenticated;
