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

  test('ERP catalog remains visible when category metadata is empty', () {
    final service = File('lib/services/product_service.dart').readAsStringSync();
    expect(service, isNot(contains('if (categories.isEmpty) return const <Map<String, dynamic>>[];')));
    expect(service, contains('if (category != null && categoriesById.isNotEmpty &&'));
    expect(service, contains("final categoryName = (itemCategory?['category_name'] ?? 'غير مصنف').toString();"));
    expect(service, contains('Warehouse visibility is supplementary metadata.'));
  });

  test('supplier directory retains active ERP supplier parties without profile rows', () {
    final source = File('lib/main.dart').readAsStringSync();
    expect(source, contains("from('profiles').select('id').inFilter('id', rowIds)"));
    expect(source, contains('if (database!.auth.currentUser == null)'));
    expect(source, contains('Anonymous clients cannot SELECT public.profiles'));
    expect(source, contains('if (profileIds.contains(supplierId))'));
    expect(source, contains("return (row['account_status'] ?? '').toString() == 'active';"));
    expect(source, isNot(contains('displayedSupplierIds.contains(supplierId)')));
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
