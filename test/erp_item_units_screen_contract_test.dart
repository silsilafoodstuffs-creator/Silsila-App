import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String unitsScreen;
  late String policiesScreen;

  setUpAll(() {
    unitsScreen = File('lib/erp/screens/erp_item_units_screen.dart').readAsStringSync();
    policiesScreen = File('lib/erp/screens/erp_program_policies_screen.dart').readAsStringSync();
  });

  test('unit screen is Arabic-only and cleans trailing digits from display names', () {
    expect(unitsScreen, contains('String _cleanUnitName(dynamic value)'));
    expect(unitsScreen, contains('unit >= 1632 && unit <= 1641'));
    expect(unitsScreen, contains('unit >= 1776 && unit <= 1785'));
    expect(unitsScreen, contains("_cleanUnitName(row['unit_name_ar'])"));
    expect(unitsScreen, isNot(contains('unit_name_en')));
    expect(unitsScreen, isNot(contains('Unit name')));
  });

  test('unit rows sort by activity code then numeric unit code', () {
    expect(unitsScreen, contains('int _compareCode(String a, String b)'));
    expect(unitsScreen, contains("final activity = _compareCode(_s(a['activity_code']), _s(b['activity_code']))"));
    expect(unitsScreen, contains("_compareCode(_s(a['unit_code']), _s(b['unit_code']))"));
  });

  test('duplicate Arabic unit names are blocked within the same activity', () {
    expect(unitsScreen, contains('final seenNames = <String, Map<String, dynamic>>{}'));
    expect(unitsScreen, contains(r"final duplicateKey = '${_s(row['activity_code'])}|$normalizedName'"));
    expect(unitsScreen, contains('اسم الوحدة مكرر داخل النشاط نفسه'));
  });

  test('activity filter is compact while dropdown menu tap targets remain 48px', () {
    expect(unitsScreen, contains('maxWidth: 300'));
    expect(unitsScreen, contains('SizedBox(height: 40'));
    expect(unitsScreen, contains('itemHeight: 48'));
    expect(policiesScreen, contains('itemHeight: 48'));
    expect(policiesScreen, isNot(contains('itemHeight: 40')));
  });
}
