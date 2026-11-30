import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('program policy catalogue never hides retained or legacy policies', () {
    final source = File('lib/erp/screens/erp_program_policies_screen.dart').readAsStringSync();

    expect(source, isNot(contains('_isHiddenInternalOrDuplicatePolicy')));
    expect(source, contains("final list = values.values.where((p) {"));
    expect(source, contains("if (tabs[tab] != 'الكل' && p['category'] != tabs[tab]) return false;"));
    expect(source, contains("Include database policies not represented by a dedicated editor"));
    expect(source, contains("values[key] = {"));
    expect(source, contains("final current = values.values.where((p) => tabs[tab] == 'الكل' || p['category'] == tabs[tab]).toList();"));
  });

  test('coding policy prefix defaults preserve the documented company, brand and category codes', () {
    final source = File('lib/erp/screens/erp_program_policies_screen.dart').readAsStringSync();

    expect(source, contains("'code_policy.company': {'prefix':'Com','digits':2}"));
    expect(source, contains("'brand_code': {'prefix': 'Bra', 'digits': 4, 'parent_digits': 0}"));
    expect(source, contains("'key':'brand_group','name':'مجموعات البراندات','en':'Brand groups','prefix':'Brg','digits':'2'"));
    expect(source, contains("'category_code.main': {'prefix': 'Cat'"));
    expect(source, contains("final legacy = RegExp(r'^([A-Za-z]{3})\\s*\\+\\s*(\\d+)').firstMatch(rawValue);"));
    expect(source, contains("'code_policy.company': {'prefix':'Com','digits':2}"));
  });
}
