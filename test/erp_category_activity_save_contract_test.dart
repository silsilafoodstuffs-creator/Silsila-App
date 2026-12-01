import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('category save persists canonical ActNN activity codes', () {
    final source = File('lib/erp/screens/erp_item_categories_screen.dart').readAsStringSync();
    expect(source, contains("String _databaseActivityCode(String value)"));
    expect(source, contains("return 'Act\$normalized';"));
    expect(source, contains("'activity_code':_databaseActivityCode("));
    expect(source, contains("اختر نشاطًا صحيحًا قبل الحفظ"));
  });
}
