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
    expect(screen, contains('The category code is the canonical ordering for every level.'));
    expect(service, contains("order('app_display_order').order('category_code')"));
    expect(migration, contains('add column if not exists app_display_order integer not null default 0'));
    expect(migration, contains('trg_erp_category_app_display_order'));
  });

  test('home view mode selector appears before browse-by controls and is pink', () {
    final source = File('lib/main.dart').readAsStringSync();
    final viewMode = source.indexOf("silsilaText('طريقة العرض')");
    final browseBy = source.indexOf("'تصفح حسب'");
    expect(viewMode, greaterThanOrEqualTo(0));
    expect(browseBy, greaterThan(viewMode));
    expect(source, contains('color: const Color(0xFFFFE4F4)'));
    expect(source, contains('color: selected ? pink : Colors.transparent'));
    expect(source, contains('Color(0xFF6C25A8)'));
  });
}
