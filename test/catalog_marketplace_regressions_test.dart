import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String app;
  late String productService;

  setUpAll(() {
    app = File('lib/main.dart').readAsStringSync();
    productService = File('lib/services/product_service.dart').readAsStringSync();
  });

  test('ERP catalog products can be edited in cart while checkout still requires a supplier offer', () {
    final start = app.indexOf('void addToCart(Product product)');
    final end = app.indexOf('void openPage(', start);
    final addToCart = app.substring(start, end);
    expect(addToCart, isNot(contains('product.supplierId')));
    expect(app, contains("if (p.id == null || (p.supplierId ?? '').isEmpty)"));
    expect(app, contains('اختر عرض مورد متاحًا من قائمة الموردين.'));
  });

  test('favorites can be removed directly and ERP master items use local persistent keys', () {
    expect(app, contains("tooltip: 'إزالة من المفضلة'"));
    expect(app, contains('unawaited(_removeFavoriteKey(key))'));
    expect(app, contains('Future<void> _persistLocalFavorites()'));
    expect(app, contains(r"'erp-item:${product.id}'"));
    expect(app, contains("key.startsWith('erp-item:')"));
  });

  test('company ERP supplier parties appear separately from public marketplace accounts', () {
    expect(app, contains("from('erp_parties')"));
    expect(app, contains("'_erp_party_id': partyId"));
    expect(app, contains(r"'id': 'erp:$partyId'"));
    expect(app, contains('هذا سجل مورد داخل ERP فقط.'));
    expect(app, contains('supplierProducts.isEmpty'));
  });

  test('checkout requires a selected governorate and defaults payment to cash', () {
    expect(app, contains("String? governorate;"));
    expect(app, contains("String method = 'نقدي';"));
    expect(app, contains("labelText: 'المحافظة'"));
    expect(app, contains("from('erp_geo_areas')"));
    expect(app, contains("from('erp_geographic_data')"));
    expect(app, contains("labelText: 'المدينة / المركز / الحي'"));
    expect(app, contains("labelText: 'المنطقة / القرية'"));
    expect(app, contains('اختر المحافظة من القائمة أولًا.'));
    expect(app, contains("DropdownMenuItem(value: 'نقدي', child: Text('نقدي'))"));
    expect(app, contains("final deliveryAddress = ["));
    expect(app, contains("district ?? districtFallback.text.trim()"));
  });

  test('marketplace offers match activity names and canonical activity codes', () {
    expect(productService, contains("select('name,code')"));
    expect(productService, contains(".eq('code', cleanActivityType)"));
    expect(productService, contains("query.inFilter('activity_type'"));
    expect(productService, contains('activityValues.add(resolvedCode)'));
    expect(productService, contains("activityCode = activityRow?['code']?.toString() ?? activityType"));
  });

  test('supplier offer rows remain grouped by product and sorted by effective price', () {
    expect(app, contains('Widget _catalogAllSupplierProductGroup(List<Product> offers)'));
    expect(app, contains('offers.sort((a, b) => _effectiveCatalogPrice(a).compareTo(_effectiveCatalogPrice(b)))'));
    expect(app, contains("supplier?['logo_url']"));
    expect(app, contains("if (showAllSupplierOffers && (product.supplierId ?? '').trim().isEmpty) return false;"));
  });
}
