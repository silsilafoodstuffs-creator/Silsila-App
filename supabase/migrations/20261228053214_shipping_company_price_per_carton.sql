-- Store a fixed shipping rate when a company charges by carton.
-- Additive and safe to re-run; existing shipping company records remain unchanged.
ALTER TABLE public.shipping_companies
  ADD COLUMN IF NOT EXISTS price_per_carton numeric(12,2);
