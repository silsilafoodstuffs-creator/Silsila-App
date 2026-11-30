import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('activity coding migration preserves durable counters and valid SQL blocks', () {
    final migration = File(
      'supabase/migrations/20261130180000_activity_inherited_master_codes.sql',
    ).readAsStringSync();

    expect(migration, contains('CREATE TABLE IF NOT EXISTS public.erp_code_sequences'));
    expect(migration, contains('CREATE OR REPLACE FUNCTION public.erp_next_code_serial'));
    expect(migration, contains('ON CONFLICT(company_id,sequence_key) DO UPDATE'));
    expect(migration, contains('erp_prevent_party_kind_with_activity_links'));
    expect(migration, contains("DROP CONSTRAINT IF EXISTS erp_brand_groups_code_format"));
    expect(migration, contains("SET group_code='TMP'||replace(id::text,'-','')"));
    expect(migration, contains("SET brand_code='TMP'||replace(id::text,'-','')"));
    expect(migration, contains("SET unit_code='TMP'||replace(id::text,'-','')"));
    expect(migration, contains("NEW.activity_code !~ '^Act[0-9]{2}$'"));
    expect(migration, contains("WHERE a.code=NEW.activity_code AND a.is_active=true"));
    expect(migration, contains('NEW.category_id IS NOT DISTINCT FROM OLD.category_id'));
    expect(migration, contains('party_activity_code'));
    expect(migration, contains('Record the revised policy structure'));
    expect(migration.trimRight(), endsWith("WHERE p.policy_key='code_generation_registry';"));
    expect(migration.split(r'$function
  });

  test('party screen manages activity-specific party and geography links', () {
    final screen = File('lib/erp/screens/erp_parties_screen.dart').readAsStringSync();

    expect(screen, contains("from('erp_party_activities')"));
    expect(screen, contains("'activity_code':selectedLinkActivity"));
    expect(screen, contains("'geographic_area_id':selectedLinkArea"));
    expect(screen, contains("'classification_id':selectedLinkClassification"));
    expect(screen, contains("select('id,name_ar,name_en,activity_code,classification_code')"));
    expect(screen, contains("party_kind.eq.both"));
  });
}
).length.isOdd, isTrue);
  });

  test('party screen manages activity-specific party and geography links', () {
    final screen = File('lib/erp/screens/erp_parties_screen.dart').readAsStringSync();

    expect(screen, contains("from('erp_party_activities')"));
    expect(screen, contains("'activity_code':selectedLinkActivity"));
    expect(screen, contains("'geographic_area_id':selectedLinkArea"));
    expect(screen, contains("'classification_id':selectedLinkClassification"));
    expect(screen, contains("select('id,name_ar,name_en,activity_code,classification_code')"));
    expect(screen, contains("party_kind.eq.both"));
  });
}
