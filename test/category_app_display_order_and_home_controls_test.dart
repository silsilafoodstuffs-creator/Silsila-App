import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('ERP categories expose app display order while ERP grid stays code ordered', () {
    final screen = File('lib/erp/screens/erp_item_categories_screen.dart').readAsStringSync();
    final service = File('lib/services/category_service.dart').readAsStringSync();
    final migration = File('supabase/migrations/20261202011000_category_app_display_order.sql').readAsStringSync();

    expect(screen, contains("const DataColumn(label: Text('ترتيب الظهور في التطبيق'))"));
    expect(screen, contains("'app_display_order': int.tryParse"));
    expect(screen, contains("final byCode = _s(a['category_code']).compareTo(_s(b['category_code']));"));
    expect(screen, contains(".order('category_code')"));
    expect(service, contains("order('app_display_order').order('category_code')"));
    expect(migration, contains('add column if not exists app_display_order integer not null default 0'));
    expect(migration, contains('trg_erp_category_app_display_order'));
  });

  test('home catalog is fixed to list mode and browse controls remain fully visible', () {
    final source = File('lib/main.dart').readAsStringSync();
    final browseBy = source.indexOf("'تصفح حسب'");
    final imageOptions = source.indexOf('value: enlargeCategoryImages,');
    expect(source, contains('bool listViewMode = true;'));
    expect(source, isNot(contains("silsilaText('طريقة العرض')")));
    expect(source, isNot(contains('_viewModeButton(\\n')));
    expect(browseBy, greaterThanOrEqualTo(0));
    expect(imageOptions, greaterThan(browseBy));
    expect(source, contains('height: 40,'));
  });
}
