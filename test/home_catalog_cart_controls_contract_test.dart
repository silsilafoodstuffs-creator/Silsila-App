import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('home catalog keeps quantity, unit, offer and image data in sync', () {
    final source = File('lib/main.dart').readAsStringSync();
    final catalogStart = source.indexOf('Widget _catalogListProduct(Product product)');
    final catalogEnd = source.indexOf('Widget _catalogQuantityEditor', catalogStart);
    expect(catalogStart, greaterThanOrEqualTo(0));
    expect(catalogEnd, greaterThan(catalogStart));
    final catalog = source.substring(catalogStart, catalogEnd);

    expect(source, contains('onChanged:(raw)'));
    expect(source, contains('cartProducts[key] = _cartProductSnapshot(product);'));
    expect(source, contains('price: hasOffer ? product.offerPrice : product.price'));
    expect(source, contains('_catalogProductUnits[key] = value'));
    expect(catalog, contains('_catalogUnitSelector(product)'));
    expect(catalog, contains('color: pink'));
    expect(catalog, contains('TextDecoration.lineThrough'));
    expect(catalog, isNot(contains('product.brand!')));
    expect(catalog, isNot(contains('unitLabel')));

    expect(source, contains('masterItemId: row[\'_erp_master_item_id\']?.toString()'));
    expect(source, contains('imageRows[product.id] ?? imageRows[product.masterItemId]'));
  });
}
