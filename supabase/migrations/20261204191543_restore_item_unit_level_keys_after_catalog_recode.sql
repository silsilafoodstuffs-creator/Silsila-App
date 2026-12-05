-- Item-unit level keys are internal per-item identifiers, not master catalog codes.
-- The activity-inherited code policy applies to erp_item_unit_catalog only.
-- Restore the per-item LEVEL_1/2/3 keys expected by ErpItemUnitConversion.buildUnits.

DO $$
BEGIN
  IF EXISTS (
    SELECT 1
    FROM public.erp_item_units current_unit
    JOIN public.erp_item_units existing_level
      ON existing_level.item_id=current_unit.item_id
     AND existing_level.unit_code='LEVEL_' || current_unit.unit_level::text
     AND existing_level.id<>current_unit.id
    WHERE current_unit.unit_code LIKE 'Act%'
      AND current_unit.unit_level BETWEEN 1 AND 3
  ) THEN
    RAISE EXCEPTION 'Cannot restore internal unit-level keys because a duplicate level key already exists.';
  END IF;

  UPDATE public.erp_item_units
  SET unit_code='LEVEL_' || unit_level::text,
      updated_at=now()
  WHERE unit_code LIKE 'Act%'
    AND unit_level BETWEEN 1 AND 3;
END $$;
