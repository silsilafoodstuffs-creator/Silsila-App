-- Restore the dedicated startup intro advertisement.
-- Only the separate slot named "إعلان منبثق" is removed; "إعلان البداية" remains active.
CREATE OR REPLACE FUNCTION public.get_silsila_public_intro_ad(p_activity_code text DEFAULT NULL)
RETURNS TABLE(
  display_name text,
  storage_path text,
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
    chosen.display_name,
    chosen.storage_path,
    chosen.duration_seconds,
    chosen.mime_type,
    chosen.activity_code
  FROM (
    SELECT
      a.display_name,
      a.storage_path,
      a.duration_seconds,
      a.mime_type,
      a.activity_code
    FROM public.erp_app_assets AS a
    JOIN public.erp_managed_apps AS app
      ON app.id = a.app_id AND app.app_key = 'silsila'
    WHERE a.asset_type = 'intro_ad'
      AND a.display_name = 'إعلان البداية'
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
  ) AS chosen;
$function$;

REVOKE ALL ON FUNCTION public.get_silsila_public_intro_ad(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_silsila_public_intro_ad(text) TO anon, authenticated;
