ALTER TABLE public.erp_managed_apps
  ADD COLUMN IF NOT EXISTS ticker_enabled boolean NOT NULL DEFAULT true;

CREATE OR REPLACE FUNCTION public.get_silsila_public_ticker_enabled()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = ''
AS $function$
  SELECT COALESCE((
    SELECT app.ticker_enabled
    FROM public.erp_managed_apps app
    WHERE app.app_key = 'silsila'
      AND app.status = 'active'
    ORDER BY app.created_at
    LIMIT 1
  ), true);
$function$;

REVOKE ALL ON FUNCTION public.get_silsila_public_ticker_enabled() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_silsila_public_ticker_enabled() TO anon, authenticated;
