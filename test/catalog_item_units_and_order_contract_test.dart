import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String app;
  late String productService;

  setUpAll(() {
    app = File('lib/main.dart').readAsStringSync();
    productService = File('lib/services/product_service.dart').readAsStringSync();
  });

  test('ERP catalogue loads selectable carton and inner units with conversion factors', () {
    expect(productService, contains("from('erp_item_units')"));
    expect(productService, contains('conversion_factor'));
    expect(productService, contains(".eq('is_selectable', true)"));
    expect(productService, contains("'units': unitsByItem"));
    expect(app, contains('Product forCatalogUnit(Map<String, dynamic> unitRow)'));
    expect(app, contains('price * factor'));
  });

  test('catalog unit selection updates the item stored in the cart', () {
    expect(app, contains('DropdownButtonFormField<String>('));
    expect(app, contains("_catalogSelectedUnitNames[key] = value"));
    expect(app, contains('cartProducts[key] = product.forCatalogUnit(chosen)'));
    expect(app, contains('addToCart(displayProduct)'));
  });

  test('catalog displays ERP image URLs when image bytes are not available', () {
    expect(productService, contains("'image_url': item['image_url']"));
    expect(app, contains("imageUrl: (row['image_url'] ?? '')"));
    expect(app, contains('Image.network(product.imageUrl!'));
  });

  test('catalog product artwork is placed on the right before product details in RTL', () {
    final start = app.indexOf('Widget _catalogListProduct(Product product)');
    final end = app.indexOf('Widget _quantityControl(', start);
    final card = app.substring(start, end);
    expect(card.indexOf('if (showProductImages)'), lessThan(card.indexOf('Expanded(')));
    expect(card, contains('Image.network(product.imageUrl!'));
  });

  test('Queen pasta shapes keep the approved catalog order', () {
    final start = app.indexOf('const pastaShapeOrder');
    expect(start, greaterThanOrEqualTo(0));
    final order = app.substring(start, start + 260);
    final names = <String>[
      'اسباكتي', 'قلم', 'مرمرية', 'شعرية', 'خواتم',
      'هلالية', 'ودع', 'قواقع', 'شريط', 'باقي الأشكال',
    ];
    var previous = -1;
    for (final name in names) {
      final position = order.indexOf(name);
      expect(position, greaterThan(previous), reason: 'Unexpected order for $name');
      previous = position;
    }
  });
  test('expanded subcategories display products directly without brand accordion', () {
    final start = app.indexOf('Widget _catalogSubcategoryTree(String category, List<Product> items)');
    final end = app.indexOf('List<Map<String, dynamic>> _catalogUnitsForProduct', start);
    final tree = app.substring(start, end);
    expect(tree, contains('items.map(_catalogListProduct)'));
    expect(tree, isNot(contains('expandedCatalogBrands')));
  });

  test('catalog quantity controls are vertically stacked beside the quantity', () {
    final start = app.indexOf('Widget _catalogListProduct(Product product)');
    final end = app.indexOf('Widget _quantityControl(', start);
    final row = app.substring(start, end);
    expect(row, contains('Column('));
    expect(row.indexOf('_quantityControl(Icons.add'), lessThan(row.indexOf('_quantityControl(Icons.remove')));
    expect(row, contains("Text('$quantity'"));
    expect(row, contains('final unitSummary'));
  });

  test('cart renders ERP product images instead of an icon-only leading widget', () {
    final start = app.indexOf('Widget cartPage()');
    final end = app.indexOf('Widget morePage()', start);
    final cart = app.substring(start, end);
    expect(cart, contains('product.imageBytes'));
    expect(cart, contains('Image.memory(product.imageBytes!'));
    expect(cart, contains('Image.network(product.imageUrl!'));
    expect(app, contains('cartProducts[entry.key] = product.copyWith(imageBytes: bytes)'));
  });

}
