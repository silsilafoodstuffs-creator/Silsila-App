import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('catalog always renders categories as vertical lists without a view-mode selector', () {
    final source = File('lib/main.dart').readAsStringSync();
    expect(source, isNot(contains("silsilaText('طريقة العرض')")));
    expect(source, isNot(contains("label: 'شبكي'")));
    expect(source, isNot(contains("label: 'قائمة'")));
    expect(source, contains('...categoryBrowseNames.map((category)'));
    expect(source, isNot(contains('if (listViewMode)')));
  });

  test('catalog image options are mutually exclusive and default unchecked', () {
    final source = File('lib/main.dart').readAsStringSync();
    expect(source, contains('bool enlargeCategoryImages = false;'));
    expect(source, contains('bool hideCategoryImages = false;'));
    expect(source, contains('if (next) enlargeCategoryImages = false;'));
    expect(source, contains('hideCategoryImages = false; showProductImages = true;'));
    expect(source, contains('if (next) enlargeCategoryImages = false;'));
    expect(source, contains("_browseModeOption('بدون صور'"));
  });

  test('catalog always expands equivalent products into supplier offers and sorts by effective price', () {
    final source = File('lib/main.dart').readAsStringSync();
    expect(source, isNot(contains("label: 'كل الموردين'")));
    expect(source, contains('_catalogSupplierOffersCard(product)'));
    expect(source, contains('_catalogProductGroupKey(candidate) == groupKey'));
    expect(source, contains('_catalogEffectiveSmallUnitPrice(a).compareTo'));
    expect(source, contains("details?['logo_url']"));
    expect(source, contains('_catalogSupplierOfferLine'));
  });

  test('supplier logos are loaded in bulk from the approved public details view', () {
    final service = File('lib/services/supplier_service.dart').readAsStringSync();
    expect(service, contains(".from('supplier_public_details')"));
    expect(service, contains(".select('supplier_id, business_name, logo_url, minimum_invoice"));
    expect(service, contains(".inFilter('supplier_id', ids)"));
  });
}
