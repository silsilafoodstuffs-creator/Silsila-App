import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String source;

  setUpAll(() {
    source = File('lib/main.dart').readAsStringSync();
  });

  test('browse-by chips use the pink view-mode visual language', () {
    expect(source, contains('Center(\n                              child: Text('));
    expect(source, contains('color: selected ? pink : const Color(0xFFFFE4F4)'));
    expect(source, contains('color: selected ? Colors.white : const Color(0xFF9A1768)'));
  });

  test('expanded categories expose independent subcategory and brand filters', () {
    final start = source.indexOf('Widget _catalogDatabaseSubcategories(String category)');
    final end = source.indexOf('Widget _catalogSubcategoryTree', start);
    final section = source.substring(start, end);
    expect(section, contains('_catalogFilterButton('));
    expect(section, contains('selectedCatalogSubcategories[category]'));
    expect(section, contains('selectedCatalogBrands[category]'));
    expect(section, contains("label: 'الكل'"));
    expect(section, contains('filteredProducts'));
    expect(section, contains('SingleChildScrollView('));
  });

  test('home browse filters keep category, brand, and item modes distinct and compact', () {
    expect(source, contains("_browseModeOption('بالبراند'"));
    expect(source, contains("selectedEntity == 'فئات' ? 'بالصنف'"));
    expect(source, contains('bool browseCategoriesByBrand = false;'));
    expect(source, contains('_catalogBrandBrowseGroups(_catalogUniqueProducts(visible))'));
    expect(source, contains('fontSize: 11, height: 1.05'));
    expect(source, contains('scale: .92'));
  });

  test('category image visibility can be disabled independently of image enlargement', () {
    expect(source, contains('bool hideCategoryImages = false;'));
    expect(source, contains("_browseModeOption('بدون صور'"));
    expect(source, contains('showProductImages = !next'));
    expect(source, contains('if (hideCategoryImages) return const SizedBox.shrink();'));
  });

  test('welcome screen uses the white brand mark on the purple gradient', () {
    expect(source, contains('const SilsilaWhiteLogo('));
    expect(source, contains('images.unsplash.com/photo-1754398006469-d0c3ee80749a'));
    expect(source, isNot(contains('Icons.warehouse_rounded')));
  });

  test('offers screen exposes the create offer action to authorized managers', () {
    expect(source, contains('onPressed: createOffer'));
    expect(source, contains("label: const Text('إنشاء عرض'"));
  });

  test('admin and guest activity lists are not narrowed to a single default activity', () {
    expect(source, contains('if (isAdmin || authId == null)'));
    expect(source, contains('includeHidden: isAdmin'));
    expect(source, contains('getActivityNames(includeHidden: false)'));
    expect(source, contains('findActivity(activity, includeHidden: isAdmin)'));
  });
}
