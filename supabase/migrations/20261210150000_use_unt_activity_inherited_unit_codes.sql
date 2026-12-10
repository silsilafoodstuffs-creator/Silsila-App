-- Standardize unit catalog codes as UNT + numeric activity code + 3-digit serial.
-- Keep item-level unit references aligned; purchase/sales line snapshots remain historical text.

DO $$
BEGIN
  CREATE TEMP TABLE _unit_code_map ON COMMIT DROP AS
  WITH source_rows AS (
    SELECT id, company_id, activity_code, unit_code AS old_code,
      regexp_replace(activity_code, '[^0-9]', '', 'g') AS activity_digits,
      row_number() OVER (
        PARTITION BY company_id, activity_code
        ORDER BY substring(unit_code FROM '([0-9]+)$')::bigint NULLS LAST, unit_code, id
      ) AS serial
    FROM public.erp_item_unit_catalog
  )
  SELECT id, company_id, activity_code, old_code, activity_digits,
    'UNT' || activity_digits || lpad(serial::text, 3, '0') AS new_code
  FROM source_rows;

  IF EXISTS (SELECT 1 FROM _unit_code_map WHERE activity_digits IS NULL OR activity_digits = '') THEN
    RAISE EXCEPTION 'Cannot generate UNT unit codes: an activity code has no numeric segment.';
  END IF;

  IF EXISTS (
    SELECT company_id, activity_code
    FROM _unit_code_map
    GROUP BY company_id, activity_code
    HAVING count(*) > 999
  ) THEN
    RAISE EXCEPTION 'Cannot generate UNT unit codes: an activity has more than 999 units.';
  END IF;

  IF EXISTS (
    SELECT company_id, old_code
    FROM _unit_code_map
    GROUP BY company_id, old_code
    HAVING count(DISTINCT new_code) > 1
  ) THEN
    RAISE EXCEPTION 'Cannot safely map a legacy unit code shared by multiple activities.';
  END IF;

  UPDATE public.erp_item_units iu
  SET unit_code = m.new_code,
      updated_at = now()
  FROM _unit_code_map m
  WHERE iu.company_id = m.company_id
    AND iu.unit_code = m.old_code;

  UPDATE public.erp_item_unit_catalog c
  SET unit_code = m.new_code,
      updated_at = now()
  FROM _unit_code_map m
  WHERE c.id = m.id;

  UPDATE public.erp_program_policies p
  SET policy_value = jsonb_build_object(
        'prefix', 'UNT',
        'digits', 3,
        'inheritance', 'يرث أرقام كود النشاط بعد UNT ثم يضاف 3 أرقام تسلسلية'
      )::text,
      updated_at = now()
  WHERE p.policy_key = 'code_type.unit'
    AND EXISTS (SELECT 1 FROM _unit_code_map m WHERE m.company_id = p.company_id);

  UPDATE public.erp_program_policies registry
  SET policy_value = jsonb_set(
        coalesce(nullif(registry.policy_value, '')::jsonb, '{}'::jsonb),
        '{types,unit}',
        jsonb_build_object(
          'prefix', 'UNT',
          'digits', 3,
          'inheritance', 'يرث أرقام كود النشاط بعد UNT ثم يضاف 3 أرقام تسلسلية'
        ),
        true
      )::text,
      updated_at = now()
  WHERE registry.policy_key = 'code_generation_registry'
    AND EXISTS (SELECT 1 FROM _unit_code_map m WHERE m.company_id = registry.company_id);
END $$;
