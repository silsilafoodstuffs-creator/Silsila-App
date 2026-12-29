import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('catalog metadata does not transfer product image bytes', () {
    final source = File('lib/services/product_service.dart').readAsStringSync();

    final catalogColumnsStart = source.indexOf('_productCatalogColumns');
    final catalogColumnsEnd = source.indexOf('static const String _productColumns', catalogColumnsStart);
    expect(catalogColumnsStart, greaterThanOrEqualTo(0));
    expect(catalogColumnsEnd, greaterThan(catalogColumnsStart));
    expect(source.substring(catalogColumnsStart, catalogColumnsEnd), isNot(contains('image_data')));

    final categoryStart = source.indexOf('var categoryQuery');
    final categoryEnd = source.indexOf('final categoryRows', categoryStart);
    expect(categoryStart, greaterThanOrEqualTo(0));
    expect(categoryEnd, greaterThan(categoryStart));
    expect(source.substring(categoryStart, categoryEnd), isNot(contains('image_data')));

    final itemStart = source.indexOf('var itemQuery');
    final itemEnd = source.indexOf('final itemRows', itemStart);
    expect(itemStart, greaterThanOrEqualTo(0));
    expect(itemEnd, greaterThan(itemStart));
    expect(source.substring(itemStart, itemEnd), isNot(contains('image_data')));
  });

  test('product images are fetched in small batches on demand, not during catalog load', () {
    final service = File('lib/services/product_service.dart').readAsStringSync();
    final main = File('lib/main.dart').readAsStringSync();

    expect(service, contains('getProductImageRowsByIds'));
    expect(service, contains("select('id,image_data')"));
    expect(service, contains('offset += 100'));
    expect(service, contains("readImages('products', ids)"));
    expect(service, contains("readImages('erp_items', missing)"));
    expect(service, isNot(contains('_attachErpMasterImages')));
    expect(service, isNot(contains('await _attachErpMasterImages(merged)')));

    expect(main, contains('_loadProductImagesForProducts'));
    expect(main, contains('productService.getProductImageRowsByIds(ids)'));
    expect(main, contains('if (!brandExpanded)'));
    expect(main, contains('imageBytes: null'));
  });

  test('catalog chunks reads, merges by product identity, and applies one global page', () {
    final source = File('lib/services/product_service.dart').readAsStringSync();
    final getProductsStart = source.indexOf('Future<List<Map<String, dynamic>>> getProducts');
    final erpStart = source.indexOf('Future<List<Map<String, dynamic>>> _getErpMasterProducts');
    final mergeStart = source.indexOf('List<Map<String, dynamic>> _mergeMasterCatalog');
    final imagesStart = source.indexOf('Future<Map<String, dynamic>> getProductImageRowsByIds');
    expect(source.substring(getProductsStart, erpStart), contains('catalogFetchPageSize = 500'));
    expect(source.substring(getProductsStart, erpStart), contains('for (var pageOffset = 0; pageOffset < targetCount'));
    expect(source.substring(getProductsStart, erpStart), contains('mergedPrefix.skip(offset).take(limit)'));
    expect(source.substring(erpStart, mergeStart), contains('itemPageSize = 500'));
    expect(source.substring(erpStart, mergeStart), contains('rawItems.addAll(page)'));
    expect(source.substring(erpStart, mergeStart), contains('results.skip(offset).take(limit)'));
    final merge = source.substring(mergeStart, imagesStart);
    expect(merge, contains("normalize(row['brand'])"));
    expect(merge, contains("normalize(row['unit'])"));
    expect(merge, contains('matchedMarketplaceKeys'));
    expect(merge, isNot(contains('return merged.take(limit)')));
  });

  test('catalog reads bounded prefixes and forwards supplier offsets', () {
    final source = File('lib/services/product_service.dart').readAsStringSync();

    final getProductsStart = source.indexOf('Future<List<Map<String, dynamic>>> getProducts');
    final erpStart = source.indexOf('Future<List<Map<String, dynamic>>> _getErpMasterProducts');
    final supplierStart = source.indexOf('Future<List<Map<String, dynamic>>> getSupplierProducts');
    expect(getProductsStart, greaterThanOrEqualTo(0));
    expect(erpStart, greaterThan(getProductsStart));
    expect(supplierStart, greaterThan(erpStart));

    final catalog = source.substring(getProductsStart, erpStart);
    expect(catalog, contains('int offset = 0'));
    expect(catalog, contains('.range(pageOffset, pageEnd)'));
    expect(catalog, contains('offset: 0'));

    final erp = source.substring(erpStart, supplierStart);
    expect(erp, contains('required int limit'));
    expect(erp, contains('required int offset'));
    expect(erp, contains('.range(pageOffset, pageEnd)'));
    final itemQueryStart = source.indexOf('var itemQuery', erpStart);
    final itemPageRange = source.indexOf('.range(pageOffset, pageEnd)', itemQueryStart);
    expect(itemQueryStart, greaterThan(erpStart));
    expect(itemPageRange, greaterThan(itemQueryStart));
    expect(
      source.substring(itemQueryStart, itemPageRange),
      contains("itemQuery.inFilter('category_id'"),
    );
    expect(erp, contains('for (var pageOffset = 0; pageOffset < targetCount; pageOffset += itemPageSize)'));
    expect(erp, contains('for (var itemOffset = 0; itemOffset < itemIds.length; itemOffset += 100)'));
    expect(erp, contains("eq('stop_sale', true)"));
    expect(erp, contains('.range(stopOffset, stopOffset + 499)'));

    final supplier = source.substring(supplierStart);
    expect(supplier, contains('int offset = 0'));
    expect(supplier, contains('offset: offset'));
  });

}
