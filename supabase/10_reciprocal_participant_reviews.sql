-- Reciprocal participant ratings for customers, suppliers, and shipping companies.
-- A rating is accepted only for another participant in a completed order/delivery.
BEGIN;

ALTER TABLE public.reviews
  ADD COLUMN IF NOT EXISTS delivery_id uuid
  REFERENCES public.deliveries(id) ON DELETE SET NULL;

ALTER TABLE public.reviews
  DROP CONSTRAINT IF EXISTS reviews_reviewer_id_order_id_key;

CREATE UNIQUE INDEX IF NOT EXISTS reviews_participant_context_unique
  ON public.reviews (
    reviewer_id,
    reviewed_user_id,
    order_id,
    (COALESCE(delivery_id, '00000000-0000-0000-0000-000000000000'::uuid))
  )
  WHERE order_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_reviews_reviewed_user_created
  ON public.reviews (reviewed_user_id, created_at DESC);

DROP POLICY IF EXISTS reviews_create_own ON public.reviews;
DROP POLICY IF EXISTS "reviews_create_own" ON public.reviews;

CREATE POLICY reviews_create_own
ON public.reviews
FOR INSERT TO authenticated
WITH CHECK (
  reviewer_id = (SELECT auth.uid())
  AND order_id IS NOT NULL
  AND reviewed_user_id <> (SELECT auth.uid())
  AND EXISTS (
    SELECT 1
    FROM public.orders o
    WHERE o.id = reviews.order_id
      AND (
        (
          (o.customer_id = (SELECT auth.uid()) OR o.supplier_id = (SELECT auth.uid()))
          AND (
            (o.customer_id = (SELECT auth.uid()) AND o.supplier_id = reviews.reviewed_user_id)
            OR
            (o.supplier_id = (SELECT auth.uid()) AND o.customer_id = reviews.reviewed_user_id)
            OR EXISTS (
              SELECT 1
              FROM public.deliveries d
              JOIN public.shipping_companies sc ON sc.id = d.shipping_company_id
              WHERE d.id = reviews.delivery_id
                AND d.order_id = o.id
                AND lower(trim(d.status)) IN ('delivered', 'تم التسليم', 'completed', 'مكتمل')
                AND sc.profile_id = reviews.reviewed_user_id
                AND sc.is_active = true
            )
          )
          AND (
            lower(trim(o.status)) IN ('delivered', 'تم التسليم', 'completed', 'مكتمل')
            OR EXISTS (
              SELECT 1
              FROM public.deliveries d
              WHERE d.id = reviews.delivery_id
                AND d.order_id = o.id
                AND lower(trim(d.status)) IN ('delivered', 'تم التسليم', 'completed', 'مكتمل')
            )
          )
        )
        OR EXISTS (
          SELECT 1
          FROM public.deliveries d
          JOIN public.shipping_companies sc ON sc.id = d.shipping_company_id
          WHERE d.id = reviews.delivery_id
            AND d.order_id = o.id
            AND lower(trim(d.status)) IN ('delivered', 'تم التسليم', 'completed', 'مكتمل')
            AND sc.profile_id = (SELECT auth.uid())
            AND sc.is_active = true
            AND reviews.reviewed_user_id IN (o.customer_id, o.supplier_id)
        )
      )
  )
);

COMMIT;