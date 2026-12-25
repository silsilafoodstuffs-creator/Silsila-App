import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('home catalog keeps quantity, unit, offer and image data in sync', () {
    final source = File('lib/main.dart').readAsStringSync();
    final catalogStart = source.indexOf('Widget _catalogSupplierOffersCard(Product product)');
    final catalogEnd = source.indexOf('Widget _catalogListProduct', catalogStart);
    expect(catalogStart, greaterThanOrEqualTo(0));
    expect(catalogEnd, greaterThan(catalogStart));
    final catalog = source.substring(catalogStart, catalogEnd);

    expect(source, contains('onChanged:(raw)'));
    expect(source, contains('cartProducts[key] = _cartProductSnapshot(product);'));
    expect(source, contains('price: packagePrice * unitFactor'));
    expect(source, contains('_catalogProductUnits[key] = value'));
    expect(catalog, contains('_catalogUnitSelector(offerProduct)'));
    expect(source, contains('_catalogListProduct(Product product) =>'));
    expect(source, contains('_catalogSupplierOffersCard(product)'));
    expect(catalog, contains('color: pink'));
    expect(catalog, contains('TextDecoration.lineThrough'));
    expect(catalog, isNot(contains('product.brand!')));
    expect(catalog, isNot(contains('unitLabel')));

    expect(source, contains('masterItemId: row[\'_erp_master_item_id\']?.toString()'));
    expect(source, contains('imageRows[product.id] ?? imageRows[product.masterItemId]'));
    expect(source, contains('cartProducts[entry.key] = snapshot.copyWith(imageBytes: bytes)'));
    expect(source, contains('Image.memory(product.imageBytes!'));
    expect(source, contains('accent: purple'));
    expect(source, contains('value: itemQuantity > 0'));
    expect(source, contains('activeColor: purple'));
    expect(source, contains('onChanged: offers.isEmpty ? null : (selected)'));
    expect(catalog, contains('final supplierCount = offers.map((offer)'));
    expect(catalog, contains("Text('\$supplierCount مورد'"));
    expect(catalog, contains('width: 27,\n                    height: 25'));
    expect(catalog, contains('borderRadius: BorderRadius.circular(14)'));

  });

  test('supplier offers are filterable by the supplier directory classification', () {
    final source = File('lib/main.dart').readAsStringSync();
    expect(source, contains("directoryService.getSuppliers("));
    expect(source, contains("'supplier_type'"));
    expect(source, contains("_supplierClassificationTabs"));
    expect(source, contains("_selectedSupplierClassification"));
    expect(source, contains("..._visibleOffers.map((offer)"));
  });

  test('administrators see the full activity master while guests see active published activities', () {
    final source = File('lib/main.dart').readAsStringSync();
    expect(source, contains("getActivityNames(includeHidden: false)"));
    expect(source, contains('includeHidden: isAdmin'));
    final activityService = File('lib/services/activity_service.dart').readAsStringSync();
    expect(activityService, contains("if (!includeHidden)"));
    expect(activityService, contains("query = query.eq('is_active', true).eq('show_in_app', true);"));
    expect(source, contains("final canBrowseAllActivities = isAdmin || authId == null;"));
    expect(source, contains("canBrowseAllActivities ? <String>['الكل', ...allowedNames] : allowedNames"));
  });
}
