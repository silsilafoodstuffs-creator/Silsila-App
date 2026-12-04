import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String app;
  late String productService;
  late String quickTask;
  late String androidWorkflow;

  setUpAll(() {
    app = File('lib/main.dart').readAsStringSync();
    productService = File('lib/services/product_service.dart').readAsStringSync();
    quickTask = File('lib/erp/widgets/erp_quick_task_button.dart').readAsStringSync();
    androidWorkflow = File('.github/workflows/android-release.yml').readAsStringSync();
  });

  test('ERP supplier master parties remain distinct from marketplace accounts', () {
    expect(app, contains("from('erp_parties')"));
    expect(app, contains("'_erp_party_id': partyId"));
    expect(app, contains("'id': 'erp:$partyId'"));
    expect(app, contains('هذا سجل مورد داخل ERP فقط.'));
  });

  test('ERP supplier directory distinguishes ERP records from marketplace suppliers', () {
    final start = app.indexOf('Widget supplierDirectoryTile(Map<String, dynamic> supplier)');
    final end = app.indexOf('List<Map<String, dynamic>> _matchingDirectoryRecords', start);
    final tile = app.substring(start, end);
    expect(tile, contains('هذا سجل مورد داخل ERP فقط.'));
    expect(tile, contains('expandedSupplierIds.contains(id)'));
    expect(tile, contains('if (!isErpParty)'));
  });

  test('ERP favorites persist locally and can be removed directly', () {
    expect(app, contains('Future<void> _persistLocalFavorites()'));
    expect(app, contains("key.startsWith('erp-item:')"));
    expect(app, contains('Future<void> _removeFavoriteKey(String key)'));
    expect(app, contains("tooltip: 'إزالة من المفضلة'"));
    expect(app, contains('unawaited(_removeFavoriteKey(key))'));
  });

  test('checkout uses shared geography and requires a valid governorate', () {
    expect(app, contains("from('erp_geo_areas')"));
    expect(app, contains("from('erp_geographic_data')"));
    expect(app, contains("labelText: 'المحافظة'"));
    expect(app, contains('اختر المحافظة من القائمة أولًا.'));
    expect(app, contains("String method = 'نقدي';"));
    expect(app, contains('غير مرتبط بعرض منشور من مورد معتمد'));
  });

  test('marketplace supplier offers match activity name and canonical code', () {
    expect(productService, contains("select('name,code')"));
    expect(productService, contains(".eq('code', cleanActivityType)"));
    expect(productService, contains("query.inFilter('activity_type'"));
  });

  test('Android release pins and verifies the NDK and quick tasks await callbacks', () {
    expect(androidWorkflow, contains('Install pinned Android NDK with clean retry'));
    expect(androidWorkflow, contains('27.0.12077973'));
    expect(quickTask, contains('await onPressed!();'));
  });
}
