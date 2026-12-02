import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String activityScreen;

  setUpAll(() {
    activityScreen = File('lib/erp/screens/erp_activity_types_screen.dart')
        .readAsStringSync();
  });

  test('ERP activity grid reads the complete master catalogue without category-link filtering', () {
    expect(activityScreen, contains(".from('activity_types')"));
    expect(activityScreen, contains(".select('code,name,name_en,sort_order,is_active,show_in_app')"));
    expect(activityScreen, contains(".order('sort_order')"));
    expect(activityScreen, isNot(contains('linkedActivityCodes')));
    expect(activityScreen, contains("'نشط': master['is_active'] == true ? 'true' : 'false'"));
    expect(activityScreen, contains("'يظهر في التطبيق': master['show_in_app'] == true ? 'true' : 'false'"));
  });

  test('activity grid canonicalizes codes and collapses duplicate Arabic names', () {
    expect(activityScreen, contains('String _canonicalActivityCode(String value)'));
    expect(activityScreen, contains('String _normalizedActivityName(String value)'));
    expect(activityScreen, contains('uniqueActivityRows.putIfAbsent(identity, () => row)'));
    expect(activityScreen, contains("replaceAll(RegExp(r'[أإآٱ]'), 'ا')"));
  });
}
