-- Add explicit app visibility and temporary suspension controls for marketplace profiles and shipping companies.
-- Additive only: preserve existing rows, history, RLS policies, and Auth configuration.
BEGIN;

ALTER TABLE public.profiles
  ADD COLUMN IF NOT EXISTS show_in_app BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS is_suspended BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS suspension_ends_at TIMESTAMPTZ;

ALTER TABLE public.shipping_companies
  ADD COLUMN IF NOT EXISTS show_in_app BOOLEAN NOT NULL DEFAULT TRUE,
  ADD COLUMN IF NOT EXISTS is_suspended BOOLEAN NOT NULL DEFAULT FALSE,
  ADD COLUMN IF NOT EXISTS suspension_ends_at TIMESTAMPTZ;

CREATE INDEX IF NOT EXISTS idx_profiles_app_visibility_status
  ON public.profiles (account_status, show_in_app, is_suspended, suspension_ends_at);

CREATE INDEX IF NOT EXISTS idx_shipping_companies_app_visibility
  ON public.shipping_companies (is_active, show_in_app, is_suspended, suspension_ends_at);

COMMIT;
