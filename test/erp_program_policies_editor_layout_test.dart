import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('activity coding uses the shared editable prefix and digit editor', () {
    final source = File('lib/erp/screens/erp_program_policies_screen.dart').readAsStringSync();

    expect(source, contains("'activity_code': {'prefix':'ACT','digits':2}"));
    expect(source, contains("'key':'activity_code','category':'تكويدية'"));
    expect(source, contains("(p['key'] as String) == 'activity_code'"));
    expect(source, contains("'activity_code': {'prefix':'ACT','digits':2}"));
    expect(source, contains('"prefix":"ACT","digits":2,"automatic":true,"composite":false'));
    expect(source, contains("registryTypes['activity']"));
  });

  test('all persisted policy categories are reachable from tabs', () {
    final source = File('lib/erp/screens/erp_program_policies_screen.dart').readAsStringSync();

    expect(source, contains("'الهوية البصرية'"));
    expect(source, contains("final list = values.values.where((p) {"));
    expect(source, isNot(contains('_isHiddenInternalOrDuplicatePolicy')));
    expect(source, contains("Include database policies not represented by a dedicated editor"));
  });

  test('mandatory is a persisted checkbox column before activation', () {
    final source = File('lib/erp/screens/erp_program_policies_screen.dart').readAsStringSync();

    expect(source, contains("'is_mandatory':p['mandatory']==true"));
    expect(source, contains("p['mandatory']=row['is_mandatory']==true"));
    expect(source, contains("checkColumn('إلزامي', mandatory"));
    expect(source, contains("Text('إلزامي'"));
    expect(source, contains("padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2)"));
    expect(source, isNot(contains("if (mandatory) const Text('إلزامي'")));
  });

  test('coding validation permits same prefixes in independent code namespaces', () {
    final source = File('lib/erp/screens/erp_program_policies_screen.dart').readAsStringSync();

    expect(source, isNot(contains('usedCodePrefixes')));
    expect(source, contains("onChanged:(v)=>update('prefix',v),"));
    expect(source, contains("'category_prefix'] = 'Cat'"));
  });

  test('database migration persists mandatory state and repairs ACT and Cat prefixes', () {
    final migration = File('supabase/migrations/20261130153000_program_policy_mandatory_and_coding_editor.sql').readAsStringSync();

    expect(migration, contains('add column if not exists is_mandatory boolean not null default false'));
    expect(migration, contains('"prefix":"ACT"'));
    expect(migration, contains("'\"Cat\"'"));
  });
}
