import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String app;
  late String parties;

  setUpAll(() {
    app = File('lib/main.dart').readAsStringSync();
    parties = File('lib/erp/screens/erp_parties_screen.dart').readAsStringSync();
  });

  test('administrators and guests can browse all activities together', () {
    expect(app, contains("canBrowseAllActivities ? <String>['الكل', ...allowedNames] : allowedNames"));
    expect(app, contains("activityType: activity == 'الكل' ? null : activity"));
    expect(app, isNot(contains("if (activity != 'الكل') query = query.eq('activity_type', activity)")));
    final supplierLoaderStart = app.indexOf('Future<void> loadLiveSuppliers()');
    final supplierLoaderEnd = app.indexOf('Future<void> loadLiveCustomers()', supplierLoaderStart);
    final supplierLoader = app.substring(supplierLoaderStart, supplierLoaderEnd);
    expect(supplierLoader, contains('supplier_directory is the authoritative public directory'));
    expect(supplierLoader, isNot(contains('displayedSupplierIds.contains(supplierId)')));
    expect(supplierLoader, contains("return (row['account_status'] ?? '').toString() == 'active';"));
    expect(supplierLoader, isNot(contains('activityType: activity')));
  });

  test('category browse has independent default-All subcategory and brand filters', () {
    expect(app, contains("selectedCatalogSubcategories[category] ?? 'الكل'"));
    expect(app, contains("selectedCatalogBrands[category] ?? 'الكل'"));
    expect(app, contains("_catalogFilterButton("));
    expect(app, contains("_catalogUniqueProducts(visible)"));
  });

  test('ERP supplier classification reads and writes business_classification', () {
    expect(parties, contains('business_classification'));
    expect(parties, contains("kind == 'supplier' ? row['business_classification'] : row['customer_type']"));
    expect(parties, contains("'business_classification':kind=='supplier' && cls!=null"));
    expect(parties, contains("kind == 'supplier' ? row['business_classification'] : row['customer_type']"));
  });

  test('welcome start screen keeps the Silsila logo visible', () {
    final start = app.indexOf('class WelcomeScreen');
    final end = app.indexOf('class ', start + 20);
    expect(start, greaterThanOrEqualTo(0));
    expect(end, greaterThan(start));
    expect(app.substring(start, end), contains('SilsilaTransparentLogo('));
  });
}
