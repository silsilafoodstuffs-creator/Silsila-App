import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String app;
  late String productService;
  late String quickTask;
  late String androidWorkflow;
  late String supplierService;
  late String partiesScreen;

  setUpAll(() {
    app = File('lib/main.dart').readAsStringSync();
    productService = File('lib/services/product_service.dart').readAsStringSync();
    quickTask = File('lib/erp/widgets/erp_quick_task_button.dart').readAsStringSync();
    androidWorkflow = File('.github/workflows/android-release.yml').readAsStringSync();
    supplierService = File('lib/services/supplier_service.dart').readAsStringSync();
    partiesScreen = File('lib/erp/screens/erp_parties_screen.dart').readAsStringSync();
  });

  test('public ERP suppliers are loaded only from the explicitly approved public view', () {
    expect(supplierService, contains("from('erp_supplier_public_directory')"));
    expect(supplierService, contains("query = query.eq('activity_code', cleanActivityCode)"));
    expect(app, contains('getPublicErpSuppliers('));
    expect(app, contains("'source': 'erp'"));
    expect(app, contains("if (supplier['source'] == 'erp')"));
    expect(app, contains('Load activity-scoped suppliers only after the new activity code is ready.'));
    expect(app, isNot(contains("from('erp_parties')")));
  });

  test('ERP supplier directory distinguishes ERP records from marketplace suppliers', () {
    final start = app.indexOf('Widget supplierDirectoryTile(Map<String, dynamic> supplier)');
    final end = app.indexOf('List<Map<String, dynamic>> _matchingDirectoryRecords', start);
    final tile = app.substring(start, end);
    expect(tile, contains("if (supplier['source'] == 'erp')"));
    expect(tile, contains('مورد ERP وافقت الشركة على إظهاره في دليل سلسلة.'));
    expect(tile, contains('expandedSupplierIds.contains(id)'));
    expect(tile, contains('if (!isErpParty)'));
  });

  test('ERP supplier screen controls publication and stores the public classification field', () {
    expect(partiesScreen, contains('عرض المورد في التطبيق'));
    expect(partiesScreen, contains('نشاط الظهور في التطبيق'));
    expect(partiesScreen, contains("'business_classification':kind=='supplier'"));
    expect(partiesScreen, contains("payload['show_in_app'] = showInApp"));
    expect(partiesScreen, contains("payload['activity_code'] = showInApp ? selectedActivityCode : null"));
    expect(partiesScreen, isNot(contains('party_name_en')));
    expect(partiesScreen, isNot(contains('name_en')));
  });

  test('supplier classification master data is loaded and shown in canonical order', () {
    expect(app, contains('canonicalSupplierClassifications'));
    expect(app, contains("from('erp_party_classifications')"));
    expect(app, contains("'supplier_type': row['business_classification']"));
    expect(app, contains('includeGroups: liveSupplierClassifications'));
    expect(app, contains("const supplierTypes = <String>[\n  'تاجر جملة جملة',\n  'تاجر جملة',\n  'شركة تصنيع',\n  'موزع معتمد',\n  'مندوب شركة',\n  'مستورد',\n];"));
    expect(app, contains("'تاجر جملة جملة'"));
    expect(app, contains("'شركة تصنيع'"));
    expect(app, contains("'موزع معتمد'"));
    final service = File('lib/services/supplier_service.dart').readAsStringSync();
    expect(service, contains('supplier_type'));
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

  test('catalog subcategories are horizontal filters and expand directly to product rows', () {
    final start = app.indexOf('Widget _catalogDatabaseSubcategories(String category)');
    final end = app.indexOf('Widget _catalogSubcategoryTree(', start);
    final filters = app.substring(start, end);
    expect(filters, contains("categoryButton('الكل')"));
    expect(filters, contains('scrollDirection: Axis.horizontal'));
    expect(filters, contains('_catalogSupplierOfferGroups(visibleProducts)'));
    final treeStart = app.indexOf('Widget _catalogSubcategoryTree(String category, List<Product> items)');
    final treeEnd = app.indexOf('List<Map<String, dynamic>> _catalogUnitsForProduct', treeStart);
    expect(app.substring(treeStart, treeEnd), contains('items.map(_catalogListProduct)'));
  });

  test('Queen pasta products keep the requested shape order', () {
    final start = app.indexOf('const pastaShapeOrder');
    expect(start, greaterThanOrEqualTo(0));
    final order = app.substring(start, start + 240);
    var previous = -1;
    for (final shape in ['اسباكتي', 'قلم', 'مرمرية', 'شعرية', 'خواتم', 'هلالية', 'ودع', 'قواقع', 'شريط', 'باقي الأشكال']) {
      final position = order.indexOf(shape);
      expect(position, greaterThan(previous));
      previous = position;
    }
  });

  test('cart displays product artwork and updates cached images after lazy loading', () {
    expect(app, contains('cartProducts[entry.key] = product.copyWith(imageBytes: bytes)'));
    final start = app.indexOf('Widget cartPage()');
    final end = app.indexOf('Widget morePage()', start);
    final cart = app.substring(start, end);
    expect(cart, contains('Image.memory(product.imageBytes!'));
    expect(cart, contains('Image.network(product.imageUrl!'));
  });

  test('supplier offers screen always exposes the add-offer action with permission guard', () {
    expect(app, contains("label: const Text('إضافة عرض'"));
    expect(app, contains('onPressed: widget.canManage'));
    expect(app, contains('إضافة العروض متاحة لحساب المورد المعتمد أو إدارة النظام.'));
  });

  test('image enlargement and hide-image options are independent optional checkboxes', () {
    expect(app, contains('Checkbox(\n                value: enlargeCategoryImages,'));
    expect(app, contains('Checkbox(\n                value: hideCategoryImages,'));
    expect(app, contains('bool enlargeCategoryImages = false;'));
    expect(app, contains('bool hideCategoryImages = false;'));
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
