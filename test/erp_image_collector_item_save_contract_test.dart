import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('new image-collected items are created atomically with their unit rows', () {
    final source = File('lib/erp/screens/erp_image_collector_screen.dart').readAsStringSync();
    final saveStart = source.indexOf('Future<void> _saveRowProduct');
    final saveEnd = source.indexOf('Future<void> _saveZip', saveStart);
    expect(saveStart, greaterThanOrEqualTo(0));
    expect(saveEnd, greaterThan(saveStart));
    final save = source.substring(saveStart, saveEnd);
    expect(save, contains('ErpItemUnitConversion.buildUnits'));
    expect(save, contains("db.rpc('erp_create_item_with_units'"));
    expect(save, contains("'p_units': unitRows"));
    expect(save, contains("from('erp_brands')"));
    expect(save, contains("'brand_id': selectedBrandId"));
    expect(source, contains("field('brand_name','البراند'"));
    expect(save, contains('extraMetadataSaved = false'));
    expect(save, contains('فلا تعاود إنشاءه'));
    expect(save, isNot(contains("from('erp_item_units').update")));
    expect(save, isNot(contains("from('erp_item_units').insert")));
  });

  test('updating an existing item image preserves commercial, unit and warehouse data', () {
    final source = File('lib/erp/screens/erp_image_collector_screen.dart').readAsStringSync();
    final saveStart = source.indexOf('Future<void> _saveRowProduct');
    final saveEnd = source.indexOf('Future<void> _saveZip', saveStart);
    final save = source.substring(saveStart, saveEnd);
    final oldBranchStart = save.indexOf("} else {\n        id = item['database_item_id'].toString();");
    final oldBranchEnd = save.indexOf('\n      }\n      await _finishSavedRow', oldBranchStart);
    expect(oldBranchStart, greaterThanOrEqualTo(0));
    expect(oldBranchEnd, greaterThan(oldBranchStart));
    final oldUpdate = save.substring(oldBranchStart, oldBranchEnd);
    for (final forbidden in [
      'sale_price',
      'tax_rate',
      'category_id',
      'is_active',
      'base_unit',
      'package_description',
      'erp_item_units',
      'erp_item_warehouse_settings',
    ]) {
      expect(oldUpdate, isNot(contains(forbidden)), reason: 'Existing item image updates must not change $forbidden.');
    }
    expect(oldUpdate, contains("'image_data': imageData"));
    expect(oldUpdate, contains("'image_mime_type': 'image/png'"));
    expect(oldUpdate, contains("'image_source_url'"));
    expect(oldUpdate, contains("'image_attribution'"));
    final finishStart = source.indexOf('Future<void> _finishSavedRow');
    final finishEnd = source.indexOf('Future<void> _saveRowCategory', finishStart);
    final finish = source.substring(finishStart, finishEnd);
    expect(finish, contains('importedRegistryUpdated'));
    expect(finish, contains('لا تعاود إنشاء الصنف'));
  });
}
