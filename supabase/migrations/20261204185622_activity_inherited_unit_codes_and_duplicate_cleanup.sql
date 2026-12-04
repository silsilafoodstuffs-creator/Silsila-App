-- Unit codes inherit the complete activity code and append a three-digit serial.
-- Normalize count-bearing unit names before deduplicating catalog entries.
-- Preserve item-unit references by remapping their codes before deleting aliases.

DO $$
BEGIN
  CREATE TEMP TABLE _unit_code_migration_map ON COMMIT DROP AS
  WITH cleaned AS (
    SELECT c.id, c.company_id, c.activity_code, c.unit_code AS old_code,
      btrim(regexp_replace(
        regexp_replace(c.unit_name_ar, '\s*[（(][^()（）]*[0-9٠-٩۰-۹]+[^()（）]*[）)]', '', 'g'),
        '[0-9٠-٩۰-۹]+', '', 'g'
      )) AS raw_name
    FROM public.erp_item_unit_catalog c
  ),
  normalized AS (
    SELECT *, btrim(regexp_replace(raw_name, '[[:space:]]+', ' ', 'g')) AS clean_name
    FROM cleaned
  ),
  ranked AS (
    SELECT n.*,
      row_number() OVER (
        PARTITION BY company_id, activity_code, lower(clean_name)
        ORDER BY
          (SELECT count(*) FROM public.erp_item_units iu
           WHERE iu.company_id=n.company_id AND iu.unit_code=n.old_code) DESC,
          substring(old_code FROM '([0-9]+)$')::bigint NULLS LAST,
          old_code
      ) AS duplicate_rank
    FROM normalized n
  ),
  canonical AS (
    SELECT r.*,
      row_number() OVER (
        PARTITION BY company_id, activity_code
        ORDER BY substring(old_code FROM '([0-9]+)$')::bigint NULLS LAST, old_code
      ) AS serial
    FROM ranked r
    WHERE duplicate_rank=1
  )
  SELECT r.id, r.company_id, r.activity_code, r.old_code, r.clean_name,
    c.old_code AS canonical_old_code,
    (r.duplicate_rank=1) AS keep_row,
    c.activity_code || lpad(c.serial::text, 3, '0') AS new_code
  FROM ranked r
  JOIN canonical c
    ON c.company_id=r.company_id
   AND c.activity_code=r.activity_code
   AND lower(c.clean_name)=lower(r.clean_name);

  IF EXISTS (SELECT 1 FROM _unit_code_migration_map WHERE clean_name='') THEN
    RAISE EXCEPTION 'Unit cleanup would produce an empty unit name; migration stopped.';
  END IF;
  IF EXISTS (
    SELECT company_id, activity_code
    FROM _unit_code_migration_map
    WHERE keep_row
    GROUP BY company_id, activity_code
    HAVING count(*) > 999
  ) THEN
    RAISE EXCEPTION 'More than 999 unique units exist for an activity; migration stopped.';
  END IF;
  IF EXISTS (
    SELECT company_id, old_code
    FROM _unit_code_migration_map
    GROUP BY company_id, old_code
    HAVING count(DISTINCT new_code) > 1
  ) THEN
    RAISE EXCEPTION 'Legacy unit codes are ambiguous across activities; migration stopped.';
  END IF;

  UPDATE public.erp_item_units iu
  SET unit_code=m.new_code,
      unit_name=m.clean_name,
      updated_at=now()
  FROM _unit_code_migration_map m
  WHERE iu.company_id=m.company_id AND iu.unit_code=m.old_code;

  -- Transaction-line unit_code fields are display-name snapshots in current data.
  -- Remap only legacy catalog codes if any are present.
  UPDATE public.erp_purchase_lines pl
  SET unit_code=m.new_code
  FROM _unit_code_migration_map m
  WHERE pl.unit_code=m.old_code;

  UPDATE public.erp_sales_lines sl
  SET unit_code=m.new_code
  FROM _unit_code_migration_map m
  WHERE sl.unit_code=m.old_code;

  UPDATE public.erp_item_unit_catalog c
  SET unit_code=m.new_code,
      unit_name_ar=m.clean_name,
      updated_at=now()
  FROM _unit_code_migration_map m
  WHERE c.id=m.id AND m.keep_row;

  DELETE FROM public.erp_item_unit_catalog c
  USING _unit_code_migration_map m
  WHERE c.id=m.id AND NOT m.keep_row;

  UPDATE public.erp_program_policies p
  SET policy_value=jsonb_build_object(
        'prefix','Act',
        'digits',3,
        'inheritance','يرث كود النشاط بالكامل ثم يضاف 3 أرقام تسلسلية'
      )::text,
      updated_at=now()
  WHERE p.policy_key='code_type.unit'
    AND EXISTS (
      SELECT 1 FROM _unit_code_migration_map m
      WHERE m.company_id=p.company_id
    );

  UPDATE public.erp_program_policies registry
  SET policy_value=jsonb_set(
        coalesce(nullif(registry.policy_value,'')::jsonb,'{}'::jsonb),
        '{types,unit}',
        jsonb_build_object(
          'prefix','Act',
          'digits',3,
          'inheritance','يرث كود النشاط بالكامل ثم يضاف 3 أرقام تسلسلية'
        ),
        true
      )::text,
      updated_at=now()
  WHERE registry.policy_key='code_generation_registry'
    AND EXISTS (
      SELECT 1 FROM _unit_code_migration_map m
      WHERE m.company_id=registry.company_id
    );
END $$;
