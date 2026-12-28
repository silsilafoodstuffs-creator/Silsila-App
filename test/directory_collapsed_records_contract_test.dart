import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String app;

  setUpAll(() {
    app = File('lib/main.dart').readAsStringSync();
  });

  test('supplier customer and shipping records use the catalog expand and collapse pattern', () {
    expect(app, contains("final Set<String> expandedDirectoryRecords = <String>{};"));
    expect(app, contains("final Set<String> selectedDirectoryRecords = <String>{};"));
    expect(app, contains("Widget _directoryEntityTile({"));
    expect(app, contains("final expanded = expandedDirectoryRecords.contains(key);"));
    expect(app, contains("Icon(expanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded"));
    expect(app, isNot(contains("_directoryDetailsToggle(")));
    expect(app, isNot(contains("إخفاء البيانات")));
    expect(app, contains("value: selectedDirectoryRecords.contains(key)"));
    expect(app, contains("if (expanded)"));
  });

  test('directory rows keep selection and favorites beside the entity name', () {
    final start = app.indexOf("Widget _directoryEntityTile({");
    final end = app.indexOf("Widget supplierDirectoryTile(", start);
    final tile = app.substring(start, end);
    expect(tile.indexOf("Checkbox("), lessThan(tile.indexOf("IconButton(")));
    expect(tile, contains("selectedDirectoryRecords.add(key)"));
    expect(tile, contains("Icons.favorite_rounded"));
    expect(tile, contains(r"Text('$count $countLabel'"));
  });

  test('supplier rows show their products with the same collapsed item groups', () {
    expect(app, contains("final supplierProducts = allProducts.where((product) => product.supplierId == id).toList();"));
    expect(app, contains("final uniqueProductCount = supplierProducts.map(_catalogProductGroupKey).toSet().length;"));
    expect(app, contains("showProductsAction: true"));
    expect(app, contains("label: const Text('أصناف المورد')"));
    expect(app, contains("label: const Text('اذهب لصفحته')"));
    expect(app, contains(": _catalogItemBrowseGroups(relatedProducts);"));
  });

  test('customer and shipping rows share the same expandable directory tile', () {
    expect(app, contains(".map(customerDirectoryTile).toList()"));
    expect(app, contains("itemBuilder: customerDirectoryTile"));
    expect(app, contains(".map(shippingDirectoryTile).toList()"));
    expect(app, contains("itemBuilder: shippingDirectoryTile"));
    expect(app, contains("onOpen: () => openPage(name, SimpleListPage("));
  });

  test('customer and supplier details are structured into labeled information rows', () {
    expect(app, contains("_directoryInfoRow(Icons.location_on_outlined, 'الموقع'"));
    expect(app, contains("_directoryInfoRow(Icons.payments_outlined, 'قيمة الفاتورة'"));
    expect(app, contains("_directoryInfoRow(Icons.inventory_2_outlined, 'عدد الكراتين'"));
    expect(app, contains("_directoryInfoRow(Icons.account_balance_wallet_outlined, 'السداد'"));
    expect(app, contains("fontFamily: 'Tajawal', fontSize: 11"));
  });

  test('classification counters appear before artwork with catalog typography', () {
    final rowStart = app.indexOf("trailing: Row(\n                  textDirection: TextDirection.ltr");
    final counter = app.indexOf(r"Text('${members.length} $countLabel'", rowStart);
    final artwork = app.indexOf("_directoryLeading(icon)", rowStart);
    expect(rowStart, greaterThan(0));
    expect(counter, greaterThan(rowStart));
    expect(artwork, greaterThan(counter));
    expect(app, contains("fontFamily: 'Tajawal', fontSize: 11"));
  });
}
