import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String activityScreen;

  setUpAll(() {
    activityScreen = File('lib/erp/screens/erp_activity_types_screen.dart')
        .readAsStringSync();
  });

  test('ERP activity administration loads hidden and inactive master activities', () {
    final queryStart = activityScreen.indexOf('final masterRows = await db');
    final queryEnd = activityScreen.indexOf('final workspaceByCode', queryStart);
    expect(queryStart, greaterThanOrEqualTo(0));
    expect(queryEnd, greaterThan(queryStart));
    final masterQuery = activityScreen.substring(queryStart, queryEnd);

    expect(masterQuery, contains(".from('activity_types')"));
    expect(masterQuery, contains(".select('code,name,name_en,sort_order,is_active,show_in_app')"));
    expect(masterQuery, contains(".order('sort_order')"));
    expect(masterQuery, isNot(contains(".eq('is_active', true)")));
    expect(masterQuery, isNot(contains(".eq('show_in_app', true)")));
  });

  test('activity status and app visibility reflect the database master row', () {
    expect(
      activityScreen,
      contains("'نشط': master['is_active'] == true ? 'true' : 'false'"),
    );
    expect(
      activityScreen,
      contains("'يظهر في التطبيق': master['show_in_app'] == true ? 'true' : 'false'"),
    );
  });
  test('activity deletion checks master references before clearing workspace overlays', () {
    final singleStart = activityScreen.indexOf('Future<void> _deleteActivityRow');
    final bulkStart = activityScreen.indexOf('Future<void> _delete() async', singleStart);
    expect(singleStart, greaterThanOrEqualTo(0));
    expect(bulkStart, greaterThan(singleStart));
    final singleDelete = activityScreen.substring(singleStart, bulkStart);
    final bulkDelete = activityScreen.substring(bulkStart);

    expect(
      singleDelete.indexOf("from('activity_types').delete()"),
      lessThan(singleDelete.indexOf('_service.deleteRecord')),
    );
    expect(
      bulkDelete.indexOf("from('activity_types').delete()"),
      lessThan(bulkDelete.indexOf('_service.deleteRecord')),
    );
  });

}
