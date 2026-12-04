import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String source;

  setUpAll(() {
    source = File('lib/main.dart').readAsStringSync();
  });

  test('browse-by chips use the pink view-mode visual language', () {
    expect(source, contains('Center(\n                              child: FittedBox('));
    expect(source, contains('color: selected ? pink : const Color(0xFFFFE4F4)'));
    expect(source, contains('color: selected ? Colors.white : const Color(0xFF9A1768)'));
  });

  test('database subcategories are horizontal filter buttons beginning with All', () {
    final start = source.indexOf('Widget _catalogDatabaseSubcategories(String category)');
    final end = source.indexOf('Widget _catalogSubcategoryTree(', start);
    final section = source.substring(start, end);
    expect(section, contains("categoryButton('الكل')"));
    expect(section, contains('SingleChildScrollView('));
    expect(section, contains('scrollDirection: Axis.horizontal'));
    expect(section, contains('...names.map(categoryButton)'));
    expect(section, contains('...visibleProducts.map(_catalogListProduct)'));
    expect(section, isNot(contains('_categoryArtwork(name')));
  });

  test('image enlargement is an optional checkbox and is off by default', () {
    expect(source, contains('bool enlargeCategoryImages = false;'));
    expect(source, contains('value: enlargeCategoryImages,'));
    expect(source, contains('enlargeCategoryImages = checked ?? false;'));
    expect(source, isNot(contains("_catalogChoice('بدون صور'")));
    expect(source, contains('showProductImages = true;'));
  });

  test('welcome and entry screens show the transparent Silsila logo on purple', () {
    expect(source, contains('const SilsilaTransparentLogo('));
    expect(source, contains('width: 220,'));
    expect(source, contains('width: 210,'));
    expect(source, isNot(contains('Icons.warehouse_rounded')));
  });

  test('offers screen always shows add offer action and guards unauthorized users', () {
    expect(source, contains('onPressed: widget.canManage'));
    expect(source, contains("label: const Text('إضافة عرض'"));
    expect(source, contains('إضافة العروض متاحة لحساب المورد المعتمد أو إدارة النظام.'));
  });

  test('admin and guest activity lists are not narrowed to a single default activity', () {
    expect(source, contains('if (isAdmin || authId == null)'));
    expect(source, contains('getActivityNames(includeHidden: true)'));
    expect(source, contains('findActivity(activity, includeHidden: isAdmin || database?.auth.currentUser == null)'));
  });
}
