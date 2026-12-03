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
    expect(app, contains('DropdownButton<String>('));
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

  test('catalog subcategories are horizontal filters beginning with All', () {
    final start = app.indexOf('Widget _catalogDatabaseSubcategories(String category)');
    final end = app.indexOf('Widget _catalogSubcategoryTree(', start);
    final filters = app.substring(start, end);
    expect(filters, contains("categoryButton('الكل')"));
    expect(filters, contains('SingleChildScrollView('));
    expect(filters, contains('scrollDirection: Axis.horizontal'));
    expect(filters, contains('_catalogSelectedSubcategoryByCategory[category] = name'));
    expect(filters, isNot(contains('expandedCatalogSubcategories')));
  });

  test('catalog product name stays on one line and favorite sits below checkbox', () {
    final start = app.indexOf('Widget _catalogListProduct(Product product)');
    final end = app.indexOf('Widget _quantityControl(', start);
    final row = app.substring(start, end);
    expect(row, contains('maxLines: 1, softWrap: false'));
    expect(row.indexOf('Checkbox('), lessThan(row.indexOf('toggleProductFavorite(product)')));
    expect(row, contains('width: 30'));
  });

  test('catalog quantity controls are horizontal, borderless, and flank a wider field', () {
    final start = app.indexOf('Widget _catalogListProduct(Product product)');
    final end = app.indexOf('Widget _quantityControl(', start);
    final row = app.substring(start, end);
    expect(row.indexOf('_quantityControl(Icons.add'), lessThan(row.indexOf("Text('\$quantity'")));
    expect(row.indexOf("Text('\$quantity'"), lessThan(row.indexOf('_quantityControl(Icons.remove')));
    expect(row, contains('width: 42'));
    final controlStart = app.indexOf('Widget _quantityControl(');
    final controlEnd = app.indexOf('Widget favoritesPage(', controlStart);
    final control = app.substring(controlStart, controlEnd);
    expect(control, isNot(contains('Border.all')));
  });

  test('browse stays in list mode with transparent Silsila logo and controls below brand browsing', () {
    expect(app, contains('SilsilaTransparentLogo('));
    expect(app, isNot(contains("silsilaText('طريقة العرض')")));
    expect(app, isNot(contains("_viewModeButton(\n")));
    final browse = app.indexOf('تصفح حسب');
    final imageOptions = app.indexOf('صور مكبرة');
    expect(browse, greaterThanOrEqualTo(0), reason: 'Catalog entity browsing control must exist');
    expect(imageOptions, greaterThan(browse), reason: 'Image enlargement option must appear after entity browsing');
  });

  test('catalog formats units without spaces and shows offer price with crossed original price', () {
    expect(app, contains(r"'$largestUnit="), reason: 'Large unit is formatted as unit=factorSmallUnit');
    expect(app, contains(r"Text('عرض ${product.name}'"));
    expect(app, contains('TextDecoration.lineThrough'));
  });

  test('zero ERP balance is derived from movements less active reservations and shown grayscale', () {
    expect(productService, contains("from('erp_inventory_movements')"));
    expect(productService, contains("from('erp_stock_reservations')"));
    expect(productService, contains("from('erp_companies')"));
    expect(productService, contains("from('erp_warehouses')"));
    expect(productService, contains(".eq('status', 'active')"));
    expect(productService, contains('stockVisibleItemIds.contains'));
    expect(app, contains('product.hasStock == false'));
    expect(app, contains('ColorFilter.matrix'));
  });

  test('image enlargement is an optional checkbox and supplier mode defaults to Silsila', () {
    expect(app, contains('bool enlargeCategoryImages = false;'));
    expect(app, contains('bool showAllSupplierOffers = false;'));
    expect(app, contains('value: enlargeCategoryImages,'));
    expect(app, contains("_catalogChoice('مورد سلسلة'"));
    expect(app, contains("_catalogChoice('كل الموردين'"));
    expect(app, contains('textDirection: TextDirection.ltr'));
  });

  test('all supplier offers are grouped by product and sorted by effective price', () {
    expect(app, contains('Widget _catalogAllSupplierProductGroup(List<Product> offers)'));
    expect(app, contains('offers.sort((a, b) => _effectiveCatalogPrice(a).compareTo(_effectiveCatalogPrice(b)))'));
    expect(app, contains('supplier_public_details'));
    expect(app, contains("supplier?['logo_url']"));
    expect(app, contains('displayOffer.offerPrice'));
  });

  test('supplier browse expands into supplier-specific category chips and product rows', () {
    expect(app, contains('expandedSupplierIds.contains(id)'));
    expect(app, contains('_supplierSelectedSubcategoryById[id]'));
    expect(app, contains('filteredProducts.map(_catalogListProduct)'));
    expect(app, contains('supplierProducts.isEmpty'));
  });

  test('checkout rejects ERP master items without supplier offers and displays clean backend errors', () {
    final start = app.indexOf('Future<void> send() async {');
    expect(start, greaterThanOrEqualTo(0), reason: 'Checkout send handler must exist');
    final end = app.indexOf('\n  @override\n  Widget build(BuildContext context)', start);
    expect(end, greaterThan(start), reason: 'Checkout handler must end before the widget build method');
    final send = app.substring(start, end);
    expect(send, contains('غير مرتبط بعرض منشور من مورد معتمد. اختر عرض مورد متاحًا من قائمة الموردين.'));
    expect(send, contains('on PostgrestException catch (e)'));
    expect(send, contains('e.message.trim()'));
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
