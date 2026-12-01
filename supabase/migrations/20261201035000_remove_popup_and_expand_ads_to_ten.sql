-- Permanently remove popup advertising and expand the scrolling poster carousel to ten slots.
ALTER TABLE public.erp_app_assets
  ADD COLUMN IF NOT EXISTS is_enabled boolean NOT NULL DEFAULT true;

-- Public carousel returns only enabled slots. Activity-specific ads take priority;
-- a missing or disabled activity slot falls back to the corresponding global slot.
CREATE OR REPLACE FUNCTION public.get_silsila_public_ads(p_activity_code text DEFAULT NULL)
RETURNS TABLE(
  display_name text,
  storage_path text,
  target_type text,
  target_code text,
  duration_seconds integer,
  mime_type text,
  activity_code text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO ''
AS $function$
  SELECT
    'إعلان ' || slots.slot_number::text,
    chosen.storage_path,
    chosen.target_type,
    chosen.target_code,
    chosen.duration_seconds,
    chosen.mime_type,
    chosen.activity_code
  FROM generate_series(1, 10) AS slots(slot_number)
  CROSS JOIN LATERAL (
    SELECT
      a.storage_path,
      a.target_type,
      a.target_code,
      a.duration_seconds,
      a.mime_type,
      a.activity_code
    FROM public.erp_app_assets AS a
    JOIN public.erp_managed_apps AS app
      ON app.id = a.app_id AND app.app_key = 'silsila'
    WHERE a.asset_type = 'banner_ad'
      AND a.display_name = 'إعلان ' || slots.slot_number::text
      AND a.is_enabled IS TRUE
      AND (
        (p_activity_code IS NULL AND a.activity_code IS NULL)
        OR
        (p_activity_code IS NOT NULL AND
          (a.activity_code = p_activity_code OR a.activity_code IS NULL))
      )
    ORDER BY
      CASE
        WHEN p_activity_code IS NOT NULL AND a.activity_code = p_activity_code THEN 0
        ELSE 1
      END,
      a.created_at DESC
    LIMIT 1
  ) AS chosen
  ORDER BY slots.slot_number;
$function$;

REVOKE ALL ON FUNCTION public.get_silsila_public_ads(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_silsila_public_ads(text) TO anon, authenticated;

-- No popup or startup-intro media is exposed by the public app anymore.
REVOKE ALL ON FUNCTION public.get_silsila_public_intro_ad(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_silsila_public_popup_ads(text) FROM PUBLIC, anon, authenticated;
DROP FUNCTION IF EXISTS public.get_silsila_public_intro_ad(text);
DROP FUNCTION IF EXISTS public.get_silsila_public_popup_ads(text);

DROP POLICY IF EXISTS erp_app_assets_public_banner_read ON public.erp_app_assets;
CREATE POLICY erp_app_assets_public_banner_read
ON public.erp_app_assets FOR SELECT TO anon, authenticated
USING (
  asset_type = 'banner_ad'
  AND display_name IN (
    'إعلان 1','إعلان 2','إعلان 3','إعلان 4','إعلان 5',
    'إعلان 6','إعلان 7','إعلان 8','إعلان 9','إعلان 10'
  )
  AND is_enabled IS TRUE
  AND EXISTS (
    SELECT 1
    FROM public.erp_managed_apps AS app
    WHERE app.id = app_id AND app.app_key = 'silsila'
  )
);
