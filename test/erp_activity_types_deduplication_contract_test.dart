import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String activityScreen;

  setUpAll(() {
    activityScreen = File('lib/erp/screens/erp_activity_types_screen.dart')
        .readAsStringSync();
  });

  test('activity grid only shows activities linked to the current company categories', () {
    expect(activityScreen, contains(".from('erp_item_categories')"));
    expect(activityScreen, contains(".eq('company_id', companyId)"));
    expect(activityScreen, contains('linkedActivityCodes.contains(code)'));
    expect(activityScreen, contains('لا توجد أنشطة مرتبطة بفئات'));
  });

  test('activity grid canonicalizes codes and collapses duplicate Arabic names', () {
    expect(activityScreen, contains('String _canonicalActivityCode(String value)'));
    expect(activityScreen, contains('String _normalizedActivityName(String value)'));
    expect(activityScreen, contains('final uniqueByName = <String, Map<String, String>>{};'));
    expect(activityScreen, contains('uniqueByName.putIfAbsent(identity, () => row)'));
  });
}
