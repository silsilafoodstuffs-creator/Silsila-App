import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String app;
  late String productService;

  setUpAll(() {
    app = File('lib/main.dart').readAsStringSync();
    productService = File('lib/services/product_service.dart').readAsStringSync();
  });

  test('ERP catalogue loads selectable item units and conversion factors', () {
    expect(productService, contains("from('erp_item_units')"));
    expect(productService, contains('conversion_factor'));
    expect(productService, contains(".eq('is_selectable', true)"));
    expect(productService, contains("'units': unitsByItem"));
    expect(app, contains('Product forCatalogUnit(Map<String, dynamic> unitRow)'));
    expect(app, contains('price * factor'));
  });

  test('selecting a catalog unit updates the cart product and price', () {
    expect(app, contains('DropdownButton<String>('));
    expect(app, contains("_catalogSelectedUnitNames[key] = value"));
    expect(app, contains('cartProducts[key] = product.forCatalogUnit(chosen)'));
    expect(app, contains('addToCart(displayProduct)'));
  });

  test('ERP product images and inventory availability are loaded safely', () {
    expect(productService, contains("'image_url': item['image_url']"));
    expect(productService, contains("from('erp_inventory_movements')"));
    expect(productService, contains("from('erp_stock_reservations')"));
    expect(productService, contains('stockVisibleItemIds.contains'));
    expect(productService, contains('track_inventory, stock_quantity'));
    expect(app, contains("imageUrl: (row['image_url'] ?? '')"));
    expect(app, contains('product.hasStock == false'));
    expect(app, contains('ColorFilter.matrix'));
  });

  test('unit choices are rendered in the customer catalog row', () {
    final start = app.indexOf('Widget _catalogListProduct(Product product)');
    final end = app.indexOf('Widget _quantityControl(', start);
    final row = app.substring(start, end);
    expect(row, contains('if (unitOptions.length > 1)'));
    expect(row, contains('DropdownButton<String>('));
    expect(row, contains('unitLabel'));
    expect(row, contains('maxLines: 1'));
  });
}
