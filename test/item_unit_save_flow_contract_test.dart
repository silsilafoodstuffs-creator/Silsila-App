import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  late String conversion;
  late String inventoryRepository;
  late String imageCollector;
  late String inventoryScreen;
  late String masterDataService;
  late String dataImportScreen;

  setUpAll(() {
    conversion = File('lib/erp/services/erp_item_unit_conversion.dart').readAsStringSync();
    inventoryRepository = File('lib/erp/services/erp_inventory_master_repository.dart').readAsStringSync();
    imageCollector = File('lib/erp/screens/erp_image_collector_screen.dart').readAsStringSync();
    inventoryScreen = File('lib/erp/screens/erp_inventory_master_screen.dart').readAsStringSync();
    masterDataService = File('lib/erp/services/erp_master_data_service.dart').readAsStringSync();
    dataImportScreen = File('lib/erp/screens/erp_data_import_screen.dart').readAsStringSync();
  });

  test('new item creation validates the complete unit contract before atomic insert', () {
    expect(inventoryRepository, contains('ErpItemUnitConversion.validateUnits(units);'));
    expect(inventoryRepository, contains("rpc('erp_create_item_with_units'"));
    expect(inventoryRepository, contains('أدخل العدد الداخلي للوحدة الكبرى قبل حفظ الصنف.'));
    expect(inventoryRepository, contains('أدخل العدد الداخلي للوحدة الوسطى قبل حفظ الصنف.'));
  });

  test('new unit builder requires one base, contiguous levels, and matching cumulative factors', () {
    expect(conversion, contains('static void validateUnits(List<Map<String, dynamic>> rows)'));
    expect(conversion, contains('يجب تحديد وحدة أساس واحدة فقط لكل صنف.'));
    expect(conversion, contains('مستويات الوحدات يجب أن تكون متتابعة'));
    expect(conversion, contains('معامل التحويل لا يطابق العدد الداخلي'));
    expect(conversion, contains('_factorMax = 99999999.999999'));
  });

  test('legacy item updates preserve the existing major-unit stock base', () {
    expect(conversion, contains('static List<Map<String, dynamic>> buildLegacyUnits'));
    expect(conversion, contains('static void validateLegacyUnits'));
    expect(imageCollector, contains('ErpItemUnitConversion.buildLegacyUnits('));
    expect(imageCollector, contains('if (baseLevel == 1)'));
    expect(imageCollector, contains('changing it would reinterpret existing balances'));
    expect(imageCollector, contains('تغيير عدد مستويات هذا الصنف سيغير وحدة الأساس للمخزون'));
  });

  test('unit counts are never silently defaulted to one in either item entry path', () {
    expect(inventoryScreen, contains('final _majorInner = TextEditingController();'));
    expect(inventoryScreen, contains('final _middleInner = TextEditingController();'));
    expect(inventoryScreen, isNot(contains("TextEditingController(text: '1')")));
    expect(imageCollector, isNot(contains("quantity_per_unit']).isEmpty?'1'")));
    expect(imageCollector, isNot(contains("units_per_middle']).isEmpty?'1'")));
    expect(imageCollector, contains('middle.isNotEmpty || minor.isNotEmpty'));
  });

  test('Excel item import also creates a complete unit record atomically', () {
    expect(masterDataService, contains("rpc('erp_create_item_with_units'"));
    expect(masterDataService, contains('ErpItemUnitConversion.buildUnits('));
    expect(masterDataService, contains('ErpItemUnitConversion.validateUnits(units);'));
    expect(masterDataService, contains('_resolveCategoryId(companyId, categoryId)'));
    expect(masterDataService, isNot(contains("from('erp_items').insert")));
    expect(dataImportScreen, contains('العدد داخل الوحدة الكبرى'));
    expect(dataImportScreen, contains('الوحدة الوسطى'));
    expect(dataImportScreen, contains('العدد داخل الوحدة الوسطى'));
    expect(dataImportScreen, contains('الوحدة الصغرى'));
    expect(dataImportScreen, contains('screen == \'دليل الأصناف\' ? 9 : _columns.length'));
    expect(dataImportScreen, contains('majorInnerQuantity: majorCount'));
  });

  test('legacy item hydration maps levels by unit_level and recognizes implicit rows', () {
    expect(imageCollector, contains('is_base_unit,unit_level,inner_quantity,is_implicit'));
    expect(imageCollector, contains('final baseLevel=int.tryParse'));
    expect(imageCollector, contains('if(baseLevel==1)'));
    expect(imageCollector, contains('if(baseLevel==2)'));
    expect(imageCollector, contains('if(baseLevel==3)'));
    expect(imageCollector, contains('middleRow[\'is_implicit\']!=true'));
  });

  test('image collector creates new items with units in one database transaction', () {
    expect(imageCollector, contains("rpc('erp_create_item_with_units'"));
    expect(imageCollector, contains("'p_units':unitRows"));
    expect(imageCollector, isNot(contains("db.from('erp_items').insert({")));
  });

  test('legacy unit update reuses unit codes and never disables old units before upsert', () {
    final upsert = imageCollector.indexOf("upsert(saveRows, onConflict:'item_id,unit_code')");
    final disable = imageCollector.indexOf("update({'is_active':false,'is_selectable':false,'is_base_unit':false})", upsert);
    expect(imageCollector, contains('codeByLevel[level] ?? row[\'unit_code\']'));
    expect(upsert, greaterThanOrEqualTo(0));
    expect(disable, greaterThan(upsert));
    expect(imageCollector, contains("select('id,unit_code,unit_level,is_base_unit,is_active,conversion_factor')"));
    expect(imageCollector, contains('erp_item_warehouse_settings'));
    expect(imageCollector, contains('erp_price_list_lines'));
    expect(imageCollector, contains('purchase_unit_id,sale_unit_id,transfer_unit_id,stocktake_unit_id'));
    expect(imageCollector, isNot(contains("'image_url':null, 'is_active':true")));
  });
}
