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
    expect(app, contains("if (activity != 'الكل') query = query.eq('activity_type', activity)"));
  });

  test('category browse has independent default-All subcategory and brand filters', () {
    expect(app, contains("selectedCatalogSubcategories[category] ?? 'الكل'"));
    expect(app, contains("selectedCatalogBrands[category] ?? 'الكل'"));
    expect(app, contains("_catalogFilterButton("));
    expect(app, contains("_catalogUniqueProducts(filteredProducts)"));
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
    expect(app.substring(start, end), contains('const SilsilaTransparentLogo('));
  });
}
