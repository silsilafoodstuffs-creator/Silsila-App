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

  test('image enlargement and no-image choices are mutually exclusive', () {
    expect(source, contains('bool hideCategoryImages = false;'));
    expect(source, contains("_catalogChoice('بدون صور'"));
    expect(source, contains('hideCategoryImages = true;'));
    expect(source, contains('enlargeCategoryImages = false;'));
    expect(source, contains('showProductImages = false;'));
    expect(source, contains('if (hideCategoryImages) return const SizedBox.shrink();'));
  });

  test('welcome screen uses the transparent brand mark on the purple gradient', () {
    expect(source, contains('const SilsilaTransparentLogo('));
    expect(source, contains('images.unsplash.com/photo-1754398006469-d0c3ee80749a'));
    expect(source, isNot(contains('Icons.warehouse_rounded')));
  });

  test('offers screen exposes the create offer action to authorized managers', () {
    expect(source, contains('onPressed: createOffer'));
    expect(source, contains("label: const Text('إنشاء عرض'"));
  });

  test('admin and guest activity lists are not narrowed to a single default activity', () {
    expect(source, contains('if (isAdmin || authId == null)'));
    expect(source, contains('getActivityNames(includeHidden: true)'));
    expect(source, contains('findActivity(activity, includeHidden: isAdmin || database?.auth.currentUser == null)'));
  });
}
